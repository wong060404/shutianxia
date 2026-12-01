import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shutianxia/data/audio/bundled_mandarin_model_manager.dart';
import 'package:shutianxia/data/audio/cantonese_model_manager.dart';
import 'package:shutianxia/data/audio/cloud_openai_tts_engine.dart';
import 'package:shutianxia/data/audio/disk_audio_cache_store.dart';
import 'package:shutianxia/data/audio/kokoro_model_manager.dart';
import 'package:shutianxia/data/audio/sherpa_kokoro_tts_engine.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/ai_client.dart';
import 'package:shutianxia/domain/models/audio_models.dart';
import 'package:shutianxia/domain/services/audiobook_interfaces.dart';
import 'package:shutianxia/domain/services/voice_preset_catalog.dart';

class _RecordingBackupControl implements BackupExclusionControl {
  final List<String> excludedPaths = [];

  @override
  Future<void> setExcludedFromBackup(
    String path, {
    bool excluded = true,
  }) async {
    if (excluded) {
      excludedPaths.add(path);
    }
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('shutianxia_audio_data_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('DiskAudioCacheStore', () {
    test('caches clips with iCloud backup exclusion, evicts LRU over cap, and clears cleanly', () async {
      final paths = StoragePaths.forTesting(tempDir);
      final backupControl = _RecordingBackupControl();
      final store = DiskAudioCacheStore(
        paths: paths,
        backupControl: backupControl,
        maxCacheBytes: 300,
      );

      final chunkA = SynthesizedAudioChunk(
        bytes: Uint8List(140),
        mimeType: 'audio/wav',
      );
      final chunkB = SynthesizedAudioChunk(
        bytes: Uint8List(140),
        mimeType: 'audio/mpeg',
      );
      final chunkC = SynthesizedAudioChunk(
        bytes: Uint8List(140),
        mimeType: 'audio/wav',
      );

      final pathA = await store.putCachedClip(
        bookId: 'book1',
        chapterId: 'ch1',
        cacheKey: 'keyA',
        chunk: chunkA,
      );
      // Backdate A slightly so LRU ordering is deterministic.
      await File(pathA).setLastModified(
        DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      );

      await store.putCachedClip(
        bookId: 'book1',
        chapterId: 'ch1',
        cacheKey: 'keyB',
        chunk: chunkB,
      );

      expect(backupControl.excludedPaths, contains(paths.audioCacheDir.path));
      expect(
        await store.getCachedClipPath(
          bookId: 'book1',
          chapterId: 'ch1',
          cacheKey: 'keyA',
        ),
        isNotNull,
      );

      // Re-backdate A so C triggers LRU eviction on the oldest file (A).
      await File(pathA).setLastModified(
        DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      );
      await store.putCachedClip(
        bookId: 'book1',
        chapterId: 'ch1',
        cacheKey: 'keyC',
        chunk: chunkC,
      );

      expect(await File(pathA).exists(), isFalse);
      expect(await store.computeTotalCacheBytes(), lessThanOrEqualTo(300));

      await store.clearAllCache();
      expect(await store.computeTotalCacheBytes(), 0);
    });
  });

  group('CloudOpenAiTtsEngine', () {
    test(
      'enforces HTTPS and explicit host-level Apple 5.1.2(i) consent',
      () async {
        final engine = CloudOpenAiTtsEngine(
          httpClient: MockClient((_) async => http.Response('unused', 200)),
        );
        addTearDown(engine.dispose);

        engine.configure(
          baseUrl: 'http://api.openai.com/v1',
          apiKey: 'sk-test',
          model: 'gpt-4o-mini-tts',
          consentedHost: 'api.openai.com',
        );
        await expectLater(
          () => engine.synthesize(
            text: '測試文字',
            role: AudiobookCast.defaultCast().narratorRole,
          ),
          throwsA(isA<AiException>()),
        );

        engine.configure(
          baseUrl: 'https://api.openai.com/v1',
          apiKey: 'sk-test',
          model: 'gpt-4o-mini-tts',
          consentedHost: null,
        );
        await expectLater(
          () => engine.synthesize(
            text: '測試文字',
            role: AudiobookCast.defaultCast().narratorRole,
          ),
          throwsA(isA<AiConsentRequiredException>()),
        );
      },
    );

    test(
      'maps SiliconFlow CosyVoice2 voices and posts /audio/speech payload',
      () async {
        Map<String, dynamic>? capturedJson;
        String? capturedAuth;
        Uri? capturedUrl;

        final engine = CloudOpenAiTtsEngine(
          httpClient: MockClient((request) async {
            capturedUrl = request.url;
            capturedAuth = request.headers['authorization'];
            capturedJson = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response.bytes(
              Uint8List.fromList(List.filled(64, 7)),
              200,
              headers: {'content-type': 'audio/mpeg'},
            );
          }),
        );
        addTearDown(engine.dispose);

        engine.configure(
          baseUrl: 'https://api.siliconflow.cn/v1',
          apiKey: 'sf-secret-123',
          model: 'FunAudioLLM/CosyVoice2-0.5B',
          consentedHost: 'api.siliconflow.cn',
        );

        final femaleRole = VoicePresetCatalog.byId('char_heroine_f')
            .toVoiceRole(
              roleId: 'heroine',
              roleName: '女主',
              type: VoiceRoleType.character,
            );

        final result = await engine.synthesize(
          text: '「原來是你。」她輕聲說道。',
          role: femaleRole,
          playbackRate: 1.25,
        );

        expect(
          capturedUrl.toString(),
          'https://api.siliconflow.cn/v1/audio/speech',
        );
        expect(capturedAuth, 'Bearer sf-secret-123');
        expect(capturedJson?['model'], 'FunAudioLLM/CosyVoice2-0.5B');
        expect(capturedJson?['voice'], 'FunAudioLLM/CosyVoice2-0.5B:anna');
        expect(capturedJson?['speed'], closeTo(1.30, 0.05));
        expect(result.mimeType, 'audio/mpeg');
        expect(result.bytes.length, 64);
      },
    );

    test(
      'sends Cantonese instructions for gpt-4o TTS and falls back on HTTP 400',
      () async {
        var calls = 0;
        Map<String, dynamic>? firstBody;
        Map<String, dynamic>? retryBody;

        final engine = CloudOpenAiTtsEngine(
          httpClient: MockClient((request) async {
            calls++;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            if (calls == 1) {
              firstBody = body;
              return http.Response(
                '{"error":{"message":"unknown param"}}',
                400,
              );
            }
            retryBody = body;
            return http.Response.bytes(
              Uint8List.fromList(List.filled(64, 9)),
              200,
              headers: {'content-type': 'audio/mpeg'},
            );
          }),
        );
        addTearDown(engine.dispose);

        engine.configure(
          baseUrl: 'https://api.openai.com/v1',
          apiKey: 'sk-test',
          model: 'gpt-4o-mini-tts',
          consentedHost: 'api.openai.com',
          speechLanguage: AudioSpeechLanguage.cantonese,
        );

        final chunk = await engine.synthesize(
          text: '你好，今日天氣好好。',
          role: AudiobookCast.defaultCast().narratorRole,
        );

        expect(calls, 2);
        expect(firstBody?['instructions'], contains('廣東話'));
        expect(retryBody?.containsKey('instructions'), isFalse);
        expect(chunk.bytes.length, 64);
      },
    );
  });

  group('CantoneseModelManager & SherpaKokoroTtsEngine bilingual routing', () {
    test('CantoneseModelManager resolves nested archive layout and rejects incomplete bundles', () async {
      final paths = StoragePaths.forTesting(tempDir);
      final manager = CantoneseModelManager(
        paths: paths,
        backupControl: _RecordingBackupControl(),
      );
      addTearDown(manager.dispose);

      expect((await manager.checkStatus()).isInstalled, isFalse);

      final nestedDir = Directory(
        '${manager.modelDirectory.path}/nested_cantonese',
      );
      await nestedDir.create(recursive: true);
      await File('${nestedDir.path}/vits-cantonese-hf-xiaomaiiwn.onnx')
          .writeAsBytes([1, 2, 3, 4]);
      await File('${nestedDir.path}/tokens.txt').writeAsString('a 0\n');
      await File('${nestedDir.path}/lexicon.txt').writeAsString('好 h o u\n');
      await File('${nestedDir.path}/rule.fst').writeAsBytes([9, 8]);

      final status = await manager.checkStatus();
      expect(status.isInstalled, isTrue);
      expect(
        status.paths?.modelPath,
        endsWith('vits-cantonese-hf-xiaomaiiwn.onnx'),
      );
      expect(status.paths?.ruleFstsPath, endsWith('rule.fst'));

      // Empty model file should fail validation safely.
      await File('${nestedDir.path}/vits-cantonese-hf-xiaomaiiwn.onnx')
          .writeAsBytes(const []);
      expect((await manager.checkStatus()).isInstalled, isFalse);
    });

    test('SherpaKokoroTtsEngine switches engineId cleanly across bundled Mandarin, Kokoro, and Cantonese VITS', () {
      final paths = StoragePaths.forTesting(tempDir);
      final kokoroManager = KokoroModelManager(paths: paths);
      final cantoneseManager = CantoneseModelManager(paths: paths);
      final engine = SherpaKokoroTtsEngine(
        modelManager: kokoroManager,
        cantoneseModelManager: cantoneseManager,
      );
      addTearDown(() async {
        await engine.dispose();
        kokoroManager.dispose();
        cantoneseManager.dispose();
      });

      expect(engine.engineId, 'local_kokoro_v1_2');
      engine.configureLanguage(
        AudioSpeechLanguage.mandarin,
        preferKokoroForMandarin: false,
      );
      expect(engine.engineId, 'bundled_mandarin_chaowen_v1');
      engine.configureLanguage(AudioSpeechLanguage.cantonese);
      expect(engine.engineId, 'local_cantonese_vits_v1');
      engine.configureLanguage(
        AudioSpeechLanguage.mandarin,
        preferKokoroForMandarin: true,
      );
      expect(engine.engineId, 'local_kokoro_v1_2');
    });

    test('BundledMandarinModelManager materializes bundled ONNX assets once with backup exclusion', () async {
      final paths = StoragePaths.forTesting(tempDir);
      final backup = _RecordingBackupControl();
      final assets = <String, Uint8List>{
        for (final name in BundledMandarinModelManager.requiredFiles)
          '${BundledMandarinModelManager.assetPrefix}/$name':
              Uint8List.fromList(utf8.encode('mock-$name')),
      };
      final bundle = _MemoryAssetBundle(assets);
      final manager = BundledMandarinModelManager(
        paths: paths,
        backupControl: backup,
        assetBundle: bundle,
      );

      expect(await manager.isAvailable(), isTrue);
      final resolved = await manager.ensureMaterialized();
      expect(resolved, isNotNull);
      expect(
        resolved!.modelPath,
        endsWith(BundledMandarinModelManager.modelFileName),
      );
      expect(resolved.ruleFstsPath, contains('phone.fst'));
      expect(resolved.ruleFstsPath, contains('date.fst'));
      expect(resolved.ruleFstsPath, contains('number.fst'));
      expect(backup.excludedPaths, contains(paths.ttsModelsDir.path));
      expect(backup.excludedPaths, contains(manager.modelDirectory.path));
      expect(
        bundle.loadCount,
        1 + BundledMandarinModelManager.requiredFiles.length,
      );

      // Second call hits materialized disk cache without reloading assets.
      final cached = await manager.ensureMaterialized();
      expect(cached?.modelPath, resolved.modelPath);
      expect(
        bundle.loadCount,
        1 + BundledMandarinModelManager.requiredFiles.length,
      );

      // Missing bundle reports unavailable cleanly.
      final emptyDir = Directory('${tempDir.path}/empty_bundled');
      await emptyDir.create(recursive: true);
      final emptyManager = BundledMandarinModelManager(
        paths: StoragePaths.forTesting(emptyDir),
        assetBundle: _MemoryAssetBundle(const {}),
      );
      expect(await emptyManager.isAvailable(), isFalse);
      expect(await emptyManager.ensureMaterialized(), isNull);
    });

    test('SherpaKokoroTtsEngine.postProcessSpeechPcm trims silence, removes DC offset, normalizes loudness, and fades edges', () {
      const sampleRate = 22050;
      const leadSilSamples = 6615; // 300 ms dead silence
      const speechSamples = 4410; // 200 ms quiet tone (-24 dBFS + DC bias)
      const trailSilSamples = 8820; // 400 ms dead silence
      final raw = Float32List(leadSilSamples + speechSamples + trailSilSamples);
      for (var i = 0; i < raw.length; i++) {
        // Inject +0.05 DC offset everywhere and quiet 440 Hz tone in the middle.
        raw[i] = 0.05;
      }
      for (var i = 0; i < speechSamples; i++) {
        raw[leadSilSamples + i] +=
            0.09 * math.sin(2 * math.pi * 440 * i / sampleRate);
      }
      // Inject a stray NaN sample to verify sanitization.
      raw[leadSilSamples + 100] = double.nan;

      final processed = SherpaKokoroTtsEngine.postProcessSpeechPcm(
        samples: raw,
        sampleRate: sampleRate,
      );

      // Leading 300ms + trailing 400ms silence trimmed to ~15ms + 55ms padding (~270ms total).
      final expectedSamples = speechSamples + (sampleRate * 0.070).round();
      expect(processed.length, closeTo(expectedSamples, 250));

      // Anti-click micro-fades guarantee 0.0 amplitude at exact boundaries.
      expect(processed.first.abs(), lessThan(0.001));
      expect(processed.last.abs(), lessThan(0.001));

      // All samples are finite, DC offset removed, loudness boosted, and peak <= 0.94.
      var sum = 0.0;
      var sumSq = 0.0;
      var peak = 0.0;
      for (final s in processed) {
        expect(s.isFinite, isTrue);
        sum += s;
        sumSq += s * s;
        if (s.abs() > peak) peak = s.abs();
      }
      expect((sum / processed.length).abs(), lessThan(0.01));
      final rms = math.sqrt(sumSq / processed.length);
      expect(rms, greaterThan(0.10));
      expect(peak, lessThanOrEqualTo(0.941));

      // WAV header matches post-processed sample length cleanly.
      final wav = SherpaKokoroTtsEngine.encodePcmToWav(
        samples: raw,
        sampleRate: sampleRate,
      );
      expect(wav.length, 44 + processed.length * 2);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');

      // Expressive gainDb shapes whisper softer and angry louder while honoring ceiling.
      final whisperPcm = SherpaKokoroTtsEngine.postProcessSpeechPcm(
        samples: raw,
        sampleRate: sampleRate,
        gainDb: -4.0,
      );
      final angryPcm = SherpaKokoroTtsEngine.postProcessSpeechPcm(
        samples: raw,
        sampleRate: sampleRate,
        gainDb: 1.5,
      );
      double measureRms(Float32List samples) {
        var sq = 0.0;
        for (final s in samples) {
          sq += s * s;
        }
        return math.sqrt(sq / samples.length);
      }

      expect(measureRms(whisperPcm), lessThan(rms * 0.72));
      expect(measureRms(angryPcm), greaterThan(rms * 1.08));
      expect(
        angryPcm.reduce((a, b) => a.abs() > b.abs() ? a : b).abs(),
        lessThanOrEqualTo(0.941),
      );
    });

    test('CloudOpenAiTtsEngine sends dramatic emotion instructions for gpt-4o-mini-tts', () async {
      Map<String, dynamic>? captured;
      final engine = CloudOpenAiTtsEngine(
        httpClient: MockClient((request) async {
          captured = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response.bytes(
            Uint8List.fromList(List.filled(64, 5)),
            200,
            headers: {'content-type': 'audio/mpeg'},
          );
        }),
      );
      addTearDown(engine.dispose);

      engine.configure(
        baseUrl: 'https://api.openai.com/v1',
        apiKey: 'sk-test',
        model: 'gpt-4o-mini-tts',
        consentedHost: 'api.openai.com',
        dramaMode: true,
      );

      final role = VoicePresetCatalog.byId('char_hero_m').toVoiceRole(
        roleId: 'hero',
        roleName: '林墨',
        type: VoiceRoleType.character,
      );
      await engine.synthesize(
        text: '給我滾出去！',
        role: role,
        emotionTag: 'angry',
        playbackRate: 1.0,
        prosody: const ProsodyProfile(
          rateMul: 1.12,
          pitchCents: 120,
          emotion: SpeechEmotion.angry,
          intensity: 1.0,
        ),
      );

      expect(captured?['instructions'], contains('林墨'));
      expect(captured?['instructions'], contains('憤怒'));
      expect(captured?['speed'], 1.0);
    });
  });
}

class _MemoryAssetBundle extends CachingAssetBundle {
  _MemoryAssetBundle(this._files);

  final Map<String, Uint8List> _files;
  int loadCount = 0;

  @override
  Future<ByteData> load(String key) async {
    loadCount++;
    final bytes = _files[key];
    if (bytes == null) {
      throw StateError('Asset not found: $key');
    }
    return ByteData.sublistView(bytes);
  }
}

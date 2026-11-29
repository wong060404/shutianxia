import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/data/audio/native_audiobook_bridge.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/ai_client.dart';
import 'package:shutianxia/domain/models/audio_models.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/services/audiobook_interfaces.dart';

class _FakeTtsEngine implements MultiRoleTtsEngine {
  @override
  String get engineId => 'fake_neural_engine';

  final List<String> synthesizedTexts = [];

  @override
  Future<SynthesizedAudioChunk> synthesize({
    required String text,
    required VoiceRole role,
    String? emotionTag,
    double playbackRate = 1.0,
  }) async {
    synthesizedTexts.add(text);
    return SynthesizedAudioChunk(
      bytes: Uint8List.fromList(List<int>.filled(128, 3)),
      mimeType: 'audio/wav',
    );
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('shutianxia_audio_ctrl_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Book buildSampleBook() => Book(
    id: 'book-audio-1',
    title: '長風破浪',
    author: '蘇墨',
    language: 'zh-Hant',
    source: BookSource.localTxt,
    sourceName: '本地匯入',
    license: LicenseClass.userOwned,
    contentHash: 'hash-audio-1',
    importedAt: DateTime.utc(2026, 1, 1),
    chapters: const [
      Chapter(id: 'c1', title: '第一章 起風', content: '天色陰沉。「走吧。」蘇寒說道。山雨欲來。'),
      Chapter(id: 'c2', title: '第二章 渡江', content: '江水滔滔，孤舟遠去。'),
    ],
  );

  test('startListening advances segments & chapters automatically and respects endOfChapter sleep timer', () async {
    final fakeBridge = FakeAudiobookBridge(autoComplete: false);
    final container = await AppContainer.create(
      storagePaths: StoragePaths.forTesting(tempDir),
      keyStore: InMemoryAiKeyStore(),
      backupControl: const NoOpBackupExclusionControl(),
      audioBridge: fakeBridge,
    );
    addTearDown(container.dispose);

    final book = buildSampleBook();
    await container.libraryController.saveUpdatedBook(book);

    final audio = container.audioPlayerController;
    final res = await audio.startListening(
      book: book,
      chapterIndex: 0,
      overrideMode: AudioNarrationMode.multiRoleRule,
    );

    expect(res.ok, isTrue);
    expect(audio.state.isPlaying, isTrue);
    expect(audio.state.activeSegmentIndex, 0);
    expect(fakeBridge.spokenTexts, isNotEmpty);

    // Pause & Resume
    await audio.pause();
    expect(audio.state.isPaused, isTrue);
    await audio.resume();
    expect(audio.state.isPlaying, isTrue);

    // Enable End-of-Chapter sleep timer and complete remaining segments of ch 0.
    audio.setSleepTimer(SleepTimerMode.endOfChapter);
    final totalInCh0 = audio.segments.length;
    for (var i = 0; i < totalInCh0; i++) {
      fakeBridge.completeCurrent();
      await Future<void>.delayed(Duration.zero);
    }

    // Should pause cleanly at end of chapter 0 instead of advancing to chapter 1.
    expect(audio.state.status, AudioPlaybackStatus.paused);
    expect(audio.state.chapterIndex, 0);

    // Start without sleep timer at final segment of ch 0 -> auto advances to ch 1!
    audio.setSleepTimer(SleepTimerMode.off);
    await audio.startListening(book: book, chapterIndex: 0);
    await audio.jumpToSegment(audio.segments.length - 1);
    fakeBridge.completeCurrent();
    for (var i = 0; i < 40 && audio.state.chapterIndex != 1; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect(audio.state.chapterIndex, 1);
    expect(audio.state.isPlaying, isTrue);

    await audio.stop();
    expect(audio.state.hasActiveSession, isFalse);
  });

  test('runAiSpeakerAttribution checks consent, identifies speakers, and persists AudiobookCast', () async {
    final fakeBridge = FakeAudiobookBridge();
    final mockAiClient = MockClient((request) async {
      final contentJson = jsonEncode({
        'r': [
          {'i': 1, 's': '蘇寒', 'g': 'male'},
        ],
      });
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {'content': contentJson},
              },
            ],
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final container = await AppContainer.create(
      storagePaths: StoragePaths.forTesting(tempDir),
      keyStore: InMemoryAiKeyStore(),
      backupControl: const NoOpBackupExclusionControl(),
      audioBridge: fakeBridge,
      aiStructurer: AiStructurer(client: mockAiClient),
    );
    addTearDown(container.dispose);

    await container.settingsController.saveAiConfig(
      enabled: true,
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4o-mini',
      newApiKey: 'sk-test-123',
    );

    final book = buildSampleBook();
    await container.libraryController.saveUpdatedBook(book);

    // Before host consent -> returns consentRequiredHost cleanly.
    final needsConsent = await container.audioPlayerController
        .runAiSpeakerAttribution(book: book, chapterIndex: 0);
    expect(needsConsent.needsConsent, isTrue);
    expect(needsConsent.consentRequiredHost, 'api.openai.com');

    // Grant host consent -> discovers 蘇寒 and persists AudiobookCast.
    await container.settingsController.grantAiConsentForHost('api.openai.com');
    final okResult = await container.audioPlayerController
        .runAiSpeakerAttribution(book: book, chapterIndex: 0);

    expect(okResult.ok, isTrue, reason: okResult.errorMessage);
    expect(okResult.discoveredSpeakersCount, 1);
    final savedBook = await container.libraryController.loadFullBook(book.id);
    expect(savedBook!.audiobookCast!.roles.any((r) => r.name == '蘇寒'), isTrue);
  });

  test(
    'Cloud/Neural engine caches synthesized clips and prefetches ahead',
    () async {
      final fakeBridge = FakeAudiobookBridge();
      final fakeCloud = _FakeTtsEngine();
      final container = await AppContainer.create(
        storagePaths: StoragePaths.forTesting(tempDir),
        keyStore: InMemoryAiKeyStore(),
        backupControl: const NoOpBackupExclusionControl(),
        audioBridge: fakeBridge,
        cloudTtsEngine: fakeCloud,
      );
      addTearDown(container.dispose);

      await container.settingsController.updateAudioSettings(
        ttsEngine: TtsEngineType.cloudByok,
      );
      final book = buildSampleBook();
      await container.libraryController.saveUpdatedBook(book);

      final res = await container.audioPlayerController.startListening(
        book: book,
        chapterIndex: 0,
      );
      expect(res.ok, isTrue);
      for (var i = 0; i < 80 && fakeCloud.synthesizedTexts.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(fakeBridge.playedFilePaths, hasLength(1));
      // Look-ahead prefetch synthesizes current + up to 2 upcoming segments.
      expect(fakeCloud.synthesizedTexts.length, greaterThanOrEqualTo(2));
    },
  );

  test('setSpeechLanguage switches between Mandarin and Cantonese live and clears incompatible voice override', () async {
    final fakeBridge = FakeAudiobookBridge(autoComplete: false);
    final container = await AppContainer.create(
      storagePaths: StoragePaths.forTesting(tempDir),
      keyStore: InMemoryAiKeyStore(),
      backupControl: const NoOpBackupExclusionControl(),
      audioBridge: fakeBridge,
    );
    addTearDown(container.dispose);

    await container.settingsController.updateAudioSettings(
      systemVoiceId: 'com.apple.voice.enhanced.zh-TW.Meijia',
    );
    final book = buildSampleBook();
    await container.libraryController.saveUpdatedBook(book);

    final audio = container.audioPlayerController;
    await audio.startListening(book: book, chapterIndex: 0);
    expect(fakeBridge.lastSpeechLanguage, 'mandarin');
    expect(audio.state.speechLanguage, AudioSpeechLanguage.mandarin);

    await audio.setSpeechLanguage(AudioSpeechLanguage.cantonese);
    expect(audio.state.speechLanguage, AudioSpeechLanguage.cantonese);
    expect(fakeBridge.lastSpeechLanguage, 'cantonese');
    expect(container.settingsController.settings.audioSystemVoiceId, isNull);

    await audio.setSpeechLanguage(AudioSpeechLanguage.mandarin);
    expect(audio.state.speechLanguage, AudioSpeechLanguage.mandarin);
    expect(fakeBridge.lastSpeechLanguage, 'mandarin');

    // Pausing -> switching to Cantonese -> resuming re-synthesizes Cantonese instead of stale Mandarin.
    await audio.pause();
    expect(audio.state.isPaused, isTrue);
    await audio.setSpeechLanguage(AudioSpeechLanguage.cantonese);
    expect(audio.state.hasActiveSession, isTrue);
    expect(audio.state.isPaused, isTrue);
    await audio.togglePlayPause();
    expect(audio.state.isPlaying, isTrue);
    expect(fakeBridge.lastSpeechLanguage, 'cantonese');

    await audio.stop();
  });

  test('resolveEffectiveEngine keeps localKokoro for Cantonese when offline Cantonese pack is installed', () async {
    final paths = StoragePaths.forTesting(tempDir);
    final cantoneseDir = Directory(
      '${paths.ttsModelsDir.path}/vits-cantonese-hf-xiaomaiiwn',
    );
    await cantoneseDir.create(recursive: true);
    await File('${cantoneseDir.path}/vits-cantonese-hf-xiaomaiiwn.onnx')
        .writeAsBytes([1, 2, 3]);
    await File('${cantoneseDir.path}/tokens.txt').writeAsString('a 0\n');
    await File('${cantoneseDir.path}/lexicon.txt').writeAsString('好 h o u\n');
    await File('${cantoneseDir.path}/rule.fst').writeAsBytes([1]);

    final fakeBridge = FakeAudiobookBridge(autoComplete: false);
    final fakeNeural = _FakeTtsEngine();
    final container = await AppContainer.create(
      storagePaths: paths,
      keyStore: InMemoryAiKeyStore(),
      backupControl: const NoOpBackupExclusionControl(),
      audioBridge: fakeBridge,
      kokoroEngine: fakeNeural,
    );
    addTearDown(container.dispose);

    await container.settingsController.updateAudioSettings(
      ttsEngine: TtsEngineType.localKokoro,
      speechLanguage: AudioSpeechLanguage.cantonese,
    );
    final audio = container.audioPlayerController;
    expect(audio.cantoneseStatus.isInstalled, isTrue);
    expect(audio.resolveEffectiveEngine(), TtsEngineType.localKokoro);

    // Deleting Cantonese pack drops back cleanly to built-in Cantonese system voice.
    await audio.deleteCantoneseModel();
    expect(audio.cantoneseStatus.isInstalled, isFalse);
    expect(audio.resolveEffectiveEngine(), TtsEngineType.iosSystem);
  });
}

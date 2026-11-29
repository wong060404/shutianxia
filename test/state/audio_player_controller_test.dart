import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/data/audio/bundled_mandarin_model_manager.dart';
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
  final List<double> synthesizedRates = [];
  final List<String?> synthesizedEmotionTags = [];
  final List<ProsodyProfile?> synthesizedProsodies = [];
  Future<void> Function(String text)? beforeSynthesize;

  @override
  Future<SynthesizedAudioChunk> synthesize({
    required String text,
    required VoiceRole role,
    String? emotionTag,
    double playbackRate = 1.0,
    ProsodyProfile? prosody,
  }) async {
    synthesizedTexts.add(text);
    synthesizedRates.add(playbackRate);
    synthesizedEmotionTags.add(emotionTag);
    synthesizedProsodies.add(prosody);
    if (beforeSynthesize != null) {
      await beforeSynthesize!(text);
    }
    return SynthesizedAudioChunk(
      bytes: Uint8List.fromList(List<int>.filled(128, 3)),
      mimeType: 'audio/wav',
    );
  }
}

class _TestMemoryAssetBundle extends CachingAssetBundle {
  _TestMemoryAssetBundle(this._files);

  final Map<String, Uint8List> _files;

  @override
  Future<ByteData> load(String key) async {
    final bytes = _files[key];
    if (bytes == null) {
      throw StateError('Asset not found: $key');
    }
    return ByteData.sublistView(bytes);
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

  test('bundled Mandarin model routes default Mandarin through neural engine bypassing iOS AVSpeechSynthesizer', () async {
    final paths = StoragePaths.forTesting(tempDir);
    final bundle = _TestMemoryAssetBundle({
      for (final name in BundledMandarinModelManager.requiredFiles)
        '${BundledMandarinModelManager.assetPrefix}/$name': Uint8List.fromList(
          utf8.encode('mock-$name'),
        ),
    });
    final bundledManager = BundledMandarinModelManager(
      paths: paths,
      backupControl: const NoOpBackupExclusionControl(),
      assetBundle: bundle,
    );

    final fakeBridge = FakeAudiobookBridge(autoComplete: false);
    final fakeNeural = _FakeTtsEngine();
    final container = await AppContainer.create(
      storagePaths: paths,
      keyStore: InMemoryAiKeyStore(),
      backupControl: const NoOpBackupExclusionControl(),
      audioBridge: fakeBridge,
      bundledMandarinManager: bundledManager,
      kokoroEngine: fakeNeural,
    );
    addTearDown(container.dispose);

    // Default engine is iosSystem and default language is mandarin,
    // yet bundled Mandarin neural engine is selected automatically!
    final audio = container.audioPlayerController;
    expect(audio.bundledMandarinAvailable, isTrue);
    expect(audio.resolveEffectiveEngine(), TtsEngineType.localKokoro);

    await container.settingsController.updateAudioSettings(playbackRate: 1.5);
    final book = buildSampleBook();
    await container.libraryController.saveUpdatedBook(book);

    final res = await audio.startListening(book: book, chapterIndex: 0);
    expect(res.ok, isTrue);
    expect(audio.state.activeEngine, TtsEngineType.localKokoro);
    expect(fakeBridge.spokenTexts, isEmpty);
    expect(fakeBridge.playedFilePaths, hasLength(1));
    expect(fakeNeural.synthesizedTexts, isNotEmpty);
    // Neural synthesis always generates at 1.0x so AVAudioPlayer applies 1.5x once.
    expect(fakeNeural.synthesizedRates.every((r) => r == 1.0), isTrue);

    // Switching live to Cantonese without Cantonese pack uses built-in zh-HK system voice.
    await audio.setSpeechLanguage(AudioSpeechLanguage.cantonese);
    expect(audio.resolveEffectiveEngine(), TtsEngineType.iosSystem);
    expect(audio.state.activeEngine, TtsEngineType.iosSystem);
    expect(fakeBridge.lastSpeechLanguage, 'cantonese');
    expect(fakeBridge.spokenTexts, isNotEmpty);

    // Switching back to Mandarin returns immediately to bundled neural Mandarin.
    await audio.setSpeechLanguage(AudioSpeechLanguage.mandarin);
    expect(audio.resolveEffectiveEngine(), TtsEngineType.localKokoro);
    expect(audio.state.activeEngine, TtsEngineType.localKokoro);
    expect(fakeBridge.playedFilePaths.length, greaterThanOrEqualTo(2));

    await audio.stop();
  });

  test('deduplicates in-flight prefetch synthesis, recovers from pause-during-buffering, self-heals corrupt clips, and syncs live engine/rate changes', () async {
    final paths = StoragePaths.forTesting(tempDir);
    final fakeBridge = FakeAudiobookBridge(autoComplete: false);
    final fakeCloud = _FakeTtsEngine();
    final container = await AppContainer.create(
      storagePaths: paths,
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
    final audio = container.audioPlayerController;

    // 1. Pause during buffering -> resume MUST replay cleanly instead of hanging.
    final firstGate = Completer<void>();
    fakeCloud.beforeSynthesize = (_) => firstGate.future;
    final startFuture = audio.startListening(book: book, chapterIndex: 0);
    await Future<void>.delayed(Duration.zero);
    expect(audio.state.isBuffering, isTrue);
    await audio.pause();
    expect(audio.state.isPaused, isTrue);
    firstGate.complete();
    await startFuture;
    expect(fakeBridge.playedFilePaths, isEmpty);

    // Resuming after pause-during-buffering sees bridge resume == false and
    // starts listening cleanly!
    fakeCloud.beforeSynthesize = null;
    await audio.resume();
    expect(audio.state.isPlaying, isTrue);
    expect(fakeBridge.playedFilePaths, hasLength(1));

    // 2. setPlaybackRate syncs NowPlaying rate immediately.
    await audio.setPlaybackRate(1.5);
    expect(fakeBridge.currentRate, 1.5);
    expect(fakeBridge.lastNowPlayingRate, 1.5);

    // 3. Corrupt clip self-healing: playAudioFile fails once -> deletes & retries.
    fakeBridge.simulatePlayFailureOnce = true;
    final synthCountBeforeRetry = fakeCloud.synthesizedTexts.length;
    await audio.jumpToSegment(0);
    expect(audio.state.isPlaying, isTrue);
    expect(
      fakeCloud.synthesizedTexts.length,
      greaterThan(synthCountBeforeRetry),
    );

    // 4. In-flight prefetch deduplication: segment 1 synthesized only once even
    //    if segment 0 finishes while segment 1 is still synthesizing.
    await audio.stop();
    await audio.clearAudioCache();
    fakeCloud.synthesizedTexts.clear();
    final seg1Started = Completer<void>();
    final seg1Gate = Completer<void>();
    var seg1Hits = 0;
    fakeCloud.beforeSynthesize = (text) async {
      if (text.contains('走吧')) {
        seg1Hits++;
        if (!seg1Started.isCompleted) {
          seg1Started.complete();
        }
        await seg1Gate.future;
      }
    };

    await audio.startListening(book: book, chapterIndex: 0);
    // Wait for prefetch of segment 1 ('「走吧。」') to enter synthesis.
    await seg1Started.future;
    // Complete segment 0 while segment 1 is still in-flight!
    fakeBridge.completeCurrent();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    seg1Gate.complete();
    for (var i = 0; i < 40 && audio.state.activeSegmentIndex != 1; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    expect(audio.state.activeSegmentIndex, 1);
    expect(
      seg1Hits,
      1,
      reason: 'In-flight segment 1 must not be synthesized twice',
    );

    // 5. setTtsEngine switches active playback live without manual stop/start.
    fakeCloud.beforeSynthesize = null;
    await audio.setTtsEngine(TtsEngineType.iosSystem);
    expect(audio.state.activeEngine, TtsEngineType.iosSystem);
    expect(audio.state.isPlaying, isTrue);
    expect(fakeBridge.spokenTexts, isNotEmpty);

    await audio.stop();
  });

  test('gapless queueNextAudioFile advances seamlessly across prefetched sentences with ZERO buffering flashes', () async {
    final paths = StoragePaths.forTesting(tempDir);
    final fakeBridge = FakeAudiobookBridge(autoComplete: false);
    final fakeCloud = _FakeTtsEngine();
    final container = await AppContainer.create(
      storagePaths: paths,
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
    final audio = container.audioPlayerController;

    await audio.startListening(book: book, chapterIndex: 0);
    // Wait for rolling prefetch pump to synthesize segment 1 and queue it natively.
    for (var i = 0; i < 60 && fakeBridge.queuedFilePaths.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    expect(fakeBridge.queuedFilePaths, isNotEmpty);

    // Track every state emission during sentence 0 -> 1 -> 2 transitions.
    final bufferingFlashes = <bool>[];
    void listener() {
      if (audio.state.isBuffering || audio.state.isPreparing) {
        bufferingFlashes.add(true);
      }
    }

    audio.addListener(listener);
    addTearDown(() => audio.removeListener(listener));

    // Trigger native gapless handoff 0 -> 1 and wait for next clip to queue.
    fakeBridge.completeCurrent();
    for (var i = 0; i < 40 && audio.state.activeSegmentIndex != 1; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(audio.state.activeSegmentIndex, 1);
    expect(audio.state.isPlaying, isTrue);

    // Trigger native gapless handoff 1 -> 2.
    for (var i = 0; i < 40 && fakeBridge.queuedPlaybackId == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fakeBridge.completeCurrent();
    for (var i = 0; i < 40 && audio.state.activeSegmentIndex != 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(audio.state.activeSegmentIndex, 2);
    expect(audio.state.isPlaying, isTrue);
    expect(
      bufferingFlashes,
      isEmpty,
      reason:
          'Prefetched gapless transitions must NEVER flash a loading spinner',
    );

    await audio.stop();
  });

  test('dramaMode delivers expressive pitch/pauses to bridge, preserves local WAV cache across toggle, and honors AI emotion override', () async {
    final paths = StoragePaths.forTesting(tempDir);
    final bundle = _TestMemoryAssetBundle({
      for (final name in BundledMandarinModelManager.requiredFiles)
        '${BundledMandarinModelManager.assetPrefix}/$name': Uint8List.fromList(
          utf8.encode('mock-$name'),
        ),
    });
    final bundledManager = BundledMandarinModelManager(
      paths: paths,
      backupControl: const NoOpBackupExclusionControl(),
      assetBundle: bundle,
    );
    final fakeBridge = FakeAudiobookBridge(autoComplete: false);
    final fakeNeural = _FakeTtsEngine();
    final mockAiClient = MockClient((request) async {
      final contentJson = jsonEncode({
        'r': [
          {'i': 1, 's': '林墨', 'g': 'male', 'e': 'sad'},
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
      storagePaths: paths,
      keyStore: InMemoryAiKeyStore(),
      backupControl: const NoOpBackupExclusionControl(),
      audioBridge: fakeBridge,
      bundledMandarinManager: bundledManager,
      kokoroEngine: fakeNeural,
      aiStructurer: AiStructurer(client: mockAiClient),
    );
    addTearDown(container.dispose);

    final dramaBook = Book(
      id: 'book-drama-1',
      title: '風雲錄',
      author: '古月',
      language: 'zh-Hant',
      source: BookSource.localTxt,
      sourceName: '本地匯入',
      license: LicenseClass.userOwned,
      contentHash: 'hash-drama-1',
      importedAt: DateTime.utc(2026, 1, 1),
      chapters: const [
        Chapter(
          id: 'c_drama',
          title: '第一章 怒潮',
          content: '黑衣人怒喝：「給我滾出去！」\n她輕聲問：「你還好嗎？」',
        ),
      ],
    );
    await container.libraryController.saveUpdatedBook(dramaBook);
    final audio = container.audioPlayerController;

    // 1. Default dramaMode == true -> angry dialogue gets non-zero pitch & lead/trail pauses.
    expect(container.settingsController.settings.audioDramaMode, isTrue);
    await audio.startListening(book: dramaBook, chapterIndex: 0);
    // Advance to segment 1 (the angry dialogue 「給我滾出去！」).
    await audio.jumpToSegment(1);
    expect(audio.currentSegment?.emotion, SpeechEmotion.angry);
    expect(fakeBridge.lastPitchCents, isNot(0.0));
    expect(fakeBridge.lastLeadPauseMs, 120);
    expect(fakeBridge.lastTrailPauseMs, greaterThanOrEqualTo(650));

    // Wait for rolling prefetch to finish caching all segments in chapter.
    for (
      var i = 0;
      i < 60 && fakeNeural.synthesizedTexts.length < audio.segments.length;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    final synthCountBeforeToggle = fakeNeural.synthesizedTexts.length;

    // 2. Toggle dramaMode OFF -> neutral prosody (0 pitch, 0 pauses) AND ZERO re-synthesis!
    await audio.setDramaMode(false);
    expect(audio.state.dramaMode, isFalse);
    expect(container.settingsController.settings.audioDramaMode, isFalse);
    await audio.jumpToSegment(1);
    expect(fakeBridge.lastPitchCents, 0.0);
    expect(fakeBridge.lastLeadPauseMs, 0);
    expect(fakeBridge.lastTrailPauseMs, 0);
    expect(
      fakeNeural.synthesizedTexts.length,
      synthCountBeforeToggle,
      reason: 'Toggling dramaMode must reuse cached local WAV clips without re-synthesizing',
    );

    // 3. Re-enable dramaMode on Cantonese iOS system voice -> pitch & postDelay applied.
    await audio.setDramaMode(true);
    await audio.setSpeechLanguage(AudioSpeechLanguage.cantonese);
    await audio.jumpToSegment(1);
    expect(fakeBridge.lastSpeechLanguage, 'cantonese');
    expect(fakeBridge.lastSystemPitch, greaterThan(1.0));
    expect(fakeBridge.lastTrailPauseMs, greaterThanOrEqualTo(650));

    // 4. AI attribution overrides span emotionTag with AI's "sad".
    await container.settingsController.saveAiConfig(
      enabled: true,
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4o-mini',
      newApiKey: 'sk-test-ai',
    );
    await container.settingsController.grantAiConsentForHost('api.openai.com');
    final aiRes = await audio.runAiSpeakerAttribution(
      book: dramaBook,
      chapterIndex: 0,
    );
    expect(aiRes.ok, isTrue);
    expect(audio.previewScript?.spans[1].emotionTag, 'sad');

    await audio.stop();
  });
}

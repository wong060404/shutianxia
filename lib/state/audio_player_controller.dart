import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/audio/bundled_mandarin_model_manager.dart';
import '../data/audio/cantonese_model_manager.dart';
import '../data/audio/cloud_openai_tts_engine.dart';
import '../data/audio/disk_audio_cache_store.dart';
import '../data/audio/kokoro_model_manager.dart';
import '../data/audio/native_audiobook_bridge.dart';
import '../data/audio/sherpa_kokoro_tts_engine.dart';
import '../data/remote/ai_client.dart';
import '../domain/models/audio_models.dart';
import '../domain/models/book.dart';
import '../domain/services/audiobook_interfaces.dart';
import '../domain/services/emotion_cue_analyzer.dart';
import '../domain/services/prosody_planner.dart';
import '../domain/services/rule_dialogue_analyzer.dart';
import '../domain/services/speech_sentence_chunker.dart';
import '../domain/services/voice_preset_catalog.dart';
import 'library_controller.dart';
import 'reader_session_controller.dart';
import 'settings_controller.dart';

/// Result returned when starting playback, previewing a voice, or invoking
/// optional AI speaker attribution so UI can present Apple 5.1.2(i) host consent
/// dialogs or inline errors cleanly.
@immutable
class AudioActionResult {
  const AudioActionResult({
    this.ok = false,
    this.consentRequiredHost,
    this.errorMessage,
    this.discoveredSpeakersCount = 0,
  });

  final bool ok;
  final String? consentRequiredHost;
  final String? errorMessage;
  final int discoveredSpeakersCount;

  bool get needsConsent => consentRequiredHost != null;
}

/// Complete multi-role audiobook playback controller orchestrating:
/// - Built-in OS-independent Mandarin Putonghua (`sherpa_onnx` CC0 Chaowen),
///   iOS `AVSpeechSynthesizer` (`zh-HK` Cantonese), downloadable Kokoro v1.1
///   (8 Mandarin roles) & VITS Xiaomai (Cantonese), and Cloud BYOK
/// - Look-ahead 2-segment audio prefetching + 300 MB LRU disk cache
/// - Verbatim `charOffset` bidirectional sync with [ReaderSessionController]
/// - Lock-screen Now Playing & AirPods remote control commands
/// - Configurable Sleep Timer (`15/30/45/60 min` & end-of-chapter)
/// - Per-book multi-role [AudiobookCast] & optional low-token AI attribution
class AudioPlayerController extends ChangeNotifier {
  AudioPlayerController({
    VoiceScriptAnalyzer? scriptAnalyzer,
    LibraryController? libraryController,
    ReaderSessionController? readerSessionController,
    SettingsController? settingsController,
    AudiobookBridgeClient? bridge,
    DiskAudioCacheStore? cacheStore,
    KokoroModelManager? kokoroModelManager,
    this._bundledMandarinManager,
    CantoneseModelManager? cantoneseModelManager,
    this._kokoroEngine,
    this._cloudEngine,
    AiStructurer? aiStructurer,
  }) : _scriptAnalyzer = scriptAnalyzer ?? const RuleDialogueAnalyzer(),
       _library = libraryController,
       _reader = readerSessionController,
       _settings = settingsController,
       _bridge = bridge ?? MethodChannelAudiobookBridge(),
       _cache = cacheStore,
       _kokoroManager = kokoroModelManager,
       _cantoneseManager = cantoneseModelManager,
       _ai = aiStructurer;

  static const Uuid _uuid = Uuid();

  final VoiceScriptAnalyzer _scriptAnalyzer;
  final LibraryController? _library;
  final ReaderSessionController? _reader;
  final SettingsController? _settings;
  final AudiobookBridgeClient _bridge;
  final DiskAudioCacheStore? _cache;
  final KokoroModelManager? _kokoroManager;
  final BundledMandarinModelManager? _bundledMandarinManager;
  final CantoneseModelManager? _cantoneseManager;
  final MultiRoleTtsEngine? _kokoroEngine;
  final MultiRoleTtsEngine? _cloudEngine;
  final AiStructurer? _ai;

  AudioPlaybackState _state = AudioPlaybackState.idle;
  ChapterAudioScript? _previewScript;
  Book? _activeBook;
  String? _previewBookTitle;
  String? _previewChapterTitle;
  String? _previewChapterContent;
  AudiobookCast _activeCast = VoicePresetCatalog.buildBookCast();
  List<SpeechSegment> _segments = const [];
  final Map<String, ChapterAudioScript> _chapterScriptCache =
      <String, ChapterAudioScript>{};
  final Map<String, Future<String>> _inflightClips = <String, Future<String>>{};
  final Map<String, String> _memoryClipPaths = <String, String>{};

  List<SystemVoiceInfo> _systemVoices = const [];
  KokoroModelStatus _kokoroStatus = const KokoroModelStatus();
  CantoneseModelStatus _cantoneseStatus = const CantoneseModelStatus();
  bool _bundledMandarinAvailable = false;
  int _cacheBytes = 0;

  StreamSubscription<AudiobookBridgeEvent>? _eventSub;
  Timer? _sleepCountdownTimer;
  Timer? _bufferingIndicatorTimer;
  String? _activePlaybackId;
  String? _queuedPlaybackId;
  int? _queuedSegmentIndex;
  int _playGeneration = 0;
  int _remainingChaptersForSleep = 0;
  bool _isPrefetchPumpRunning = false;
  bool _prefetchRestartRequested = false;
  bool _isBusyAttributing = false;
  bool _disposed = false;

  AudioPlaybackState get state => _state;
  Book? get activeBook => _activeBook;
  ChapterAudioScript? get previewScript => _previewScript;
  String? get previewBookTitle => _previewBookTitle;
  String? get previewChapterTitle => _previewChapterTitle;
  String? get previewChapterContent => _previewChapterContent;
  AudiobookCast get activeCast => _activeCast;
  List<SpeechSegment> get segments => List.unmodifiable(_segments);
  List<SystemVoiceInfo> get systemVoices => List.unmodifiable(_systemVoices);
  KokoroModelStatus get kokoroStatus => _kokoroStatus;
  CantoneseModelStatus get cantoneseStatus => _cantoneseStatus;
  bool get bundledMandarinAvailable => _bundledMandarinAvailable;
  int get cacheBytes => _cacheBytes;
  bool get isBusyAttributing => _isBusyAttributing;

  SpeechSegment? get currentSegment {
    final idx = _state.activeSegmentIndex;
    if (idx < 0 || idx >= _segments.length) {
      return null;
    }
    return _segments[idx];
  }

  Future<void> initialize() async {
    try {
      _eventSub ??= _bridge.events.listen(_onBridgeEvent, onError: (_) {});
    } catch (_) {
      // Safe no-op in pure-Dart unit tests without ServicesBinding.
    }
    await refreshSystemState();
  }

  Future<void> refreshSystemState() async {
    try {
      _systemVoices = await _bridge.listSystemVoices();
    } catch (_) {
      _systemVoices = const [];
    }
    if (_bundledMandarinManager != null) {
      try {
        _bundledMandarinAvailable = await _bundledMandarinManager.isAvailable();
      } catch (_) {
        _bundledMandarinAvailable = false;
      }
    }
    if (_kokoroManager != null) {
      try {
        final nextStatus = await _kokoroManager.checkStatus();
        if (!_kokoroStatus.isBusy) {
          _kokoroStatus = nextStatus;
        }
      } catch (_) {}
    }
    if (_cantoneseManager != null) {
      try {
        final nextCantonese = await _cantoneseManager.checkStatus();
        if (!_cantoneseStatus.isBusy) {
          _cantoneseStatus = nextCantonese;
        }
      } catch (_) {}
    }
    if (_settings != null && !_state.hasActiveSession) {
      final s = _settings.settings;
      _state = _state.copyWith(
        speechLanguage: s.audioSpeechLanguage,
        dramaMode: s.audioDramaMode,
        playbackRate: s.audioPlaybackRate,
        narrationMode: s.audioNarrationMode,
        activeEngine: resolveEffectiveEngine(),
      );
    }
    await refreshCacheSize();
    _safeNotify();
  }

  Future<void> refreshCacheSize() async {
    if (_cache == null) {
      return;
    }
    try {
      _cacheBytes = await _cache.computeTotalCacheBytes();
      _safeNotify();
    } catch (_) {}
  }

  bool get _isDramaMode =>
      _settings?.settings.audioDramaMode ?? _state.dramaMode;

  bool _isMultiSpeakerModel(
    TtsEngineType engineType,
    AudioSpeechLanguage speechLanguage,
  ) {
    if (engineType == TtsEngineType.cloudByok) {
      return true;
    }
    if (engineType == TtsEngineType.localKokoro) {
      return speechLanguage == AudioSpeechLanguage.mandarin &&
          _kokoroStatus.isInstalled;
    }
    return false;
  }

  Future<ChapterAudioScript> _analyzeAndAnnotateScript(
    Book book,
    Chapter chapter,
  ) async {
    final scriptKey = '${book.id}:${chapter.id}';
    final cached = _chapterScriptCache[scriptKey];
    if (cached != null) {
      return cached;
    }
    final raw = await _scriptAnalyzer.analyze(
      chapter: chapter,
      cast: _activeCast,
    );
    final annotated = EmotionCueAnalyzer.annotateScript(
      chapter: chapter,
      script: raw,
    );
    _chapterScriptCache[scriptKey] = annotated;
    return annotated;
  }

  List<SpeechSegment> _buildPlannedSegments({
    required Chapter chapter,
    required ChapterAudioScript script,
    required AudioNarrationMode narrationMode,
    required TtsEngineType engineType,
    required AudioSpeechLanguage speechLanguage,
    required bool dramaMode,
  }) {
    final rawSegments = SpeechSentenceChunker.buildSegments(
      chapter: chapter,
      script: script,
      singleVoiceOnly: narrationMode == AudioNarrationMode.singleVoice,
      narratorRoleId: _activeCast.narratorRoleId,
    );
    return ProsodyPlanner.attachProsody(
      segments: rawSegments,
      cast: _activeCast,
      dramaMode: dramaMode,
      isMultiSpeakerModel: _isMultiSpeakerModel(engineType, speechLanguage),
    );
  }

  /// Resolves which TTS engine is currently active based on user settings and
  /// installed/bundled offline neural weights.
  ///
  /// When speaking Mandarin (`普通話`), prefers Kokoro v1.1 if installed or the
  /// app-bundled CC0 Putonghua ONNX model (`chaowen-int8`) so Mandarin is 100%
  /// independent of iOS system language (bypassing iOS 18/26 AVSpeechSynthesizer
  /// Cantonese fallback bugs on Hong Kong Traditional iPhones).
  TtsEngineType resolveEffectiveEngine() {
    final configured =
        _settings?.settings.audioTtsEngine ?? TtsEngineType.iosSystem;
    if (configured == TtsEngineType.cloudByok) {
      return TtsEngineType.cloudByok;
    }
    final speechLanguage =
        _settings?.settings.audioSpeechLanguage ?? AudioSpeechLanguage.mandarin;
    if (speechLanguage == AudioSpeechLanguage.mandarin) {
      if (_kokoroStatus.isInstalled || _bundledMandarinAvailable) {
        return TtsEngineType.localKokoro;
      }
      return TtsEngineType.iosSystem;
    }
    if (_cantoneseStatus.isInstalled) {
      return TtsEngineType.localKokoro;
    }
    return TtsEngineType.iosSystem;
  }

  /// Analyzes [chapter] into verbatim narration + dialogue spans aligned to
  /// exact `charOffset` positions for multi-role narration preview & playback.
  Future<ChapterAudioScript> previewChapterScript({
    required Book book,
    required int chapterIndex,
  }) async {
    final safeIndex = chapterIndex.clamp(0, book.chapters.length - 1);
    final chapter = book.chapters[safeIndex];
    _activeBook = book;
    _activeCast = _effectiveCastForBook(book);
    final script = await _analyzeAndAnnotateScript(book, chapter);

    final narrationMode =
        _settings?.settings.audioNarrationMode ??
        AudioNarrationMode.multiRoleRule;
    final speechLanguage =
        _settings?.settings.audioSpeechLanguage ?? AudioSpeechLanguage.mandarin;
    final engineType = resolveEffectiveEngine();
    final dramaMode = _isDramaMode;
    _segments = _buildPlannedSegments(
      chapter: chapter,
      script: script,
      narrationMode: narrationMode,
      engineType: engineType,
      speechLanguage: speechLanguage,
      dramaMode: dramaMode,
    );

    _previewScript = script;
    _previewBookTitle = book.title;
    _previewChapterTitle = chapter.title;
    _previewChapterContent = chapter.content;
    _state = _state.copyWith(
      bookId: book.id,
      chapterIndex: safeIndex,
      totalSegments: _segments.length,
      activeEngine: engineType,
      narrationMode: narrationMode,
      speechLanguage: speechLanguage,
      dramaMode: dramaMode,
      status: _state.isPlaying ? _state.status : AudioPlaybackStatus.idle,
      clearError: true,
    );
    _safeNotify();
    return script;
  }

  AudiobookCast _effectiveCastForBook(Book book) {
    if (book.audiobookCast != null) {
      return book.audiobookCast!;
    }
    final appSettings = _settings?.settings;
    return VoicePresetCatalog.buildBookCast(
      narratorPresetId:
          appSettings?.audioDefaultNarratorPresetId ??
          VoicePresetCatalog.defaultNarratorId,
      dialoguePresetId:
          appSettings?.audioDefaultDialoguePresetId ??
          VoicePresetCatalog.defaultDialogueId,
    );
  }

  /// Begins listening to [book] at [chapterIndex] and [charOffset], synchronizing
  /// highlight offsets and persisting `PlaybackMode.listen` progress.
  Future<AudioActionResult> startListening({
    required Book book,
    required int chapterIndex,
    int charOffset = 0,
    AudioNarrationMode? overrideMode,
  }) async {
    if (_disposed) {
      return const AudioActionResult(ok: false);
    }
    if (book.chapters.isEmpty) {
      return const AudioActionResult(errorMessage: '此書沒有可朗讀的章節內容。');
    }

    final safeChapterIdx = chapterIndex.clamp(0, book.chapters.length - 1);
    final chapter = book.chapters[safeChapterIdx];
    final generation = ++_playGeneration;

    _activeBook = book;
    _activeCast = _effectiveCastForBook(book);
    final narrationMode =
        overrideMode ??
        _settings?.settings.audioNarrationMode ??
        AudioNarrationMode.multiRoleRule;
    final speechLanguage =
        _settings?.settings.audioSpeechLanguage ?? AudioSpeechLanguage.mandarin;
    final engineType = resolveEffectiveEngine();
    final dramaMode = _isDramaMode;
    final playbackRate = _settings?.settings.audioPlaybackRate ?? 1.0;

    final script = await _analyzeAndAnnotateScript(book, chapter);
    if (_disposed || generation != _playGeneration) {
      return const AudioActionResult(ok: false);
    }

    final builtSegments = _buildPlannedSegments(
      chapter: chapter,
      script: script,
      narrationMode: narrationMode,
      engineType: engineType,
      speechLanguage: speechLanguage,
      dramaMode: dramaMode,
    );

    _previewScript = script;
    _previewBookTitle = book.title;
    _previewChapterTitle = chapter.title;
    _previewChapterContent = chapter.content;
    _segments = builtSegments;

    if (builtSegments.isEmpty) {
      if (safeChapterIdx + 1 < book.chapters.length) {
        return startListening(
          book: book,
          chapterIndex: safeChapterIdx + 1,
          charOffset: 0,
          overrideMode: overrideMode,
        );
      }
      await stop();
      return const AudioActionResult(errorMessage: '目前章節沒有可朗讀文字。');
    }

    final startSegIdx = SpeechSentenceChunker.segmentIndexForOffset(
      builtSegments,
      charOffset,
    ).clamp(0, builtSegments.length - 1);

    await _bridge.configureSession();
    _queuedPlaybackId = null;
    _queuedSegmentIndex = null;
    final startSeg = builtSegments[startSegIdx];
    final startRole = _activeCast.roleById(startSeg.speakerRoleId);
    const initialChapterBufferCount = 3;
    final initialBufferEnd = (startSegIdx + initialChapterBufferCount).clamp(
      startSegIdx,
      builtSegments.length,
    );
    final isInitialBufferWarm =
        engineType == TtsEngineType.iosSystem ||
        (engineType == TtsEngineType.localKokoro
            ? _areSegmentsWarmInRange(
                bookId: book.id,
                chapterId: chapter.id,
                segments: builtSegments,
                startIndex: startSegIdx,
                endIndexExclusive: initialBufferEnd,
                engineType: engineType,
                speechLanguage: speechLanguage,
              )
            : _lookupMemoryClipPath(
                  bookId: book.id,
                  chapterId: chapter.id,
                  segment: startSeg,
                  role: startRole,
                  engineType: engineType,
                  speechLanguage: speechLanguage,
                ) !=
                null);
    final alreadyPlaying = _state.isPlaying;
    _state = _state.copyWith(
      bookId: book.id,
      chapterIndex: safeChapterIdx,
      charOffset: startSeg.startCharOffset,
      status: (alreadyPlaying && isInitialBufferWarm)
          ? AudioPlaybackStatus.playing
          : AudioPlaybackStatus.preparing,
      playbackRate: playbackRate,
      activeEngine: engineType,
      narrationMode: narrationMode,
      speechLanguage: speechLanguage,
      dramaMode: dramaMode,
      totalSegments: builtSegments.length,
      isBuffering: !isInitialBufferWarm,
      clearError: true,
    );
    _safeNotify();

    // Pre-buffer the opening 3 segments (~25-30s of audio) once per chapter so
    // playback starts quickly (~3s), while the background pump immediately
    // synthesizes the entire rest of the chapter ahead of playback.
    if (engineType == TtsEngineType.localKokoro && !isInitialBufferWarm) {
      await _preloadChapterSegments(
        book: book,
        chapter: chapter,
        segments: builtSegments,
        startIndex: startSegIdx,
        endIndexExclusive: initialBufferEnd,
        engineType: engineType,
        rate: playbackRate,
        generation: generation,
      );
      if (_disposed || generation != _playGeneration) {
        return const AudioActionResult(ok: false);
      }
    }

    return _playSegmentAt(startSegIdx, generation: generation);
  }

  /// Convenience helper: opens a book by [bookId] from [LibraryController] at
  /// its saved progress and immediately starts listening.
  Future<AudioActionResult> startListeningById(
    String bookId, {
    int? chapterIndex,
    int? charOffset,
  }) async {
    final library = _library;
    if (library == null) {
      return const AudioActionResult(errorMessage: '書庫尚未就緒。');
    }
    final loaded = (_activeBook != null && _activeBook!.id == bookId)
        ? _activeBook!
        : await library.loadFullBook(bookId);
    if (loaded == null) {
      return const AudioActionResult(errorMessage: '找不到此書本內容，無法開始聽書。');
    }
    final saved = library.progressFor(bookId);
    return startListening(
      book: loaded,
      chapterIndex: chapterIndex ?? saved?.chapterIndex ?? 0,
      charOffset: charOffset ?? saved?.charOffset ?? 0,
    );
  }

  void _cancelBufferingTimer() {
    _bufferingIndicatorTimer?.cancel();
    _bufferingIndicatorTimer = null;
  }

  String? _resolveEngineIdSync(
    TtsEngineType engineType,
    AudioSpeechLanguage speechLanguage,
  ) {
    if (engineType == TtsEngineType.localKokoro) {
      final local = _kokoroEngine;
      if (local is SherpaKokoroTtsEngine) {
        local.configureLanguage(
          speechLanguage,
          preferKokoroForMandarin: _kokoroStatus.isInstalled,
        );
      }
      return local?.engineId;
    }
    if (engineType == TtsEngineType.cloudByok) {
      return _cloudEngine?.engineId;
    }
    return null;
  }

  String _cacheKeyForSegment({
    required String engineId,
    required SpeechSegment segment,
    required VoiceRole role,
    required TtsEngineType engineType,
    required AudioSpeechLanguage speechLanguage,
  }) {
    final voiceId =
        role.providerVoiceId ?? VoicePresetCatalog.defaultNarratorId;
    final voiceScope = engineType == TtsEngineType.cloudByok && _isDramaMode
        ? '${speechLanguage.name}|$voiceId|drama_${segment.emotion.name}'
        : '${speechLanguage.name}|$voiceId|dsp2';
    return DiskAudioCacheStore.buildCacheKey(
      engineId: engineId,
      voiceId: voiceScope,
      playbackRate: 1.0,
      pitch: 1.0,
      text: segment.text,
    );
  }

  String? _buildInflightClipKey({
    required String bookId,
    required String chapterId,
    required SpeechSegment segment,
    required VoiceRole role,
    required TtsEngineType engineType,
    required AudioSpeechLanguage speechLanguage,
  }) {
    final engineId = _resolveEngineIdSync(engineType, speechLanguage);
    if (engineId == null) {
      return null;
    }
    final key = _cacheKeyForSegment(
      engineId: engineId,
      segment: segment,
      role: role,
      engineType: engineType,
      speechLanguage: speechLanguage,
    );
    return '$bookId:$chapterId:$key';
  }

  ProsodyProfile _resolveSegmentProsody(
    int segmentIndex, {
    required SpeechSegment segment,
    required VoiceRole role,
    required TtsEngineType engineType,
    required AudioSpeechLanguage speechLanguage,
  }) {
    final attached = segment.prosody;
    if (attached != null) {
      return attached;
    }
    final prev = segmentIndex > 0 && segmentIndex - 1 < _segments.length
        ? _segments[segmentIndex - 1]
        : null;
    return ProsodyPlanner.plan(
      segment: segment,
      role: role,
      previousSegment: prev,
      dramaMode: _isDramaMode,
      isMultiSpeakerModel: _isMultiSpeakerModel(engineType, speechLanguage),
    );
  }

  String? _lookupMemoryClipPath({
    required String bookId,
    required String chapterId,
    required SpeechSegment segment,
    required VoiceRole role,
    required TtsEngineType engineType,
    required AudioSpeechLanguage speechLanguage,
  }) {
    final inflightKey = _buildInflightClipKey(
      bookId: bookId,
      chapterId: chapterId,
      segment: segment,
      role: role,
      engineType: engineType,
      speechLanguage: speechLanguage,
    );
    if (inflightKey == null) {
      return null;
    }
    return _memoryClipPaths[inflightKey];
  }

  void _rememberClipPath(String inflightKey, String path) {
    if (_memoryClipPaths.length >= 2048) {
      _memoryClipPaths.remove(_memoryClipPaths.keys.first);
    }
    _memoryClipPaths[inflightKey] = path;
  }

  bool _areSegmentsWarmInRange({
    required String bookId,
    required String chapterId,
    required List<SpeechSegment> segments,
    required int startIndex,
    required int endIndexExclusive,
    required TtsEngineType engineType,
    required AudioSpeechLanguage speechLanguage,
  }) {
    final safeEnd = endIndexExclusive.clamp(startIndex, segments.length);
    for (var i = startIndex; i < safeEnd; i++) {
      final seg = segments[i];
      final role = _activeCast.roleById(seg.speakerRoleId);
      if (_lookupMemoryClipPath(
            bookId: bookId,
            chapterId: chapterId,
            segment: seg,
            role: role,
            engineType: engineType,
            speechLanguage: speechLanguage,
          ) ==
          null) {
        return false;
      }
    }
    return true;
  }

  Future<void> _preloadChapterSegments({
    required Book book,
    required Chapter chapter,
    required List<SpeechSegment> segments,
    required int startIndex,
    required int endIndexExclusive,
    required TtsEngineType engineType,
    required double rate,
    required int generation,
  }) async {
    if (_cache == null) {
      return;
    }
    final safeEnd = endIndexExclusive.clamp(startIndex, segments.length);
    for (var i = startIndex; i < safeEnd; i++) {
      if (_disposed || generation != _playGeneration) {
        return;
      }
      final seg = segments[i];
      final role = _activeCast.roleById(seg.speakerRoleId);
      try {
        await _synthesizeOrGetCachedClip(
          book: book,
          chapter: chapter,
          segment: seg,
          role: role,
          engineType: engineType,
          rate: rate,
          prosody: seg.prosody,
        );
      } catch (_) {
        // Stop chapter preloading on synthesis error so _playSegmentAt can
        // surface or fall back cleanly on the primary playback path.
        return;
      }
    }
  }

  void _syncReaderProgressForSegment(
    Book book,
    Chapter chapter,
    SpeechSegment seg,
  ) {
    if (_reader != null && _reader.openBook?.id == book.id) {
      final frac = chapter.content.isEmpty
          ? 0.0
          : (seg.startCharOffset / chapter.content.length).clamp(0.0, 1.0);
      _reader.saveProgress(
        chapterIndex: _state.chapterIndex,
        charOffset: seg.startCharOffset,
        percent: (_state.chapterIndex + frac) / book.chapters.length,
        mode: PlaybackMode.listen,
      );
    }
  }

  Future<AudioActionResult> _playSegmentAt(
    int segmentIndex, {
    required int generation,
  }) async {
    if (_disposed || generation != _playGeneration) {
      return const AudioActionResult(ok: false);
    }
    final book = _activeBook;
    if (book == null || segmentIndex < 0 || segmentIndex >= _segments.length) {
      return const AudioActionResult(ok: false);
    }

    _cancelBufferingTimer();
    _queuedPlaybackId = null;
    _queuedSegmentIndex = null;

    final seg = _segments[segmentIndex];
    final role = _activeCast.roleById(seg.speakerRoleId);
    final preset = VoicePresetCatalog.resolveForRole(role);
    final chapter = book.chapters[_state.chapterIndex];
    final engineType = resolveEffectiveEngine();
    final rate = _settings?.settings.audioPlaybackRate ?? _state.playbackRate;
    final speechLanguage =
        _settings?.settings.audioSpeechLanguage ?? _state.speechLanguage;
    final dramaMode = _isDramaMode;
    final prosody = _resolveSegmentProsody(
      segmentIndex,
      segment: seg,
      role: role,
      engineType: engineType,
      speechLanguage: speechLanguage,
    );
    final playbackId = _uuid.v4();

    final isWarmHit =
        engineType == TtsEngineType.iosSystem ||
        _lookupMemoryClipPath(
              bookId: book.id,
              chapterId: chapter.id,
              segment: seg,
              role: role,
              engineType: engineType,
              speechLanguage: speechLanguage,
            ) !=
            null;
    final showImmediateSpinner = !isWarmHit && !_state.isPlaying;

    _state = _state.copyWith(
      chapterIndex: _state.chapterIndex,
      charOffset: seg.startCharOffset,
      activeSpeakerRoleId: role.id,
      activeSegmentIndex: segmentIndex,
      activeSegmentStartOffset: seg.startCharOffset,
      activeSegmentEndOffset: seg.endCharOffset,
      totalSegments: _segments.length,
      playbackRate: rate,
      activeEngine: engineType,
      speechLanguage: speechLanguage,
      dramaMode: dramaMode,
      isBuffering: showImmediateSpinner,
      clearError: true,
    );
    _safeNotify();

    // Debounce mid-playback buffering spinner so cached/fast clips never flash.
    if (!isWarmHit && !showImmediateSpinner) {
      _bufferingIndicatorTimer = Timer(const Duration(milliseconds: 220), () {
        if (_disposed || generation != _playGeneration) {
          return;
        }
        if (!_state.isBuffering) {
          _state = _state.copyWith(isBuffering: true);
          _safeNotify();
        }
      });
    }

    // Sync unified reading/listening progress immediately.
    _syncReaderProgressForSegment(book, chapter, seg);

    try {
      if (engineType == TtsEngineType.iosSystem) {
        final effectiveGender = role.gender == VoiceGender.unspecified
            ? preset.gender
            : role.gender;
        final configuredVoiceId = role.type == VoiceRoleType.narrator
            ? _settings?.settings.audioSystemVoiceId
            : null;
        final effectiveRate = dramaMode
            ? (rate * prosody.rateMul).clamp(0.5, 2.0)
            : (rate * role.speed).clamp(0.5, 2.0);
        final effectivePitch = dramaMode ? prosody.pitchMultiplier : role.pitch;

        _activePlaybackId = playbackId;
        await _bridge.speakSystemText(
          playbackId: playbackId,
          text: seg.text,
          voiceId: configuredVoiceId,
          gender: effectiveGender.name,
          speechLanguage: speechLanguage.name,
          rate: effectiveRate,
          pitch: effectivePitch,
          gainDb: prosody.gainDb,
          leadPauseMs: prosody.leadPauseMs,
          trailPauseMs: prosody.trailPauseMs,
        );
      } else {
        final effectiveFileRate = dramaMode
            ? (rate * prosody.rateMul).clamp(0.5, 2.0)
            : rate;
        try {
          var clipPath = await _synthesizeOrGetCachedClip(
            book: book,
            chapter: chapter,
            segment: seg,
            role: role,
            engineType: engineType,
            rate: rate,
            prosody: prosody,
          );
          _cancelBufferingTimer();
          if (_disposed || generation != _playGeneration) {
            return const AudioActionResult(ok: false);
          }
          _activePlaybackId = playbackId;
          try {
            await _bridge.playAudioFile(
              playbackId: playbackId,
              path: clipPath,
              rate: effectiveFileRate,
              userRate: rate,
              pitchCents: prosody.pitchCents,
              gainDb: prosody.gainDb,
              leadPauseMs: prosody.leadPauseMs,
              trailPauseMs: prosody.trailPauseMs,
            );
          } catch (_) {
            // Self-heal if a cached clip was truncated or corrupted on disk:
            // delete it, re-synthesize once cleanly, and retry playback.
            final badKey = _buildInflightClipKey(
              bookId: book.id,
              chapterId: chapter.id,
              segment: seg,
              role: role,
              engineType: engineType,
              speechLanguage: speechLanguage,
            );
            if (badKey != null) {
              _memoryClipPaths.remove(badKey);
            }
            await _cache?.deleteClipAtPath(clipPath);
            if (_disposed || generation != _playGeneration) {
              return const AudioActionResult(ok: false);
            }
            clipPath = await _synthesizeOrGetCachedClip(
              book: book,
              chapter: chapter,
              segment: seg,
              role: role,
              engineType: engineType,
              rate: rate,
              prosody: prosody,
              forceResynthesize: true,
            );
            if (_disposed || generation != _playGeneration) {
              return const AudioActionResult(ok: false);
            }
            _activePlaybackId = playbackId;
            await _bridge.playAudioFile(
              playbackId: playbackId,
              path: clipPath,
              rate: effectiveFileRate,
              userRate: rate,
              pitchCents: prosody.pitchCents,
              gainDb: prosody.gainDb,
              leadPauseMs: prosody.leadPauseMs,
              trailPauseMs: prosody.trailPauseMs,
            );
          }
        } catch (e) {
          _cancelBufferingTimer();
          if (engineType == TtsEngineType.localKokoro) {
            // If offline neural pack encounters a runtime issue, continue with
            // built-in bilingual iosSystem so the audio bar never drops out.
            final effectiveGender = role.gender == VoiceGender.unspecified
                ? preset.gender
                : role.gender;
            final fallbackRate = dramaMode
                ? (rate * prosody.rateMul).clamp(0.5, 2.0)
                : (rate * role.speed).clamp(0.5, 2.0);
            final fallbackPitch = dramaMode
                ? prosody.pitchMultiplier
                : role.pitch;
            _state = _state.copyWith(activeEngine: TtsEngineType.iosSystem);
            _activePlaybackId = playbackId;
            await _bridge.speakSystemText(
              playbackId: playbackId,
              text: seg.text,
              voiceId: null,
              gender: effectiveGender.name,
              speechLanguage: speechLanguage.name,
              rate: fallbackRate,
              pitch: fallbackPitch,
              gainDb: prosody.gainDb,
              leadPauseMs: prosody.leadPauseMs,
              trailPauseMs: prosody.trailPauseMs,
            );
          } else {
            rethrow;
          }
        }
      }

      _cancelBufferingTimer();
      if (_disposed || generation != _playGeneration) {
        return const AudioActionResult(ok: false);
      }
      _state = _state.copyWith(
        status: AudioPlaybackStatus.playing,
        isBuffering: false,
      );
      _safeNotify();

      if (engineType != TtsEngineType.iosSystem) {
        _queueNextSegmentIfReady();
        unawaited(_pumpPrefetchQueue(generation));
      }

      await _bridge.updateNowPlaying(
        bookTitle: book.title,
        chapterTitle: chapter.title,
        speakerName: role.name,
        isPlaying: true,
        rate: rate,
      );
      return const AudioActionResult(ok: true);
    } on AiConsentRequiredException catch (e) {
      _cancelBufferingTimer();
      _activePlaybackId = null;
      _state = _state.copyWith(
        status: AudioPlaybackStatus.paused,
        isBuffering: false,
      );
      _safeNotify();
      return AudioActionResult(consentRequiredHost: e.targetHost);
    } catch (e) {
      _cancelBufferingTimer();
      _activePlaybackId = null;
      _state = _state.copyWith(
        status: AudioPlaybackStatus.error,
        isBuffering: false,
        errorMessage: '$e',
      );
      _safeNotify();
      return AudioActionResult(errorMessage: '$e');
    }
  }

  Future<String> _synthesizeOrGetCachedClip({
    required Book book,
    required Chapter chapter,
    required SpeechSegment segment,
    required VoiceRole role,
    required TtsEngineType engineType,
    required double rate,
    ProsodyProfile? prosody,
    bool forceResynthesize = false,
  }) async {
    final engine = await _prepareNeuralEngine(engineType);
    final speechLanguage =
        _settings?.settings.audioSpeechLanguage ?? _state.speechLanguage;
    const synthRate = 1.0;
    final key = _cacheKeyForSegment(
      engineId: engine.engineId,
      segment: segment,
      role: role,
      engineType: engineType,
      speechLanguage: speechLanguage,
    );
    final inflightKey = '${book.id}:${chapter.id}:$key';

    if (!forceResynthesize) {
      final inMemory = _memoryClipPaths[inflightKey];
      if (inMemory != null) {
        return inMemory;
      }
      if (_cache != null) {
        final existing = await _cache.getCachedClipPath(
          bookId: book.id,
          chapterId: chapter.id,
          cacheKey: key,
        );
        if (existing != null) {
          _rememberClipPath(inflightKey, existing);
          return existing;
        }
      }
      final inflight = _inflightClips[inflightKey];
      if (inflight != null) {
        return inflight;
      }
    }

    final effectiveProsody = prosody ?? segment.prosody;
    final effectiveEmotionTag = _isDramaMode ? segment.emotionTag : null;
    final future = () async {
      final chunk = await engine.synthesize(
        text: segment.text,
        role: role,
        emotionTag: effectiveEmotionTag,
        playbackRate: synthRate,
        prosody: effectiveProsody,
      );
      if (_cache == null) {
        throw StateError('找不到本地音訊快取儲存區。');
      }
      final savedPath = await _cache.putCachedClip(
        bookId: book.id,
        chapterId: chapter.id,
        cacheKey: key,
        chunk: chunk,
      );
      _rememberClipPath(inflightKey, savedPath);
      unawaited(refreshCacheSize());
      return savedPath;
    }();

    _inflightClips[inflightKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inflightClips[inflightKey], future)) {
        _inflightClips.remove(inflightKey);
      }
    }
  }

  Future<MultiRoleTtsEngine> _prepareNeuralEngine(TtsEngineType type) async {
    if (type == TtsEngineType.localKokoro) {
      final local = _kokoroEngine;
      if (local == null) {
        throw StateError('離線 AI 語音引擎尚未初始化。');
      }
      if (local is SherpaKokoroTtsEngine) {
        final lang =
            _settings?.settings.audioSpeechLanguage ??
            AudioSpeechLanguage.mandarin;
        local.configureLanguage(
          lang,
          preferKokoroForMandarin: _kokoroStatus.isInstalled,
        );
      }
      return local;
    }
    if (type == TtsEngineType.cloudByok) {
      final cloud = _cloudEngine;
      if (cloud == null) {
        throw StateError('雲端語音引擎尚未初始化。');
      }
      if (cloud is CloudOpenAiTtsEngine && _settings != null) {
        final s = _settings.settings;
        final key = (await _settings.readEffectiveTtsApiKey()) ?? '';
        cloud.configure(
          baseUrl: s.audioCloudBaseUrl,
          apiKey: key,
          model: s.audioCloudModel,
          consentedHost: s.audioCloudConsentedHost,
          speechLanguage: s.audioSpeechLanguage,
          dramaMode: s.audioDramaMode,
        );
      }
      return cloud;
    }
    throw StateError('目前引擎不需要離線音檔合成。');
  }

  /// Hands the next ready clip directly to the native iOS player so sentence
  /// transitions happen gaplessly (<1 ms) with zero Dart round-trip delay.
  void _queueNextSegmentIfReady() {
    if (_disposed || !_state.isPlaying) {
      return;
    }
    final book = _activeBook;
    if (book == null ||
        _state.chapterIndex < 0 ||
        _state.chapterIndex >= book.chapters.length) {
      return;
    }
    final engineType = resolveEffectiveEngine();
    if (engineType == TtsEngineType.iosSystem) {
      return;
    }
    final nextIdx = _state.activeSegmentIndex + 1;
    if (nextIdx <= 0 || nextIdx >= _segments.length) {
      return;
    }
    if (_queuedSegmentIndex == nextIdx && _queuedPlaybackId != null) {
      return;
    }
    final chapter = book.chapters[_state.chapterIndex];
    final nextSeg = _segments[nextIdx];
    final nextRole = _activeCast.roleById(nextSeg.speakerRoleId);
    final speechLanguage =
        _settings?.settings.audioSpeechLanguage ?? _state.speechLanguage;
    final nextPath = _lookupMemoryClipPath(
      bookId: book.id,
      chapterId: chapter.id,
      segment: nextSeg,
      role: nextRole,
      engineType: engineType,
      speechLanguage: speechLanguage,
    );
    if (nextPath == null) {
      return;
    }
    final dramaMode = _isDramaMode;
    final nextProsody = _resolveSegmentProsody(
      nextIdx,
      segment: nextSeg,
      role: nextRole,
      engineType: engineType,
      speechLanguage: speechLanguage,
    );
    final nextRate = dramaMode
        ? (_state.playbackRate * nextProsody.rateMul).clamp(0.5, 2.0)
        : _state.playbackRate;
    final nextPlaybackId = _uuid.v4();
    _queuedPlaybackId = nextPlaybackId;
    _queuedSegmentIndex = nextIdx;
    unawaited(
      _bridge.queueNextAudioFile(
        playbackId: nextPlaybackId,
        path: nextPath,
        rate: nextRate,
        userRate: _state.playbackRate,
        pitchCents: nextProsody.pitchCents,
        gainDb: nextProsody.gainDb,
        leadPauseMs: nextProsody.leadPauseMs,
        trailPauseMs: nextProsody.trailPauseMs,
      ),
    );
  }

  /// Single rolling background look-ahead pump keeping up to 6 upcoming
  /// segments (plus the next chapter's opening 2 segments) pre-synthesized.
  Future<void> _pumpPrefetchQueue(int generation) async {
    if (_cache == null) {
      return;
    }
    if (_isPrefetchPumpRunning) {
      _prefetchRestartRequested = true;
      return;
    }
    final engineType = resolveEffectiveEngine();
    if (engineType == TtsEngineType.iosSystem) {
      return;
    }

    _isPrefetchPumpRunning = true;
    _prefetchRestartRequested = false;
    try {
      final isLocalNeural = engineType == TtsEngineType.localKokoro;
      while (!_disposed &&
          generation == _playGeneration &&
          (_state.isPlaying || _state.isPreparing)) {
        final book = _activeBook;
        if (book == null ||
            _state.chapterIndex < 0 ||
            _state.chapterIndex >= book.chapters.length) {
          break;
        }
        final chapter = book.chapters[_state.chapterIndex];
        final speechLanguage =
            _settings?.settings.audioSpeechLanguage ?? _state.speechLanguage;
        final currentIdx = _state.activeSegmentIndex;
        final lookAheadCount = isLocalNeural ? _segments.length : 6;
        int? targetIdx;

        for (var offset = 1; offset <= lookAheadCount; offset++) {
          final candidate = currentIdx + offset;
          if (candidate >= _segments.length) {
            break;
          }
          final seg = _segments[candidate];
          final role = _activeCast.roleById(seg.speakerRoleId);
          if (_lookupMemoryClipPath(
                bookId: book.id,
                chapterId: chapter.id,
                segment: seg,
                role: role,
                engineType: engineType,
                speechLanguage: speechLanguage,
              ) ==
              null) {
            targetIdx = candidate;
            break;
          }
        }

        if (targetIdx != null) {
          final seg = _segments[targetIdx];
          final role = _activeCast.roleById(seg.speakerRoleId);
          try {
            await _synthesizeOrGetCachedClip(
              book: book,
              chapter: chapter,
              segment: seg,
              role: role,
              engineType: engineType,
              rate: _state.playbackRate,
              prosody: seg.prosody,
            );
          } catch (_) {
            // Prefetch failure is non-fatal; primary playback surfaces errors.
            break;
          }
          if (!_disposed &&
              generation == _playGeneration &&
              targetIdx == _state.activeSegmentIndex + 1) {
            _queueNextSegmentIfReady();
          }
          continue;
        }

        // All look-ahead clips in the current chapter are ready!
        // Make sure the immediate next clip is queued on native side.
        _queueNextSegmentIfReady();

        // Once the entire current chapter is synthesized (or near its end),
        // pre-warm opening 3 clips of the next chapter so chapter transitions
        // start immediately with zero loading pause.
        final remainingInChapter = _segments.length - 1 - currentIdx;
        if ((isLocalNeural || remainingInChapter <= 2) &&
            _state.chapterIndex + 1 < book.chapters.length) {
          final nextChapter = book.chapters[_state.chapterIndex + 1];
          final nextScript = await _analyzeAndAnnotateScript(book, nextChapter);
          if (_disposed || generation != _playGeneration) {
            break;
          }
          final nextSegs = _buildPlannedSegments(
            chapter: nextChapter,
            script: nextScript,
            narrationMode: _state.narrationMode,
            engineType: engineType,
            speechLanguage: speechLanguage,
            dramaMode: _isDramaMode,
          );
          for (var i = 0; i < nextSegs.length && i < 3; i++) {
            if (_disposed || generation != _playGeneration) {
              break;
            }
            final seg = nextSegs[i];
            final role = _activeCast.roleById(seg.speakerRoleId);
            if (_lookupMemoryClipPath(
                  bookId: book.id,
                  chapterId: nextChapter.id,
                  segment: seg,
                  role: role,
                  engineType: engineType,
                  speechLanguage: speechLanguage,
                ) !=
                null) {
              continue;
            }
            try {
              await _synthesizeOrGetCachedClip(
                book: book,
                chapter: nextChapter,
                segment: seg,
                role: role,
                engineType: engineType,
                rate: _state.playbackRate,
                prosody: seg.prosody,
              );
            } catch (_) {
              break;
            }
          }
        }
        break;
      }
    } finally {
      _isPrefetchPumpRunning = false;
      if (_prefetchRestartRequested &&
          !_disposed &&
          (_state.isPlaying || _state.isPreparing)) {
        _prefetchRestartRequested = false;
        unawaited(_pumpPrefetchQueue(_playGeneration));
      }
    }
  }

  void _onQueuedSegmentStarted(int nextIdx) {
    final book = _activeBook;
    if (_disposed ||
        book == null ||
        nextIdx < 0 ||
        nextIdx >= _segments.length ||
        _state.chapterIndex < 0 ||
        _state.chapterIndex >= book.chapters.length) {
      return;
    }
    _cancelBufferingTimer();
    final seg = _segments[nextIdx];
    final role = _activeCast.roleById(seg.speakerRoleId);
    final chapter = book.chapters[_state.chapterIndex];
    final rate = _settings?.settings.audioPlaybackRate ?? _state.playbackRate;

    _state = _state.copyWith(
      charOffset: seg.startCharOffset,
      activeSpeakerRoleId: role.id,
      activeSegmentIndex: nextIdx,
      activeSegmentStartOffset: seg.startCharOffset,
      activeSegmentEndOffset: seg.endCharOffset,
      status: AudioPlaybackStatus.playing,
      isBuffering: false,
      clearError: true,
    );
    _safeNotify();

    _syncReaderProgressForSegment(book, chapter, seg);
    unawaited(
      _bridge.updateNowPlaying(
        bookTitle: book.title,
        chapterTitle: chapter.title,
        speakerName: role.name,
        isPlaying: true,
        rate: rate,
      ),
    );
    _queueNextSegmentIfReady();
    unawaited(_pumpPrefetchQueue(_playGeneration));
  }

  void _onBridgeEvent(AudiobookBridgeEvent event) {
    if (_disposed) {
      return;
    }
    switch (event) {
      case BridgeWordRangeEvent():
        if (event.playbackId != _activePlaybackId) {
          return;
        }
        final seg = currentSegment;
        final book = _activeBook;
        if (seg == null || book == null) {
          return;
        }
        final liveOffset = (seg.startCharOffset + event.location).clamp(
          seg.startCharOffset,
          seg.endCharOffset,
        );
        if (liveOffset != _state.charOffset) {
          _state = _state.copyWith(charOffset: liveOffset);
          _safeNotify();
        }
      case BridgeQueuedStartedEvent():
        if (event.playbackId != _queuedPlaybackId ||
            _queuedSegmentIndex == null) {
          return;
        }
        final nextIdx = _queuedSegmentIndex!;
        _activePlaybackId = event.playbackId;
        _queuedPlaybackId = null;
        _queuedSegmentIndex = null;
        _onQueuedSegmentStarted(nextIdx);
      case BridgeCompletedEvent():
        if (event.playbackId != _activePlaybackId) {
          return;
        }
        _activePlaybackId = null;
        unawaited(_advanceAfterSegmentCompleted());
      case BridgeRemoteCommandEvent():
        switch (event.command) {
          case 'play':
            if (_state.isPaused) {
              unawaited(resume());
            } else if (!_state.isPlaying && _activeBook != null) {
              unawaited(
                startListening(
                  book: _activeBook!,
                  chapterIndex: _state.chapterIndex,
                  charOffset: _state.charOffset,
                ),
              );
            }
          case 'pause':
            if (_state.isPlaying) {
              unawaited(pause());
            }
          case 'toggle':
            unawaited(togglePlayPause());
          case 'next':
            unawaited(nextSegment());
          case 'previous':
            unawaited(previousSegment());
        }
      case BridgeErrorEvent():
        _activePlaybackId = null;
        _state = _state.copyWith(
          status: AudioPlaybackStatus.error,
          isBuffering: false,
          errorMessage: event.message,
        );
        _safeNotify();
    }
  }

  Future<void> _advanceAfterSegmentCompleted() async {
    if (_disposed || _state.status != AudioPlaybackStatus.playing) {
      return;
    }
    final generation = _playGeneration;
    final nextSegIdx = _state.activeSegmentIndex + 1;
    if (nextSegIdx < _segments.length) {
      await _playSegmentAt(nextSegIdx, generation: generation);
      return;
    }

    // Reached end of chapter! Check chapter-count sleep timer first.
    if (_state.sleepTimerMode == SleepTimerMode.endOfChapter ||
        _state.sleepTimerMode == SleepTimerMode.endOfTwoChapters) {
      _remainingChaptersForSleep--;
      if (_remainingChaptersForSleep <= 0) {
        await pause();
        setSleepTimer(SleepTimerMode.off);
        return;
      }
    }

    final book = _activeBook;
    if (book != null && _state.chapterIndex + 1 < book.chapters.length) {
      await startListening(
        book: book,
        chapterIndex: _state.chapterIndex + 1,
        charOffset: 0,
      );
      return;
    }

    // Finished entire book cleanly.
    await stop();
  }

  Future<void> togglePlayPause() async {
    if (_state.isPlaying) {
      await pause();
    } else if (_state.isPaused && _activeBook != null) {
      await resume();
    } else if (_activeBook != null) {
      await startListening(
        book: _activeBook!,
        chapterIndex: _state.chapterIndex,
        charOffset: _state.charOffset,
      );
    }
  }

  Future<void> pause() async {
    if (!_state.isPlaying && !_state.isPreparing) {
      return;
    }
    _cancelBufferingTimer();
    final pausedWhileBuffering = _state.isBuffering || _state.isPreparing;
    _playGeneration++;
    if (pausedWhileBuffering) {
      _activePlaybackId = null;
      _queuedPlaybackId = null;
      _queuedSegmentIndex = null;
    }
    await _bridge.pause();
    _state = _state.copyWith(
      status: AudioPlaybackStatus.paused,
      isBuffering: false,
    );
    _safeNotify();
    final book = _activeBook;
    if (book != null) {
      final chapter = book.chapters[_state.chapterIndex];
      final role = _activeCast.roleById(
        _state.activeSpeakerRoleId ?? 'narrator',
      );
      await _bridge.updateNowPlaying(
        bookTitle: book.title,
        chapterTitle: chapter.title,
        speakerName: role.name,
        isPlaying: false,
        rate: _state.playbackRate,
      );
    }
  }

  Future<void> resume() async {
    final book = _activeBook;
    if (book == null) {
      return;
    }
    // If paused mid-utterance in native bridge with matching activePlaybackId,
    // attempt native resume; if native player wasn't active (e.g., paused while
    // synthesizing or evicted by OS), fall back cleanly to startListening.
    if (_activePlaybackId != null) {
      final generation = ++_playGeneration;
      final resumed = await _bridge.resume(rate: _state.playbackRate);
      if (_disposed || generation != _playGeneration) return;
      if (resumed) {
        _state = _state.copyWith(status: AudioPlaybackStatus.playing);
        _safeNotify();
        _queueNextSegmentIfReady();
        unawaited(_pumpPrefetchQueue(generation));
        final chapter = book.chapters[_state.chapterIndex];
        final role = _activeCast.roleById(
          _state.activeSpeakerRoleId ?? 'narrator',
        );
        await _bridge.updateNowPlaying(
          bookTitle: book.title,
          chapterTitle: chapter.title,
          speakerName: role.name,
          isPlaying: true,
          rate: _state.playbackRate,
        );
        return;
      }
      _activePlaybackId = null;
      _queuedPlaybackId = null;
      _queuedSegmentIndex = null;
    }
    await startListening(
      book: book,
      chapterIndex: _state.chapterIndex,
      charOffset: _state.charOffset,
    );
  }

  Future<void> stop() async {
    _cancelBufferingTimer();
    _playGeneration++;
    _activePlaybackId = null;
    _queuedPlaybackId = null;
    _queuedSegmentIndex = null;
    _sleepCountdownTimer?.cancel();
    _sleepCountdownTimer = null;
    await _bridge.stop();
    _state = _state.copyWith(
      status: AudioPlaybackStatus.idle,
      activeSegmentIndex: -1,
      activeSegmentStartOffset: 0,
      activeSegmentEndOffset: 0,
      isBuffering: false,
      sleepTimerMode: SleepTimerMode.off,
      sleepRemainingSeconds: 0,
      clearActiveSpeakerRoleId: true,
      clearError: true,
    );
    _safeNotify();
  }

  Future<void> jumpToSegment(int index) async {
    if (_activeBook == null || index < 0 || index >= _segments.length) {
      return;
    }
    final generation = ++_playGeneration;
    await _bridge.stop();
    await _playSegmentAt(index, generation: generation);
  }

  Future<void> nextSegment() async {
    if (_activeBook == null) return;
    final nextIdx = _state.activeSegmentIndex + 1;
    if (nextIdx < _segments.length) {
      await jumpToSegment(nextIdx);
    } else {
      await nextChapter();
    }
  }

  Future<void> previousSegment() async {
    if (_activeBook == null) return;
    final prevIdx = _state.activeSegmentIndex - 1;
    if (prevIdx >= 0) {
      await jumpToSegment(prevIdx);
    } else {
      await previousChapter();
    }
  }

  Future<void> nextChapter() async {
    final book = _activeBook;
    if (book == null || _state.chapterIndex + 1 >= book.chapters.length) {
      return;
    }
    await startListening(
      book: book,
      chapterIndex: _state.chapterIndex + 1,
      charOffset: 0,
    );
  }

  Future<void> previousChapter() async {
    final book = _activeBook;
    if (book == null || _state.chapterIndex <= 0) {
      return;
    }
    await startListening(
      book: book,
      chapterIndex: _state.chapterIndex - 1,
      charOffset: 0,
    );
  }

  Future<void> setPlaybackRate(double rate) async {
    final clamped = rate.clamp(0.5, 2.0);
    await _settings?.updateAudioSettings(playbackRate: clamped);
    _state = _state.copyWith(playbackRate: clamped);
    final activeRateMul = _isDramaMode
        ? (currentSegment?.prosody?.rateMul ?? 1.0)
        : 1.0;
    await _bridge.setRate((clamped * activeRateMul).clamp(0.5, 2.0));
    if (_state.isPlaying) {
      _queuedPlaybackId = null;
      _queuedSegmentIndex = null;
      _queueNextSegmentIfReady();
    }
    final book = _activeBook;
    if (book != null &&
        _state.hasActiveSession &&
        _state.chapterIndex >= 0 &&
        _state.chapterIndex < book.chapters.length) {
      final chapter = book.chapters[_state.chapterIndex];
      final role = _activeCast.roleById(
        _state.activeSpeakerRoleId ?? 'narrator',
      );
      await _bridge.updateNowPlaying(
        bookTitle: book.title,
        chapterTitle: chapter.title,
        speakerName: role.name,
        isPlaying: _state.isPlaying,
        rate: clamped,
      );
    }
    _safeNotify();
  }

  /// Toggles expressive radio-drama narration (`廣播劇風`) on or off.
  ///
  /// Recomputes [ProsodyProfile]s in place without invalidating local neural
  /// WAV caches so switching modes takes effect immediately with zero stutter.
  Future<void> setDramaMode(bool enabled) async {
    await _settings?.updateAudioSettings(dramaMode: enabled);
    final engineType = resolveEffectiveEngine();
    final speechLanguage =
        _settings?.settings.audioSpeechLanguage ?? _state.speechLanguage;
    if (_segments.isNotEmpty) {
      _segments = ProsodyPlanner.attachProsody(
        segments: _segments,
        cast: _activeCast,
        dramaMode: enabled,
        isMultiSpeakerModel: _isMultiSpeakerModel(engineType, speechLanguage),
      );
    }
    _queuedPlaybackId = null;
    _queuedSegmentIndex = null;
    _state = _state.copyWith(dramaMode: enabled);
    _safeNotify();

    if (_activeBook != null &&
        _state.isPlaying &&
        _state.activeSegmentIndex >= 0 &&
        _state.activeSegmentIndex < _segments.length) {
      _queueNextSegmentIfReady();
    }
  }

  Future<void> setNarrationMode(AudioNarrationMode mode) async {
    await _settings?.updateAudioSettings(narrationMode: mode);
    _state = _state.copyWith(narrationMode: mode);
    if (_activeBook != null && _state.hasActiveSession) {
      await startListening(
        book: _activeBook!,
        chapterIndex: _state.chapterIndex,
        charOffset: _state.charOffset,
        overrideMode: mode,
      );
    } else if (_activeBook != null) {
      await previewChapterScript(
        book: _activeBook!,
        chapterIndex: _state.chapterIndex,
      );
    }
    _safeNotify();
  }

  /// Switches preferred TTS engine and seamlessly restarts active playback if
  /// a session is running so settings take effect immediately.
  Future<void> setTtsEngine(TtsEngineType engine) async {
    final prevEffective = resolveEffectiveEngine();
    await _settings?.updateAudioSettings(ttsEngine: engine);
    final nextEffective = resolveEffectiveEngine();
    _state = _state.copyWith(activeEngine: nextEffective, clearError: true);

    final activeBook = _activeBook;
    if (activeBook == null ||
        (!_state.hasActiveSession &&
            _state.status != AudioPlaybackStatus.error)) {
      _safeNotify();
      return;
    }

    if (prevEffective == nextEffective &&
        _state.status != AudioPlaybackStatus.error) {
      _safeNotify();
      return;
    }

    if (_state.isPlaying ||
        _state.isPreparing ||
        _state.status == AudioPlaybackStatus.error) {
      _safeNotify();
      await startListening(
        book: activeBook,
        chapterIndex: _state.chapterIndex,
        charOffset: _state.charOffset,
      );
    } else {
      _playGeneration++;
      _activePlaybackId = null;
      await _bridge.stop();
      _state = _state.copyWith(
        status: AudioPlaybackStatus.paused,
        activeEngine: nextEffective,
        isBuffering: false,
        clearError: true,
      );
      _safeNotify();
    }
  }

  /// Updates manual iOS system voice override (or resets to automatic) and
  /// restarts active system-voice narration immediately when playing.
  Future<void> setSystemVoiceOverride(
    String? voiceId, {
    AudioSpeechLanguage? language,
  }) async {
    await _settings?.updateAudioSettings(
      speechLanguage: language,
      systemVoiceId: voiceId,
      clearSystemVoiceId: voiceId == null,
    );
    final effectiveEngine = resolveEffectiveEngine();
    final nextLanguage =
        language ??
        _settings?.settings.audioSpeechLanguage ??
        _state.speechLanguage;
    _state = _state.copyWith(
      speechLanguage: nextLanguage,
      activeEngine: effectiveEngine,
      clearError: true,
    );

    final activeBook = _activeBook;
    if (activeBook == null || !_state.hasActiveSession) {
      _safeNotify();
      return;
    }
    if (_state.isPlaying || _state.isPreparing) {
      _safeNotify();
      await startListening(
        book: activeBook,
        chapterIndex: _state.chapterIndex,
        charOffset: _state.charOffset,
      );
    } else {
      _playGeneration++;
      _activePlaybackId = null;
      await _bridge.stop();
      _safeNotify();
    }
  }

  /// Switches spoken language between Mandarin (`mandarin`) and Cantonese
  /// (`cantonese`), clearing any incompatible manual system voice override and
  /// seamlessly restarting active narration if currently playing.
  Future<void> setSpeechLanguage(AudioSpeechLanguage language) async {
    final currentLang =
        _settings?.settings.audioSpeechLanguage ?? _state.speechLanguage;
    if (currentLang == language &&
        _state.speechLanguage == language &&
        _state.status != AudioPlaybackStatus.error) {
      return;
    }
    final activeBook = _activeBook;
    final hadSession =
        activeBook != null &&
        (_state.hasActiveSession || _state.status == AudioPlaybackStatus.error);
    final wasPlayingOrPreparing =
        _state.isPlaying ||
        _state.isPreparing ||
        _state.status == AudioPlaybackStatus.error;

    await _settings?.updateAudioSettings(
      speechLanguage: language,
      clearSystemVoiceId: currentLang != language,
    );
    final effectiveEngine = resolveEffectiveEngine();
    _state = _state.copyWith(
      speechLanguage: language,
      activeEngine: effectiveEngine,
      clearError: true,
    );
    if (!hadSession) {
      _safeNotify();
      return;
    }

    if (wasPlayingOrPreparing) {
      _safeNotify();
      await startListening(
        book: activeBook,
        chapterIndex: _state.chapterIndex,
        charOffset: _state.charOffset,
      );
    } else {
      // Clear stale native utterance so tapping Play next synthesizes in the
      // newly selected dialect instead of resuming the old paused voice.
      _playGeneration++;
      _activePlaybackId = null;
      await _bridge.stop();
      _state = _state.copyWith(
        status: AudioPlaybackStatus.paused,
        speechLanguage: language,
        activeEngine: effectiveEngine,
        isBuffering: false,
        clearError: true,
      );
      _safeNotify();
    }
  }

  void setSleepTimer(SleepTimerMode mode) {
    _sleepCountdownTimer?.cancel();
    _sleepCountdownTimer = null;

    if (mode == SleepTimerMode.off) {
      _remainingChaptersForSleep = 0;
      _state = _state.copyWith(
        sleepTimerMode: SleepTimerMode.off,
        sleepRemainingSeconds: 0,
      );
      _safeNotify();
      return;
    }

    if (mode == SleepTimerMode.endOfChapter) {
      _remainingChaptersForSleep = 1;
      _state = _state.copyWith(sleepTimerMode: mode, sleepRemainingSeconds: 0);
      _safeNotify();
      return;
    }
    if (mode == SleepTimerMode.endOfTwoChapters) {
      _remainingChaptersForSleep = 2;
      _state = _state.copyWith(sleepTimerMode: mode, sleepRemainingSeconds: 0);
      _safeNotify();
      return;
    }

    final mins = mode.durationMinutes ?? 15;
    _remainingChaptersForSleep = 0;
    _state = _state.copyWith(
      sleepTimerMode: mode,
      sleepRemainingSeconds: mins * 60,
    );
    _safeNotify();

    _sleepCountdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) return;
      final nextSec = _state.sleepRemainingSeconds - 1;
      if (nextSec <= 0) {
        _sleepCountdownTimer?.cancel();
        _sleepCountdownTimer = null;
        _state = _state.copyWith(
          sleepTimerMode: SleepTimerMode.off,
          sleepRemainingSeconds: 0,
        );
        unawaited(pause());
      } else {
        _state = _state.copyWith(sleepRemainingSeconds: nextSec);
        _safeNotify();
      }
    });
  }

  /// Previews one short sample sentence with [preset] using the active engine
  /// (falling back to iOS native speech when Kokoro/Cloud isn't ready).
  Future<AudioActionResult> previewVoicePreset(
    VoicePreset preset, {
    bool preferTraditional = true,
  }) async {
    _playGeneration++;
    await _bridge.configureSession();
    final speechLanguage =
        _settings?.settings.audioSpeechLanguage ?? AudioSpeechLanguage.mandarin;
    final sampleText = speechLanguage == AudioSpeechLanguage.cantonese
        ? (preferTraditional
              ? '你好，歡迎使用書天下廣東話聽書功能，祝你聆聽愉快。'
              : '你好，欢迎使用书天下广东话听书功能，祝你聆听愉快。')
        : preset.sampleLine(preferTraditional);
    final role = preset.toVoiceRole(
      roleId: 'preview_${preset.id}',
      roleName: preset.displayName(preferTraditional),
      type: VoiceRoleType.character,
    );
    final engineType = resolveEffectiveEngine();
    final playbackId = _uuid.v4();
    _activePlaybackId = playbackId;

    try {
      if (engineType == TtsEngineType.iosSystem) {
        await _bridge.speakSystemText(
          playbackId: playbackId,
          text: sampleText,
          voiceId: null,
          gender: preset.gender.name,
          speechLanguage: speechLanguage.name,
          rate: preset.defaultSpeed,
          pitch: preset.defaultPitch,
        );
      } else {
        try {
          final engine = await _prepareNeuralEngine(engineType);
          if (_cache != null) {
            final key = DiskAudioCacheStore.buildCacheKey(
              engineId: engine.engineId,
              voiceId: '${speechLanguage.name}|${preset.id}',
              playbackRate: 1.0,
              pitch: role.pitch,
              text: sampleText,
            );
            final cachedPath = await _cache.getCachedClipPath(
              bookId: '_voice_previews',
              chapterId: 'samples',
              cacheKey: key,
            );
            final path =
                cachedPath ??
                await _cache.putCachedClip(
                  bookId: '_voice_previews',
                  chapterId: 'samples',
                  cacheKey: key,
                  chunk: await engine.synthesize(
                    text: sampleText,
                    role: role,
                    playbackRate: 1.0,
                  ),
                );
            await _bridge.playAudioFile(
              playbackId: playbackId,
              path: path,
              rate: 1.0,
            );
          }
        } catch (_) {
          if (engineType == TtsEngineType.localKokoro) {
            await _bridge.speakSystemText(
              playbackId: playbackId,
              text: sampleText,
              voiceId: null,
              gender: preset.gender.name,
              speechLanguage: speechLanguage.name,
              rate: preset.defaultSpeed,
              pitch: preset.defaultPitch,
            );
          } else {
            rethrow;
          }
        }
      }
      return const AudioActionResult(ok: true);
    } on AiConsentRequiredException catch (e) {
      return AudioActionResult(consentRequiredHost: e.targetHost);
    } catch (e) {
      return AudioActionResult(errorMessage: '$e');
    }
  }

  /// Updates and persists a book's custom narrator / character voice cast table.
  Future<void> updateBookCast(Book book, AudiobookCast cast) async {
    final updatedBook = book.copyWith(audiobookCast: cast);
    _activeBook = updatedBook;
    _activeCast = cast;
    await _library?.saveUpdatedBook(updatedBook);
    _reader?.syncOpenBook(updatedBook);

    // Remap active segments so switching character voices applies immediately.
    if (_segments.isNotEmpty) {
      await previewChapterScript(
        book: updatedBook,
        chapterIndex: _state.chapterIndex,
      );
    } else {
      _safeNotify();
    }
  }

  /// Explicit opt-in AI speaker attribution for dialogue spans in [chapterIndex].
  /// Sends ONLY quoted dialogue + 40-char preceding cue to save 90%+ tokens and
  /// NEVER modifies original book prose.
  Future<AudioActionResult> runAiSpeakerAttribution({
    required Book book,
    required int chapterIndex,
  }) async {
    if (_isBusyAttributing) {
      return const AudioActionResult(errorMessage: 'AI 正在識別章節角色，請稍候。');
    }
    final settingsCtrl = _settings;
    final ai = _ai;
    if (settingsCtrl == null || ai == null) {
      return const AudioActionResult(errorMessage: 'AI 服務尚未初始化。');
    }
    if (!settingsCtrl.settings.aiEnabled) {
      return const AudioActionResult(errorMessage: '請先在設定頁啟用 AI 模型整理功能。');
    }
    final apiKey = await settingsCtrl.readApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      return const AudioActionResult(errorMessage: '請先在設定頁填入遠端 AI API Key。');
    }

    final safeIdx = chapterIndex.clamp(0, book.chapters.length - 1);
    final chapter = book.chapters[safeIdx];
    final currentCast = _effectiveCastForBook(book);
    final baseScript = await _scriptAnalyzer.analyze(
      chapter: chapter,
      cast: currentCast,
    );

    final dialogueEntries = <({int index, String context, String dialogue})>[];
    for (var i = 0; i < baseScript.spans.length; i++) {
      final span = baseScript.spans[i];
      if (!span.isDialogue) continue;
      final ctxStart = (span.startCharOffset - 40).clamp(
        0,
        span.startCharOffset,
      );
      dialogueEntries.add((
        index: i,
        context: chapter.content.substring(ctxStart, span.startCharOffset),
        dialogue: span.extractText(chapter.content),
      ));
    }

    if (dialogueEntries.isEmpty) {
      return const AudioActionResult(ok: true, discoveredSpeakersCount: 0);
    }

    _isBusyAttributing = true;
    _safeNotify();
    try {
      final attributed = await ai.attributeDialogueSpeakers(
        baseUrl: settingsCtrl.settings.aiBaseUrl,
        apiKey: apiKey,
        model: settingsCtrl.settings.aiModel,
        consentedHost: settingsCtrl.settings.aiConsentedHost,
        bookTitle: book.title,
        items: dialogueEntries,
      );

      var nextCast = currentCast;
      final roleIdsBySpeaker = <String, String>{};
      final spanUpdates = <int, String>{};
      final emotionUpdates = <int, String>{};
      var discovered = 0;

      for (final item in attributed) {
        var roleId = roleIdsBySpeaker[item.speaker];
        if (roleId == null) {
          final existingMatch = nextCast.roles.where(
            (r) => r.name == item.speaker,
          );
          if (existingMatch.isNotEmpty) {
            roleId = existingMatch.first.id;
          } else {
            final gender = switch (item.gender) {
              'female' => VoiceGender.female,
              'male' => VoiceGender.male,
              _ => VoiceGender.neutral,
            };
            final preset = VoicePresetCatalog.pickPresetForCharacter(
              gender: gender,
              characterOrdinal: discovered,
            );
            roleId = 'char_${discovered + 1}_${item.speaker.hashCode.abs()}';
            nextCast = nextCast.upsertRole(
              preset.toVoiceRole(
                roleId: roleId,
                roleName: item.speaker,
                type: VoiceRoleType.character,
              ),
            );
            discovered++;
          }
          roleIdsBySpeaker[item.speaker] = roleId;
        }
        spanUpdates[item.index] = roleId;
        if (item.emotion != null && item.emotion!.isNotEmpty) {
          emotionUpdates[item.index] = item.emotion!;
        }
      }

      final newSpans = <DialogueSpan>[];
      for (var i = 0; i < baseScript.spans.length; i++) {
        final orig = baseScript.spans[i];
        final assigned = spanUpdates[i];
        final aiEmotion = emotionUpdates[i];
        if (assigned != null || aiEmotion != null) {
          newSpans.add(
            DialogueSpan(
              startCharOffset: orig.startCharOffset,
              endCharOffset: orig.endCharOffset,
              speakerRoleId: assigned ?? orig.speakerRoleId,
              isDialogue: orig.isDialogue || assigned != null,
              emotionTag: aiEmotion ?? orig.emotionTag,
            ),
          );
        } else {
          newSpans.add(orig);
        }
      }

      final nextScript = EmotionCueAnalyzer.annotateScript(
        chapter: chapter,
        script: ChapterAudioScript(
          chapterId: chapter.id,
          spans: newSpans,
          analyzedByAi: true,
          analyzedAt: DateTime.now().toUtc(),
        ),
      );
      _chapterScriptCache['${book.id}:${chapter.id}'] = nextScript;
      await _settings?.updateAudioSettings(
        narrationMode: AudioNarrationMode.multiRoleAi,
      );
      await updateBookCast(book, nextCast);
      _previewScript = nextScript;
      final engineType = resolveEffectiveEngine();
      final speechLanguage =
          _settings?.settings.audioSpeechLanguage ?? _state.speechLanguage;
      _segments = _buildPlannedSegments(
        chapter: chapter,
        script: nextScript,
        narrationMode: AudioNarrationMode.multiRoleAi,
        engineType: engineType,
        speechLanguage: speechLanguage,
        dramaMode: _isDramaMode,
      );
      _state = _state.copyWith(
        narrationMode: AudioNarrationMode.multiRoleAi,
        totalSegments: _segments.length,
      );
      _safeNotify();

      return AudioActionResult(
        ok: true,
        discoveredSpeakersCount: roleIdsBySpeaker.length,
      );
    } on AiConsentRequiredException catch (e) {
      return AudioActionResult(consentRequiredHost: e.targetHost);
    } catch (e) {
      return AudioActionResult(errorMessage: '$e');
    } finally {
      _isBusyAttributing = false;
      _safeNotify();
    }
  }

  Future<KokoroModelStatus> downloadKokoroModel() async {
    final manager = _kokoroManager;
    if (manager == null || _kokoroStatus.isBusy) {
      return _kokoroStatus;
    }
    final result = await manager.downloadAndInstall(
      onStatus: (status) {
        _kokoroStatus = status;
        _safeNotify();
      },
    );
    _kokoroStatus = result;
    if (result.isInstalled) {
      await _settings?.updateAudioSettings(
        ttsEngine: TtsEngineType.localKokoro,
      );
    }
    _safeNotify();
    return result;
  }

  void cancelKokoroDownload() {
    _kokoroManager?.cancelDownload();
  }

  Future<void> deleteKokoroModel() async {
    if (_kokoroEngine is SherpaKokoroTtsEngine) {
      await _kokoroEngine.dispose();
    }
    await _kokoroManager?.deleteModel();
    if (_settings?.settings.audioTtsEngine == TtsEngineType.localKokoro &&
        _settings?.settings.audioSpeechLanguage ==
            AudioSpeechLanguage.mandarin &&
        !_cantoneseStatus.isInstalled) {
      await _settings?.updateAudioSettings(ttsEngine: TtsEngineType.iosSystem);
    }
    await refreshSystemState();
  }

  Future<CantoneseModelStatus> downloadCantoneseModel() async {
    final manager = _cantoneseManager;
    if (manager == null || _cantoneseStatus.isBusy) {
      return _cantoneseStatus;
    }
    final result = await manager.downloadAndInstall(
      onStatus: (status) {
        _cantoneseStatus = status;
        _safeNotify();
      },
    );
    _cantoneseStatus = result;
    if (result.isInstalled) {
      await _settings?.updateAudioSettings(
        ttsEngine: TtsEngineType.localKokoro,
      );
    }
    _safeNotify();
    return result;
  }

  void cancelCantoneseDownload() {
    _cantoneseManager?.cancelDownload();
  }

  Future<void> deleteCantoneseModel() async {
    if (_kokoroEngine is SherpaKokoroTtsEngine) {
      await _kokoroEngine.dispose();
    }
    await _cantoneseManager?.deleteModel();
    if (_settings?.settings.audioTtsEngine == TtsEngineType.localKokoro &&
        _settings?.settings.audioSpeechLanguage ==
            AudioSpeechLanguage.cantonese &&
        !_kokoroStatus.isInstalled) {
      await _settings?.updateAudioSettings(ttsEngine: TtsEngineType.iosSystem);
    }
    await refreshSystemState();
  }

  Future<void> clearAudioCache() async {
    _memoryClipPaths.clear();
    await _cache?.clearAllCache();
    await refreshCacheSize();
  }

  Future<void> clearCacheForBook(String bookId) async {
    _memoryClipPaths.removeWhere((key, _) => key.startsWith('$bookId:'));
    await _cache?.clearBookAudioCache(bookId);
    await refreshCacheSize();
  }

  void clearPreviewForBook(String bookId) {
    if (_state.bookId == bookId) {
      if (_state.hasActiveSession) {
        unawaited(stop());
      }
      clearPreview();
      unawaited(clearCacheForBook(bookId));
    }
  }

  void clearPreview() {
    _cancelBufferingTimer();
    _queuedPlaybackId = null;
    _queuedSegmentIndex = null;
    _activeBook = null;
    _previewScript = null;
    _previewBookTitle = null;
    _previewChapterTitle = null;
    _previewChapterContent = null;
    _segments = const [];
    _state = AudioPlaybackState.idle;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _playGeneration++;
    _cancelBufferingTimer();
    _sleepCountdownTimer?.cancel();
    _sleepCountdownTimer = null;
    _eventSub?.cancel();
    _eventSub = null;
    _bridge.dispose();
    if (_kokoroEngine is SherpaKokoroTtsEngine) {
      unawaited(_kokoroEngine.dispose());
    }
    if (_cloudEngine is CloudOpenAiTtsEngine) {
      _cloudEngine.dispose();
    }
    _kokoroManager?.dispose();
    _cantoneseManager?.dispose();
    super.dispose();
  }
}

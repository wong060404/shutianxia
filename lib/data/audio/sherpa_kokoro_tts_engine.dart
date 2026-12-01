import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../../domain/models/audio_models.dart';
import '../../domain/services/audiobook_interfaces.dart';
import '../../domain/services/kokoro_mandarin_frontend.dart';
import '../../domain/services/tts_text_normalizer.dart';
import '../../domain/services/voice_preset_catalog.dart';
import 'bundled_g2pw_model_manager.dart';
import 'bundled_mandarin_model_manager.dart';
import 'cantonese_model_manager.dart';
import 'g2pw_onnx_disambiguator.dart';
import 'kokoro_model_manager.dart';

/// Offline neural [MultiRoleTtsEngine] running `sherpa_onnx` inside a dedicated
/// background [Isolate], supporting:
/// - App-bundled CC0 Mandarin Putonghua (`vits-piper-zh_CN-chaowen-medium-int8`)
/// - Optional multi-role Mandarin Kokoro (`kokoro-int8-multi-lang-v1_1`) with
///   context-aware Mandarin tone sandhi & bundled `g2pW` INT8 polyphone frontend
/// - Optional Cantonese VITS (`vits-cantonese-hf-xiaomaiiwn`)
///
/// Completely independent of iOS system language settings.
class SherpaKokoroTtsEngine implements MultiRoleTtsEngine {
  SherpaKokoroTtsEngine({
    required this._modelManager,
    this._bundledMandarinManager,
    BundledG2pWModelManager? g2pwModelManager,
    CantoneseModelManager? cantoneseModelManager,
  }) : _g2pwManager = g2pwModelManager,
       _cantoneseManager = cantoneseModelManager;

  @override
  String get engineId {
    if (_speechLanguage == AudioSpeechLanguage.cantonese) {
      return 'local_cantonese_vits_v1';
    }
    return _preferKokoroForMandarin
        ? 'local_kokoro_v1_3'
        : 'bundled_mandarin_chaowen_v1';
  }

  final KokoroModelManager _modelManager;
  final BundledMandarinModelManager? _bundledMandarinManager;
  final BundledG2pWModelManager? _g2pwManager;
  final CantoneseModelManager? _cantoneseManager;

  AudioSpeechLanguage _speechLanguage = AudioSpeechLanguage.mandarin;
  bool _preferKokoroForMandarin = true;
  Isolate? _workerIsolate;
  SendPort? _workerSendPort;
  ReceivePort? _exitPort;
  String? _loadedModelKey;
  bool _loadedIsMultiSpeaker = false;
  Future<void>? _startingFuture;

  void configureLanguage(
    AudioSpeechLanguage language, {
    bool preferKokoroForMandarin = true,
  }) {
    _speechLanguage = language;
    _preferKokoroForMandarin = preferKokoroForMandarin;
  }

  /// Whether the currently configured neural model provides multiple distinct
  /// speaker IDs (Kokoro v1.1) vs a single speaker (Chaowen / Cantonese VITS).
  bool get isCurrentModelMultiSpeaker =>
      _speechLanguage == AudioSpeechLanguage.mandarin &&
      _preferKokoroForMandarin;

  Future<({SendPort port, bool isMultiSpeaker})> _ensureWorker(
    AudioSpeechLanguage language,
  ) async {
    late final _WorkerInitPayload payload;
    late final String desiredKey;
    late final bool isMultiSpeaker;

    if (language == AudioSpeechLanguage.cantonese) {
      final cantoneseManager = _cantoneseManager;
      if (cantoneseManager == null) {
        throw StateError('離線廣東話 AI 語音引擎尚未配置。');
      }
      final status = await cantoneseManager.checkStatus();
      if (!status.isInstalled || status.paths == null) {
        throw StateError('請先於設定中下載離線廣東話 AI 語音包後再切換此引擎。');
      }
      final paths = status.paths!;
      desiredKey = 'cantonese:${paths.rootDir}';
      isMultiSpeaker = false;
      payload = _WorkerInitPayload.cantonese(paths);
    } else {
      final kokoroStatus = _preferKokoroForMandarin
          ? await _modelManager.checkStatus()
          : const KokoroModelStatus();
      if (kokoroStatus.isInstalled && kokoroStatus.paths != null) {
        final paths = kokoroStatus.paths!;
        final g2pwPaths = await _g2pwManager?.ensureMaterialized();
        desiredKey =
            'mandarin_kokoro:${paths.rootDir}:${g2pwPaths?.rootDir ?? 'rules'}';
        isMultiSpeaker = true;
        payload = _WorkerInitPayload.kokoro(paths, g2pwPaths: g2pwPaths);
      } else {
        final bundled = await _bundledMandarinManager?.ensureMaterialized();
        if (bundled == null) {
          throw StateError('請先於設定中下載離線普通話 AI 語音包（Kokoro）後再切換此引擎。');
        }
        desiredKey = 'mandarin_bundled:${bundled.rootDir}';
        isMultiSpeaker = false;
        payload = _WorkerInitPayload.bundledMandarin(bundled);
      }
    }

    if (_workerSendPort != null && _loadedModelKey == desiredKey) {
      return (port: _workerSendPort!, isMultiSpeaker: _loadedIsMultiSpeaker);
    }

    if (_startingFuture != null) {
      await _startingFuture;
      if (_workerSendPort != null && _loadedModelKey == desiredKey) {
        return (port: _workerSendPort!, isMultiSpeaker: _loadedIsMultiSpeaker);
      }
    }

    await dispose();

    final completer = Completer<void>();
    _startingFuture = completer.future;
    try {
      final readyPort = ReceivePort();
      _exitPort = ReceivePort();
      _exitPort!.listen((_) {
        _workerSendPort = null;
        _loadedModelKey = null;
        _loadedIsMultiSpeaker = false;
      });
      _workerIsolate = await Isolate.spawn<_KokoroWorkerInit>(
        _kokoroWorkerEntry,
        _KokoroWorkerInit(replyPort: readyPort.sendPort, payload: payload),
        onExit: _exitPort!.sendPort,
      );
      final first = await readyPort.first;
      readyPort.close();
      if (first is SendPort) {
        _workerSendPort = first;
        _loadedModelKey = desiredKey;
        _loadedIsMultiSpeaker = isMultiSpeaker;
        completer.complete();
        return (port: first, isMultiSpeaker: isMultiSpeaker);
      }
      throw StateError('離線 AI 語音引擎初始化失敗：$first');
    } finally {
      if (!completer.isCompleted) {
        completer.complete();
      }
      _startingFuture = null;
    }
  }

  @override
  Future<SynthesizedAudioChunk> synthesize({
    required String text,
    required VoiceRole role,
    String? emotionTag,
    double playbackRate = 1.0,
    ProsodyProfile? prosody,
  }) async {
    final language = _speechLanguage;
    final normalizedText = TtsTextNormalizer.normalizeForNeuralTts(
      text,
      language: language,
    );
    if (normalizedText.isEmpty) {
      throw const FormatException('空白語音段落');
    }

    final preset = VoicePresetCatalog.resolveForRole(role);
    final worker = await _ensureWorker(language);
    final responsePort = ReceivePort();
    // When a ProsodyProfile is supplied by AudioPlayerController, playback-side
    // AVAudioUnitTimePitch applies role/emotion speed & gain so toggling drama
    // mode reuses cached WAVs without double-scaling speed.
    final synthSpeed = prosody != null
        ? playbackRate.clamp(0.5, 2.0)
        : (playbackRate * role.speed).clamp(0.5, 2.0);
    final silenceScale = (prosody?.silenceScale ?? 0.15).clamp(0.08, 0.5);
    worker.port.send(
      _KokoroSynthRequest(
        replyPort: responsePort.sendPort,
        text: normalizedText,
        sid: worker.isMultiSpeaker ? preset.kokoroSpeakerId : 0,
        speed: synthSpeed,
        silenceScale: silenceScale,
      ),
    );

    final result = await responsePort.first;
    responsePort.close();
    if (result is _KokoroSynthSuccess) {
      return SynthesizedAudioChunk(
        bytes: result.wavBytes,
        mimeType: 'audio/wav',
        durationMs: result.durationMs,
      );
    }
    throw StateError('離線語音合成失敗：$result');
  }

  Future<void> dispose() async {
    final port = _workerSendPort;
    _workerSendPort = null;
    _loadedModelKey = null;
    if (port != null) {
      try {
        port.send(null);
      } catch (_) {}
    }
    _exitPort?.close();
    _exitPort = null;
    _workerIsolate?.kill(priority: Isolate.immediate);
    _workerIsolate = null;
  }

  /// Post-processes raw neural TTS float32 PCM samples for silky, studio-grade
  /// audiobook playback free of INT8 vocoder hiss ("沙沙聲"):
  /// 1. Sanitizes non-finite values, removes DC offset, and applies an 80 Hz
  ///    high-pass filter to clear sub-bass rumble.
  /// 2. Applies a smooth broadcast vocal EQ (gentle +1.5 dB warmth at 260 Hz
  ///    and -5.0 dB high-shelf de-hiss at 5.5 kHz) to tame INT8 quantization
  ///    grain while keeping Mandarin consonants crisp.
  /// 3. Applies a smooth downward expander (soft noise gate below -36 dBFS,
  ///    8 ms attack / 55 ms release) so inter-word pauses are dead quiet.
  /// 4. Trims excessive leading/trailing silence down to natural breath margins
  ///    (15 ms lead / 55 ms trail) and normalizes active-speech RMS conservatively
  ///    to `-18 dBFS` (max +5.3 dB boost) with a soft-knee limiter at `0.94` and
  ///    raised-cosine anti-click micro-fades (5 ms in / 8 ms out).
  static Float32List postProcessSpeechPcm({
    required Float32List samples,
    required int sampleRate,
    double gainDb = 0.0,
  }) {
    final n = samples.length;
    if (n == 0) {
      return Float32List(0);
    }
    final safeRate = sampleRate > 0 ? sampleRate : 24000;

    // 1. Sanitize non-finite values, remove DC offset, and apply 80 Hz HPF.
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final s = samples[i];
      if (s.isFinite) {
        sum += s;
      }
    }
    final dcOffset = sum / n;
    final clean = Float32List(n);
    final hpAlpha = 1.0 / (1.0 + (2.0 * math.pi * 80.0 / safeRate));
    var hpPrevIn = 0.0;
    var hpPrevOut = 0.0;
    for (var i = 0; i < n; i++) {
      final s = samples[i];
      final centered = s.isFinite ? (s - dcOffset) : 0.0;
      final hpOut = hpAlpha * (hpPrevOut + centered - hpPrevIn);
      hpPrevIn = centered;
      hpPrevOut = hpOut;
      clean[i] = hpOut;
    }

    // 2. Studio vocal EQ:
    //    (a) High-shelf -5.0 dB @ 5.5 kHz removes INT8 vocoder sandy hiss.
    //    (b) Peaking +1.5 dB @ 260 Hz adds close-mic condenser warmth.
    if (safeRate >= 16000) {
      _applyBiquadInPlace(
        clean,
        _BiquadCoeffs.highShelf(
          sampleRate: safeRate,
          freqHz: 5500.0,
          gainDb: -5.0,
          slope: 0.75,
        ),
      );
      _applyBiquadInPlace(
        clean,
        _BiquadCoeffs.peakingEq(
          sampleRate: safeRate,
          freqHz: 260.0,
          gainDb: 1.5,
          q: 0.9,
        ),
      );
    }

    // 3. Smart leading/trailing silence trim (-42 dBFS threshold = 0.008).
    const silenceThreshold = 0.008;
    var firstActive = 0;
    while (firstActive < n && clean[firstActive].abs() < silenceThreshold) {
      firstActive++;
    }
    if (firstActive >= n) {
      final fallbackLen = math.min(n, (safeRate * 0.060).round());
      return Float32List(fallbackLen);
    }
    var lastActive = n - 1;
    while (lastActive > firstActive &&
        clean[lastActive].abs() < silenceThreshold) {
      lastActive--;
    }

    final leadPad = (safeRate * 0.015).round();
    final trailPad = (safeRate * 0.055).round();
    final sliceStart = (firstActive - leadPad).clamp(0, n - 1);
    final sliceEnd = (lastActive + trailPad + 1).clamp(sliceStart + 1, n);
    final outLen = sliceEnd - sliceStart;

    // 4. Measure active speech RMS (ignoring intra-sentence silence) -> -18 dBFS.
    var sumSqActive = 0.0;
    var activeCount = 0;
    for (var i = firstActive; i <= lastActive; i++) {
      final v = clean[i];
      if (v.abs() >= 0.012) {
        sumSqActive += v * v;
        activeCount++;
      }
    }
    const targetRms = 0.1259; // -18.0 dBFS (prevents lifting INT8 noise floor)
    final double baseGain;
    if (activeCount > 0) {
      final activeRms = math.sqrt(sumSqActive / activeCount);
      baseGain = activeRms > 0.005
          ? (targetRms / activeRms).clamp(0.65, 1.85)
          : 1.0;
    } else {
      baseGain = 1.0;
    }
    final dbLinear = gainDb == 0.0
        ? 1.0
        : math.pow(10.0, gainDb.clamp(-6.0, 3.0) / 20.0).toDouble();
    final gain = baseGain * dbLinear;

    // 5. Smooth downward expander (attenuates quiet INT8 static below -36 dBFS),
    //    soft-knee peak limiter (knee 0.84, ceiling 0.94), and micro-fades.
    final out = Float32List(outLen);
    final fadeInLen = math.min((safeRate * 0.005).round(), outLen ~/ 4);
    final fadeOutLen = math.min((safeRate * 0.008).round(), outLen ~/ 4);
    const knee = 0.84;
    const headroom = 0.10; // ceiling = knee + headroom = 0.94
    const gateThreshold = 0.016; // -36 dBFS
    const gateFloor = 0.16; // -16 dB attenuation in quiet gaps
    final envAttack = math.exp(-1.0 / (safeRate * 0.008));
    final envRelease = math.exp(-1.0 / (safeRate * 0.055));
    var env = 0.0;

    for (var i = 0; i < outLen; i++) {
      final rawSample = clean[sliceStart + i];
      final absRaw = rawSample.abs();
      env = absRaw > env
          ? envAttack * env + (1.0 - envAttack) * absRaw
          : envRelease * env + (1.0 - envRelease) * absRaw;
      final double gateGain;
      if (env >= gateThreshold) {
        gateGain = 1.0;
      } else {
        final ratio = (env / gateThreshold).clamp(0.0, 1.0);
        gateGain = gateFloor + (1.0 - gateFloor) * ratio * ratio;
      }

      var v = rawSample * gain * gateGain;
      final absV = v.abs();
      if (absV > knee) {
        final excess = absV - knee;
        final limited = knee + headroom * (excess / (excess + headroom));
        v = v < 0 ? -limited : limited;
      }
      if (fadeInLen > 0 && i < fadeInLen) {
        final w = 0.5 * (1.0 - math.cos(math.pi * i / fadeInLen));
        v *= w;
      }
      final fromEnd = outLen - 1 - i;
      if (fadeOutLen > 0 && fromEnd < fadeOutLen) {
        final w = 0.5 * (1.0 - math.cos(math.pi * fromEnd / fadeOutLen));
        v *= w;
      }
      out[i] = v.clamp(-1.0, 1.0);
    }
    return out;
  }

  static void _applyBiquadInPlace(Float32List samples, _BiquadCoeffs c) {
    var x1 = 0.0;
    var x2 = 0.0;
    var y1 = 0.0;
    var y2 = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final x0 = samples[i];
      final y0 = c.b0 * x0 + c.b1 * x1 + c.b2 * x2 - c.a1 * y1 - c.a2 * y2;
      x2 = x1;
      x1 = x0;
      y2 = y1;
      y1 = y0;
      samples[i] = y0;
    }
  }

  /// Encodes mono float32 PCM samples (`[-1.0, 1.0]`) into a standard 16-bit
  /// RIFF WAV file, applying [postProcessSpeechPcm] by default so every neural
  /// clip has clean loudness, tight natural cadence, and zero boundary clicks.
  static Uint8List encodePcmToWav({
    required Float32List samples,
    required int sampleRate,
    bool postProcess = true,
    double gainDb = 0.0,
  }) {
    final safeRate = sampleRate > 0 ? sampleRate : 24000;
    final processed = postProcess
        ? postProcessSpeechPcm(
            samples: samples,
            sampleRate: safeRate,
            gainDb: gainDb,
          )
        : samples;
    final numSamples = processed.length;
    final dataByteLength = numSamples * 2;
    final totalSize = 44 + dataByteLength;
    final bytes = Uint8List(totalSize);
    final header = ByteData.sublistView(bytes);

    // "RIFF" header
    bytes.setRange(0, 4, const [0x52, 0x49, 0x46, 0x46]);
    header.setUint32(4, 36 + dataByteLength, Endian.little);
    // "WAVEfmt "
    bytes.setRange(8, 16, const [
      0x57,
      0x41,
      0x56,
      0x45,
      0x66,
      0x6D,
      0x74,
      0x20,
    ]);
    header.setUint32(16, 16, Endian.little); // PCM chunk size
    header.setUint16(20, 1, Endian.little); // PCM format
    header.setUint16(22, 1, Endian.little); // Mono
    header.setUint32(24, safeRate, Endian.little);
    header.setUint32(28, safeRate * 2, Endian.little); // Byte rate
    header.setUint16(32, 2, Endian.little); // Block align
    header.setUint16(34, 16, Endian.little); // Bits per sample
    // "data" chunk
    bytes.setRange(36, 40, const [0x64, 0x61, 0x74, 0x61]);
    header.setUint32(40, dataByteLength, Endian.little);

    var writeOffset = 44;
    for (var i = 0; i < numSamples; i++) {
      final s = processed[i];
      final clean = s.isFinite ? s.clamp(-1.0, 1.0) : 0.0;
      final pcm = (clean * 32767.0).round().clamp(-32768, 32767);
      header.setInt16(writeOffset, pcm, Endian.little);
      writeOffset += 2;
    }
    return bytes;
  }
}

class _WorkerInitPayload {
  const _WorkerInitPayload.kokoro(this.kokoroPaths, {this.g2pwPaths})
    : bundledMandarinPaths = null,
      cantonesePaths = null;

  const _WorkerInitPayload.bundledMandarin(this.bundledMandarinPaths)
    : kokoroPaths = null,
      g2pwPaths = null,
      cantonesePaths = null;

  const _WorkerInitPayload.cantonese(this.cantonesePaths)
    : kokoroPaths = null,
      g2pwPaths = null,
      bundledMandarinPaths = null;

  final KokoroModelPaths? kokoroPaths;
  final BundledG2pWModelPaths? g2pwPaths;
  final BundledMandarinModelPaths? bundledMandarinPaths;
  final CantoneseModelPaths? cantonesePaths;
}

class _KokoroWorkerInit {
  const _KokoroWorkerInit({required this.replyPort, required this.payload});

  final SendPort replyPort;
  final _WorkerInitPayload payload;
}

class _KokoroSynthRequest {
  const _KokoroSynthRequest({
    required this.replyPort,
    required this.text,
    required this.sid,
    required this.speed,
    this.silenceScale = 0.15,
  });

  final SendPort replyPort;
  final String text;
  final int sid;
  final double speed;
  final double silenceScale;
}

class _KokoroSynthSuccess {
  const _KokoroSynthSuccess({required this.wavBytes, required this.durationMs});

  final Uint8List wavBytes;
  final int durationMs;
}

void _kokoroWorkerEntry(_KokoroWorkerInit init) {
  sherpa.OfflineTts? tts;
  KokoroMandarinFrontend? kokoroFrontend;
  try {
    sherpa.initBindings();
    final cantonese = init.payload.cantonesePaths;
    final bundledMandarin = init.payload.bundledMandarinPaths;
    final kokoro = init.payload.kokoroPaths;
    final sherpa.OfflineTtsConfig config;
    if (cantonese != null) {
      config = sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
          vits: sherpa.OfflineTtsVitsModelConfig(
            model: cantonese.modelPath,
            lexicon: cantonese.lexiconPath,
            tokens: cantonese.tokensPath,
            lengthScale: 1.0,
          ),
          numThreads: 2,
          debug: false,
          provider: 'cpu',
        ),
        ruleFsts: cantonese.ruleFstsPath,
        maxNumSentences: 4,
        silenceScale: 0.15,
      );
    } else if (bundledMandarin != null) {
      config = sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
          vits: sherpa.OfflineTtsVitsModelConfig(
            model: bundledMandarin.modelPath,
            lexicon: bundledMandarin.lexiconPath,
            tokens: bundledMandarin.tokensPath,
            lengthScale: 1.0,
          ),
          numThreads: 2,
          debug: false,
          provider: 'cpu',
        ),
        ruleFsts: bundledMandarin.ruleFstsPath,
        maxNumSentences: 4,
        silenceScale: 0.15,
      );
    } else if (kokoro != null) {
      config = sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
          kokoro: sherpa.OfflineTtsKokoroModelConfig(
            model: kokoro.modelPath,
            voices: kokoro.voicesPath,
            tokens: kokoro.tokensPath,
            lexicon: kokoro.lexiconPaths,
            lengthScale: 1.0,
          ),
          numThreads: 2,
          debug: false,
          provider: 'cpu',
        ),
        maxNumSentences: 4,
        silenceScale: 0.15,
      );
      // Build context-aware Mandarin tone sandhi + bundled g2pW polyphone
      // frontend for Kokoro v1.1. Gracefully falls back to rule-only frontend
      // if g2pW assets or ONNX Runtime FFI are unavailable.
      try {
        final g2pwPaths = init.payload.g2pwPaths;
        final disambiguator = g2pwPaths != null
            ? G2pWOnnxDisambiguator.tryOpen(g2pwPaths, numThreads: 2)
            : null;
        kokoroFrontend = KokoroMandarinFrontend.fromFiles(
          lexiconPaths: kokoro.lexiconPaths,
          tokensPath: kokoro.tokensPath,
          disambiguator: disambiguator,
        );
      } catch (_) {
        kokoroFrontend = null;
      }
    } else {
      throw StateError('Missing offline neural TTS model paths.');
    }
    tts = sherpa.OfflineTts(config);
  } catch (e) {
    kokoroFrontend?.dispose();
    init.replyPort.send(e.toString());
    return;
  }

  final inbox = ReceivePort();
  init.replyPort.send(inbox.sendPort);

  inbox.listen((message) {
    if (message == null) {
      kokoroFrontend?.dispose();
      kokoroFrontend = null;
      tts?.free();
      tts = null;
      inbox.close();
      return;
    }
    if (message is! _KokoroSynthRequest || tts == null) {
      return;
    }
    try {
      List<List<String>>? preTokenized;
      if (kokoroFrontend != null) {
        try {
          final tokens = kokoroFrontend!.textToTokens(message.text);
          if (tokens.isNotEmpty) {
            preTokenized = tokens;
          }
        } catch (_) {
          preTokenized = null;
        }
      }

      var audio = tts!.generateWithConfig(
        text: preTokenized != null ? '' : message.text,
        config: sherpa.OfflineTtsGenerationConfig(
          sid: message.sid,
          speed: message.speed,
          silenceScale: message.silenceScale,
          tokens: preTokenized,
        ),
      );
      if ((audio.samples.isEmpty || audio.sampleRate <= 0) &&
          preTokenized != null) {
        // Fallback to Kokoro's built-in text lexicon path if pre-tokenized
        // synthesis returns empty audio.
        audio = tts!.generateWithConfig(
          text: message.text,
          config: sherpa.OfflineTtsGenerationConfig(
            sid: message.sid,
            speed: message.speed,
            silenceScale: message.silenceScale,
          ),
        );
      }
      if (audio.samples.isEmpty || audio.sampleRate <= 0) {
        message.replyPort.send('空音訊輸出');
        return;
      }
      final wavBytes = SherpaKokoroTtsEngine.encodePcmToWav(
        samples: audio.samples,
        sampleRate: audio.sampleRate,
      );
      final processedSampleCount = (wavBytes.length - 44) ~/ 2;
      final durationMs = ((processedSampleCount / audio.sampleRate) * 1000)
          .round();
      message.replyPort.send(
        _KokoroSynthSuccess(wavBytes: wavBytes, durationMs: durationMs),
      );
    } catch (e) {
      message.replyPort.send(e.toString());
    }
  });
}

class _BiquadCoeffs {
  const _BiquadCoeffs({
    required this.b0,
    required this.b1,
    required this.b2,
    required this.a1,
    required this.a2,
  });

  final double b0;
  final double b1;
  final double b2;
  final double a1;
  final double a2;

  /// Audio EQ Cookbook high-shelf filter for smooth high-frequency de-hissing.
  factory _BiquadCoeffs.highShelf({
    required int sampleRate,
    required double freqHz,
    required double gainDb,
    double slope = 0.75,
  }) {
    final a = math.pow(10.0, gainDb / 40.0).toDouble();
    final w0 = 2.0 * math.pi * freqHz / sampleRate;
    final cosW0 = math.cos(w0);
    final sinW0 = math.sin(w0);
    final alpha =
        sinW0 / 2.0 * math.sqrt((a + 1.0 / a) * (1.0 / slope - 1.0) + 2.0);
    final twoSqrtAAlpha = 2.0 * math.sqrt(a) * alpha;

    final b0 = a * ((a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha);
    final b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cosW0);
    final b2 = a * ((a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha);
    final a0 = (a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha;
    final a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cosW0);
    final a2 = (a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha;

    return _BiquadCoeffs(
      b0: b0 / a0,
      b1: b1 / a0,
      b2: b2 / a0,
      a1: a1 / a0,
      a2: a2 / a0,
    );
  }

  /// Audio EQ Cookbook peaking bell filter for subtle vocal chest warmth.
  factory _BiquadCoeffs.peakingEq({
    required int sampleRate,
    required double freqHz,
    required double gainDb,
    required double q,
  }) {
    final a = math.pow(10.0, gainDb / 40.0).toDouble();
    final w0 = 2.0 * math.pi * freqHz / sampleRate;
    final cosW0 = math.cos(w0);
    final sinW0 = math.sin(w0);
    final alpha = sinW0 / (2.0 * q);

    final b0 = 1.0 + alpha * a;
    final b1 = -2.0 * cosW0;
    final b2 = 1.0 - alpha * a;
    final a0 = 1.0 + alpha / a;
    final a1 = -2.0 * cosW0;
    final a2 = 1.0 - alpha / a;

    return _BiquadCoeffs(
      b0: b0 / a0,
      b1: b1 / a0,
      b2: b2 / a0,
      a1: a1 / a0,
      a2: a2 / a0,
    );
  }
}

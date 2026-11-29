import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:meta/meta.dart';

import '../../domain/models/audio_models.dart';

/// Metadata for a system-installed iOS Chinese voice returned by
/// `AVSpeechSynthesisVoice.speechVoices()`.
@immutable
class SystemVoiceInfo {
  const SystemVoiceInfo({
    required this.identifier,
    required this.name,
    required this.language,
    required this.quality,
    required this.gender,
  });

  final String identifier;
  final String name;
  final String language;

  /// `'default'`, `'enhanced'`, or `'premium'`.
  final String quality;

  /// `'female'`, `'male'`, or `'unspecified'`.
  final String gender;

  bool get isEnhancedOrBetter => quality == 'enhanced' || quality == 'premium';

  bool get isCantonese {
    final lower = language.toLowerCase();
    return lower.contains('hk') || lower.startsWith('yue');
  }

  bool matchesDialect(AudioSpeechLanguage dialect) => switch (dialect) {
    AudioSpeechLanguage.cantonese => isCantonese,
    AudioSpeechLanguage.mandarin => !isCantonese,
  };

  factory SystemVoiceInfo.fromMap(Map<Object?, Object?> map) {
    return SystemVoiceInfo(
      identifier: (map['identifier'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      language: (map['language'] as String?) ?? 'zh-TW',
      quality: (map['quality'] as String?) ?? 'default',
      gender: (map['gender'] as String?) ?? 'unspecified',
    );
  }
}

sealed class AudiobookBridgeEvent {
  const AudiobookBridgeEvent();
}

final class BridgeWordRangeEvent extends AudiobookBridgeEvent {
  const BridgeWordRangeEvent({
    required this.playbackId,
    required this.location,
    required this.length,
  });

  final String playbackId;
  final int location;
  final int length;
}

final class BridgeCompletedEvent extends AudiobookBridgeEvent {
  const BridgeCompletedEvent({required this.playbackId, this.success = true});

  final String playbackId;
  final bool success;
}

final class BridgeQueuedStartedEvent extends AudiobookBridgeEvent {
  const BridgeQueuedStartedEvent({
    required this.playbackId,
    required this.previousPlaybackId,
  });

  final String playbackId;
  final String previousPlaybackId;
}

final class BridgeRemoteCommandEvent extends AudiobookBridgeEvent {
  const BridgeRemoteCommandEvent(this.command);

  /// One of `'play'`, `'pause'`, `'toggle'`, `'next'`, `'previous'`.
  final String command;
}

final class BridgeErrorEvent extends AudiobookBridgeEvent {
  const BridgeErrorEvent(this.message);

  final String message;
}

/// Platform interface decoupling [AudioPlayerController] from native iOS
/// `AVFoundation` / `MediaPlayer` channels so playback is 100% unit-testable.
abstract interface class AudiobookBridgeClient {
  Stream<AudiobookBridgeEvent> get events;

  Future<List<SystemVoiceInfo>> listSystemVoices();

  Future<void> configureSession();

  Future<void> updateNowPlaying({
    required String bookTitle,
    required String chapterTitle,
    required String speakerName,
    required bool isPlaying,
    required double rate,
    double? durationSeconds,
    double? elapsedSeconds,
  });

  Future<void> speakSystemText({
    required String playbackId,
    required String text,
    String? voiceId,
    String gender = 'unspecified',
    String speechLanguage = 'mandarin',
    double rate = 1.0,
    double pitch = 1.0,
    double gainDb = 0.0,
    int leadPauseMs = 0,
    int trailPauseMs = 0,
  });

  Future<void> playAudioFile({
    required String playbackId,
    required String path,
    double rate = 1.0,
    double userRate = 1.0,
    double pitchCents = 0.0,
    double gainDb = 0.0,
    int leadPauseMs = 0,
    int trailPauseMs = 0,
  });

  /// Pre-loads the next cached audio file on the native player so sentence
  /// handoff happens gaplessly in <1 ms without Dart round-trip latency.
  Future<void> queueNextAudioFile({
    required String playbackId,
    required String path,
    double rate = 1.0,
    double userRate = 1.0,
    double pitchCents = 0.0,
    double gainDb = 0.0,
    int leadPauseMs = 0,
    int trailPauseMs = 0,
  });

  Future<void> pause();

  Future<bool> resume({double? rate});

  Future<void> setRate(double rate);

  Future<void> stop();

  void dispose();
}

/// Production [AudiobookBridgeClient] backed by `AudiobookBridge.swift`.
class MethodChannelAudiobookBridge implements AudiobookBridgeClient {
  MethodChannelAudiobookBridge({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _method = methodChannel ?? const MethodChannel(_methodName),
       _eventsChannel = eventChannel ?? const EventChannel(_eventsName);

  static const String _methodName = 'app.shutianxia/audiobook';
  static const String _eventsName = 'app.shutianxia/audiobook_events';

  final MethodChannel _method;
  final EventChannel _eventsChannel;
  Stream<AudiobookBridgeEvent>? _parsedEvents;

  @override
  Stream<AudiobookBridgeEvent> get events {
    if (!Platform.isIOS) {
      return const Stream<AudiobookBridgeEvent>.empty();
    }
    return _parsedEvents ??= _eventsChannel
        .receiveBroadcastStream()
        .map<AudiobookBridgeEvent?>((raw) {
          if (raw is! Map) {
            return null;
          }
          final type = raw['type'] as String?;
          return switch (type) {
            'wordRange' => BridgeWordRangeEvent(
              playbackId: (raw['playbackId'] as String?) ?? '',
              location: (raw['location'] as num?)?.toInt() ?? 0,
              length: (raw['length'] as num?)?.toInt() ?? 0,
            ),
            'completed' => BridgeCompletedEvent(
              playbackId: (raw['playbackId'] as String?) ?? '',
              success: (raw['success'] as bool?) ?? true,
            ),
            'queuedStarted' => BridgeQueuedStartedEvent(
              playbackId: (raw['playbackId'] as String?) ?? '',
              previousPlaybackId: (raw['previousPlaybackId'] as String?) ?? '',
            ),
            'remote' => BridgeRemoteCommandEvent(
              (raw['command'] as String?) ?? '',
            ),
            'error' => BridgeErrorEvent((raw['message'] as String?) ?? '音訊錯誤'),
            _ => null,
          };
        })
        .where((e) => e != null)
        .cast<AudiobookBridgeEvent>()
        .asBroadcastStream();
  }

  @override
  Future<List<SystemVoiceInfo>> listSystemVoices() async {
    if (!Platform.isIOS) {
      return const [];
    }
    try {
      final raw = await _method.invokeMethod<List<Object?>>('listSystemVoices');
      if (raw == null) {
        return const [];
      }
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(SystemVoiceInfo.fromMap)
          .where((v) => v.identifier.isNotEmpty)
          .toList(growable: false);
    } on MissingPluginException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> configureSession() async {
    if (!Platform.isIOS) {
      return;
    }
    try {
      await _method.invokeMethod<void>('configureSession');
    } on MissingPluginException {
      // Non-iOS environments / tests safely ignore native session setup.
    }
  }

  @override
  Future<void> updateNowPlaying({
    required String bookTitle,
    required String chapterTitle,
    required String speakerName,
    required bool isPlaying,
    required double rate,
    double? durationSeconds,
    double? elapsedSeconds,
  }) async {
    try {
      await _method.invokeMethod<void>('updateNowPlaying', {
        'bookTitle': bookTitle,
        'chapterTitle': chapterTitle,
        'speakerName': speakerName,
        'isPlaying': isPlaying,
        'rate': rate,
        'duration': ?durationSeconds,
        'elapsed': ?elapsedSeconds,
      });
    } on MissingPluginException {
      // Safe no-op in tests / non-iOS hosts.
    }
  }

  @override
  Future<void> speakSystemText({
    required String playbackId,
    required String text,
    String? voiceId,
    String gender = 'unspecified',
    String speechLanguage = 'mandarin',
    double rate = 1.0,
    double pitch = 1.0,
    double gainDb = 0.0,
    int leadPauseMs = 0,
    int trailPauseMs = 0,
  }) async {
    await _method.invokeMethod<void>('speakSystemText', {
      'playbackId': playbackId,
      'text': text,
      'voiceId': voiceId,
      'gender': gender,
      'speechLanguage': speechLanguage,
      'rate': rate,
      'pitch': pitch,
      'gainDb': gainDb,
      'leadPauseMs': leadPauseMs,
      'trailPauseMs': trailPauseMs,
    });
  }

  @override
  Future<void> playAudioFile({
    required String playbackId,
    required String path,
    double rate = 1.0,
    double userRate = 1.0,
    double pitchCents = 0.0,
    double gainDb = 0.0,
    int leadPauseMs = 0,
    int trailPauseMs = 0,
  }) async {
    await _method.invokeMethod<void>('playAudioFile', {
      'playbackId': playbackId,
      'path': path,
      'rate': rate,
      'userRate': userRate,
      'pitchCents': pitchCents,
      'gainDb': gainDb,
      'leadPauseMs': leadPauseMs,
      'trailPauseMs': trailPauseMs,
    });
  }

  @override
  Future<void> queueNextAudioFile({
    required String playbackId,
    required String path,
    double rate = 1.0,
    double userRate = 1.0,
    double pitchCents = 0.0,
    double gainDb = 0.0,
    int leadPauseMs = 0,
    int trailPauseMs = 0,
  }) async {
    if (!Platform.isIOS) {
      return;
    }
    try {
      await _method.invokeMethod<void>('queueNextAudioFile', {
        'playbackId': playbackId,
        'path': path,
        'rate': rate,
        'userRate': userRate,
        'pitchCents': pitchCents,
        'gainDb': gainDb,
        'leadPauseMs': leadPauseMs,
        'trailPauseMs': trailPauseMs,
      });
    } on MissingPluginException {
      // Safe no-op on non-iOS hosts.
    }
  }

  @override
  Future<void> pause() async {
    try {
      await _method.invokeMethod<void>('pause');
    } on MissingPluginException {
      // Safe no-op on non-iOS or headless test hosts.
    }
  }

  @override
  Future<bool> resume({double? rate}) async {
    try {
      final res = await _method.invokeMethod<bool>('resume', {'rate': ?rate});
      return res ?? false;
    } on MissingPluginException {
      // Safe no-op on non-iOS or headless test hosts.
      return false;
    }
  }

  @override
  Future<void> setRate(double rate) async {
    try {
      await _method.invokeMethod<void>('setRate', {'rate': rate});
    } on MissingPluginException {
      // Safe no-op on non-iOS or headless test hosts.
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _method.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Safe no-op on non-iOS or headless test hosts.
    }
  }

  @override
  void dispose() {}
}

/// Deterministic in-memory test double for [AudiobookBridgeClient].
class FakeAudiobookBridge implements AudiobookBridgeClient {
  FakeAudiobookBridge({
    List<SystemVoiceInfo>? systemVoices,
    this.autoComplete = false,
  }) : _voices = systemVoices ?? _defaultVoices;

  static const List<SystemVoiceInfo> _defaultVoices = [
    SystemVoiceInfo(
      identifier: 'com.apple.voice.enhanced.zh-TW.Meijia',
      name: '美佳（增強）',
      language: 'zh-TW',
      quality: 'enhanced',
      gender: 'female',
    ),
    SystemVoiceInfo(
      identifier: 'com.apple.voice.enhanced.zh-HK.Sinji',
      name: '善怡（粵語增強）',
      language: 'zh-HK',
      quality: 'enhanced',
      gender: 'female',
    ),
    SystemVoiceInfo(
      identifier: 'com.apple.ttsbundle.siri_Han_zh-CN_compact',
      name: '翰（男聲）',
      language: 'zh-CN',
      quality: 'default',
      gender: 'male',
    ),
  ];

  final List<SystemVoiceInfo> _voices;
  final bool autoComplete;
  final StreamController<AudiobookBridgeEvent> _controller =
      StreamController<AudiobookBridgeEvent>.broadcast();

  final List<String> spokenTexts = [];
  final List<String> playedFilePaths = [];
  final List<String> queuedFilePaths = [];
  final List<double> playedPitchCents = [];
  final List<int> playedLeadPauseMs = [];
  final List<int> playedTrailPauseMs = [];
  final List<double> spokenPitches = [];
  final List<int> spokenTrailPauseMs = [];
  String? activePlaybackId;
  String? queuedPlaybackId;
  String? queuedPath;
  double? queuedPitchCents;
  double? queuedGainDb;
  int? queuedLeadPauseMs;
  int? queuedTrailPauseMs;
  bool paused = false;
  bool stopped = false;
  double currentRate = 1.0;
  double lastPitchCents = 0.0;
  double lastGainDb = 0.0;
  int lastLeadPauseMs = 0;
  int lastTrailPauseMs = 0;
  double lastSystemPitch = 1.0;
  String? lastSpeechLanguage;
  String? lastNowPlayingTitle;
  double? lastNowPlayingRate;
  bool simulatePlayFailureOnce = false;

  @override
  Stream<AudiobookBridgeEvent> get events => _controller.stream;

  void emitEvent(AudiobookBridgeEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  void completeCurrent({bool success = true}) {
    final id = activePlaybackId;
    if (id == null) {
      return;
    }
    if (success && queuedPlaybackId != null && queuedPath != null) {
      final nextId = queuedPlaybackId!;
      final nextPath = queuedPath!;
      lastPitchCents = queuedPitchCents ?? 0.0;
      lastGainDb = queuedGainDb ?? 0.0;
      lastLeadPauseMs = queuedLeadPauseMs ?? 0;
      lastTrailPauseMs = queuedTrailPauseMs ?? 0;
      playedPitchCents.add(lastPitchCents);
      playedLeadPauseMs.add(lastLeadPauseMs);
      playedTrailPauseMs.add(lastTrailPauseMs);
      queuedPlaybackId = null;
      queuedPath = null;
      queuedPitchCents = null;
      queuedGainDb = null;
      queuedLeadPauseMs = null;
      queuedTrailPauseMs = null;
      activePlaybackId = nextId;
      playedFilePaths.add(nextPath);
      emitEvent(
        BridgeQueuedStartedEvent(playbackId: nextId, previousPlaybackId: id),
      );
      return;
    }
    activePlaybackId = null;
    emitEvent(BridgeCompletedEvent(playbackId: id, success: success));
  }

  @override
  Future<List<SystemVoiceInfo>> listSystemVoices() async => _voices;

  @override
  Future<void> configureSession() async {}

  @override
  Future<void> updateNowPlaying({
    required String bookTitle,
    required String chapterTitle,
    required String speakerName,
    required bool isPlaying,
    required double rate,
    double? durationSeconds,
    double? elapsedSeconds,
  }) async {
    lastNowPlayingTitle = '$bookTitle · $chapterTitle ($speakerName)';
    lastNowPlayingRate = isPlaying ? rate : 0.0;
  }

  @override
  Future<void> speakSystemText({
    required String playbackId,
    required String text,
    String? voiceId,
    String gender = 'unspecified',
    String speechLanguage = 'mandarin',
    double rate = 1.0,
    double pitch = 1.0,
    double gainDb = 0.0,
    int leadPauseMs = 0,
    int trailPauseMs = 0,
  }) async {
    activePlaybackId = playbackId;
    queuedPlaybackId = null;
    queuedPath = null;
    paused = false;
    stopped = false;
    currentRate = rate;
    lastSystemPitch = pitch;
    lastGainDb = gainDb;
    lastLeadPauseMs = leadPauseMs;
    lastTrailPauseMs = trailPauseMs;
    lastSpeechLanguage = speechLanguage;
    spokenTexts.add(text);
    spokenPitches.add(pitch);
    spokenTrailPauseMs.add(trailPauseMs);
    if (autoComplete) {
      scheduleMicrotask(() => completeCurrent());
    }
  }

  @override
  Future<void> playAudioFile({
    required String playbackId,
    required String path,
    double rate = 1.0,
    double userRate = 1.0,
    double pitchCents = 0.0,
    double gainDb = 0.0,
    int leadPauseMs = 0,
    int trailPauseMs = 0,
  }) async {
    if (simulatePlayFailureOnce) {
      simulatePlayFailureOnce = false;
      throw StateError('Simulated corrupt audio clip');
    }
    activePlaybackId = playbackId;
    queuedPlaybackId = null;
    queuedPath = null;
    paused = false;
    stopped = false;
    currentRate = rate;
    lastPitchCents = pitchCents;
    lastGainDb = gainDb;
    lastLeadPauseMs = leadPauseMs;
    lastTrailPauseMs = trailPauseMs;
    playedFilePaths.add(path);
    playedPitchCents.add(pitchCents);
    playedLeadPauseMs.add(leadPauseMs);
    playedTrailPauseMs.add(trailPauseMs);
    if (autoComplete) {
      scheduleMicrotask(() => completeCurrent());
    }
  }

  @override
  Future<void> queueNextAudioFile({
    required String playbackId,
    required String path,
    double rate = 1.0,
    double userRate = 1.0,
    double pitchCents = 0.0,
    double gainDb = 0.0,
    int leadPauseMs = 0,
    int trailPauseMs = 0,
  }) async {
    queuedPlaybackId = playbackId;
    queuedPath = path;
    queuedPitchCents = pitchCents;
    queuedGainDb = gainDb;
    queuedLeadPauseMs = leadPauseMs;
    queuedTrailPauseMs = trailPauseMs;
    queuedFilePaths.add(path);
  }

  @override
  Future<void> pause() async {
    paused = true;
  }

  @override
  Future<bool> resume({double? rate}) async {
    if (activePlaybackId == null) {
      return false;
    }
    paused = false;
    if (rate != null) {
      currentRate = rate;
    }
    return true;
  }

  @override
  Future<void> setRate(double rate) async {
    currentRate = rate;
  }

  @override
  Future<void> stop() async {
    stopped = true;
    activePlaybackId = null;
    queuedPlaybackId = null;
    queuedPath = null;
    queuedPitchCents = null;
    queuedGainDb = null;
    queuedLeadPauseMs = null;
    queuedTrailPauseMs = null;
  }

  @override
  void dispose() {
    _controller.close();
  }
}

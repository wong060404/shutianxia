import 'dart:math' as math;

import 'package:meta/meta.dart';

/// Whether the user was last reading text or listening to multi-role audio.
enum PlaybackMode {
  read,
  listen;

  static PlaybackMode fromName(String? value) {
    return switch (value) {
      'listen' => PlaybackMode.listen,
      _ => PlaybackMode.read,
    };
  }
}

/// Role category in multi-role audiobook narration.
enum VoiceRoleType {
  narrator,
  character;

  static VoiceRoleType fromName(String? value) {
    return switch (value) {
      'character' => VoiceRoleType.character,
      _ => VoiceRoleType.narrator,
    };
  }
}

/// Voice timbre hint used when matching a character to a TTS voice profile.
enum VoiceGender {
  unspecified,
  female,
  male,
  neutral;

  static VoiceGender fromName(String? value) {
    return switch (value) {
      'female' => VoiceGender.female,
      'male' => VoiceGender.male,
      'neutral' => VoiceGender.neutral,
      _ => VoiceGender.unspecified,
    };
  }
}

/// Dramatic vocal emotion inferred from literary dialogue cues and punctuation.
enum SpeechEmotion {
  neutral,
  angry,
  surprised,
  whisper,
  sad,
  laugh,
  question,
  cold,
  excited,
  tense;

  static SpeechEmotion fromName(String? value) {
    if (value == null || value.isEmpty) {
      return SpeechEmotion.neutral;
    }
    return switch (value.trim().toLowerCase()) {
      'angry' || '怒' || '憤怒' || '愤怒' => SpeechEmotion.angry,
      'surprised' || '驚' || '驚訝' || '惊讶' => SpeechEmotion.surprised,
      'whisper' || '低語' || '低语' || '輕聲' || '轻声' => SpeechEmotion.whisper,
      'sad' || '悲' || '悲傷' || '悲伤' || '嘆息' || '叹息' => SpeechEmotion.sad,
      'laugh' || '笑' || '歡笑' || '欢笑' || '愉悅' || '愉悦' => SpeechEmotion.laugh,
      'question' || '問' || '疑問' || '疑问' => SpeechEmotion.question,
      'cold' || '冷' || '冷漠' || '淡漠' => SpeechEmotion.cold,
      'excited' || '激動' || '激动' || '感嘆' || '感叹' => SpeechEmotion.excited,
      'tense' || '緊張' || '紧张' || '急促' => SpeechEmotion.tense,
      _ => SpeechEmotion.neutral,
    };
  }
}

/// Unified expressive prosody instructions applied across offline neural TTS,
/// native iOS `AVAudioEngine` / `AVSpeechSynthesizer`, and Cloud BYOK engines.
@immutable
class ProsodyProfile {
  const ProsodyProfile({
    this.rateMul = 1.0,
    this.pitchCents = 0.0,
    this.leadPauseMs = 0,
    this.trailPauseMs = 0,
    this.gainDb = 0.0,
    this.silenceScale = 0.15,
    this.emotion = SpeechEmotion.neutral,
    this.intensity = 0.0,
  });

  static const ProsodyProfile neutral = ProsodyProfile();

  /// Multiplicative speed modifier applied atop user playback rate.
  final double rateMul;

  /// Pitch shift in musical cents (`100` cents = 1 semitone, clamped to ±400).
  final double pitchCents;

  /// Leading breath/transition silence scheduled before playback (ms).
  final int leadPauseMs;

  /// Trailing sentence/paragraph cadence pause scheduled after playback (ms).
  final int trailPauseMs;

  /// Relative loudness shaping in decibels (e.g., `-4.0` for whisper, `+1.5` angry).
  final double gainDb;

  /// Intra-sentence pause scale passed to `sherpa_onnx` `OfflineTtsGenerationConfig`.
  final double silenceScale;

  final SpeechEmotion emotion;

  /// Emotional intensity in `[0.0, 1.0]`.
  final double intensity;

  /// Converts [pitchCents] into an `AVSpeechUtterance.pitchMultiplier` factor.
  double get pitchMultiplier =>
      math.pow(2.0, pitchCents / 1200.0).toDouble().clamp(0.75, 1.35);

  /// Converts [gainDb] into a linear amplitude gain multiplier.
  double get linearGain =>
      math.pow(10.0, gainDb / 20.0).toDouble().clamp(0.4, 1.4);

  ProsodyProfile copyWith({
    double? rateMul,
    double? pitchCents,
    int? leadPauseMs,
    int? trailPauseMs,
    double? gainDb,
    double? silenceScale,
    SpeechEmotion? emotion,
    double? intensity,
  }) {
    return ProsodyProfile(
      rateMul: rateMul ?? this.rateMul,
      pitchCents: pitchCents ?? this.pitchCents,
      leadPauseMs: leadPauseMs ?? this.leadPauseMs,
      trailPauseMs: trailPauseMs ?? this.trailPauseMs,
      gainDb: gainDb ?? this.gainDb,
      silenceScale: silenceScale ?? this.silenceScale,
      emotion: emotion ?? this.emotion,
      intensity: intensity ?? this.intensity,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ProsodyProfile &&
        other.rateMul == rateMul &&
        other.pitchCents == pitchCents &&
        other.leadPauseMs == leadPauseMs &&
        other.trailPauseMs == trailPauseMs &&
        other.gainDb == gainDb &&
        other.silenceScale == silenceScale &&
        other.emotion == emotion &&
        other.intensity == intensity;
  }

  @override
  int get hashCode => Object.hash(
    rateMul,
    pitchCents,
    leadPauseMs,
    trailPauseMs,
    gainDb,
    silenceScale,
    emotion,
    intensity,
  );
}

/// Playback lifecycle status reserved for the future audiobook controller.
enum AudioPlaybackStatus { idle, preparing, playing, paused, error }

/// Describes a narrator or character voice profile for multi-role audiobook
/// playback (Tomato-novel style multi-character dramatic reading).
@immutable
class VoiceRole {
  const VoiceRole({
    required this.id,
    required this.name,
    required this.type,
    this.gender = VoiceGender.unspecified,
    this.tone = '',
    this.providerVoiceId,
    this.speed = 1.0,
    this.pitch = 1.0,
  });

  final String id;
  final String name;
  final VoiceRoleType type;
  final VoiceGender gender;
  final String tone;
  final String? providerVoiceId;
  final double speed;
  final double pitch;

  factory VoiceRole.defaultNarrator({String name = '旁白'}) {
    return VoiceRole(
      id: 'narrator',
      name: name,
      type: VoiceRoleType.narrator,
      gender: VoiceGender.neutral,
    );
  }

  VoiceRole copyWith({
    String? name,
    VoiceRoleType? type,
    VoiceGender? gender,
    String? tone,
    String? providerVoiceId,
    bool clearProviderVoiceId = false,
    double? speed,
    double? pitch,
  }) {
    return VoiceRole(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      gender: gender ?? this.gender,
      tone: tone ?? this.tone,
      providerVoiceId: clearProviderVoiceId
          ? null
          : (providerVoiceId ?? this.providerVoiceId),
      speed: speed ?? this.speed,
      pitch: pitch ?? this.pitch,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'gender': gender.name,
    'tone': tone,
    'providerVoiceId': providerVoiceId,
    'speed': speed,
    'pitch': pitch,
  };

  factory VoiceRole.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final name = (json['name'] as String?)?.trim() ?? '';
    if (id.isEmpty || name.isEmpty) {
      throw const FormatException('VoiceRole requires non-empty id and name');
    }
    return VoiceRole(
      id: id,
      name: name,
      type: VoiceRoleType.fromName(json['type'] as String?),
      gender: VoiceGender.fromName(json['gender'] as String?),
      tone: (json['tone'] as String?) ?? '',
      providerVoiceId: json['providerVoiceId'] as String?,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      pitch: (json['pitch'] as num?)?.toDouble() ?? 1.0,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is VoiceRole &&
        other.id == id &&
        other.name == name &&
        other.type == type &&
        other.gender == gender &&
        other.tone == tone &&
        other.providerVoiceId == providerVoiceId &&
        other.speed == speed &&
        other.pitch == pitch;
  }

  @override
  int get hashCode =>
      Object.hash(id, name, type, gender, tone, providerVoiceId, speed, pitch);
}

/// Points to a verbatim slice of a [Chapter.content] string attributed to a
/// specific [VoiceRole], preserving the Extractive Contract (never rewriting
/// original text) and enabling exact charOffset synchronization between
/// reading and listening.
@immutable
class DialogueSpan {
  DialogueSpan({
    required this.startCharOffset,
    required this.endCharOffset,
    required this.speakerRoleId,
    this.isDialogue = false,
    this.emotionTag,
  }) {
    if (startCharOffset < 0 || endCharOffset < startCharOffset) {
      throw RangeError(
        'Invalid DialogueSpan range: [$startCharOffset, $endCharOffset)',
      );
    }
  }

  final int startCharOffset;
  final int endCharOffset;
  final String speakerRoleId;
  final bool isDialogue;
  final String? emotionTag;

  int get length => endCharOffset - startCharOffset;

  bool containsOffset(int charOffset) {
    return charOffset >= startCharOffset && charOffset < endCharOffset;
  }

  /// Extracts the exact original text slice from [chapterContent].
  String extractText(String chapterContent) {
    if (endCharOffset > chapterContent.length) {
      throw RangeError.range(
        endCharOffset,
        0,
        chapterContent.length,
        'endCharOffset',
      );
    }
    return chapterContent.substring(startCharOffset, endCharOffset);
  }

  Map<String, dynamic> toJson() => {
    'startCharOffset': startCharOffset,
    'endCharOffset': endCharOffset,
    'speakerRoleId': speakerRoleId,
    'isDialogue': isDialogue,
    'emotionTag': emotionTag,
  };

  factory DialogueSpan.fromJson(Map<String, dynamic> json) {
    return DialogueSpan(
      startCharOffset: (json['startCharOffset'] as num).toInt(),
      endCharOffset: (json['endCharOffset'] as num).toInt(),
      speakerRoleId: (json['speakerRoleId'] as String?) ?? 'narrator',
      isDialogue: (json['isDialogue'] as bool?) ?? false,
      emotionTag: json['emotionTag'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is DialogueSpan &&
        other.startCharOffset == startCharOffset &&
        other.endCharOffset == endCharOffset &&
        other.speakerRoleId == speakerRoleId &&
        other.isDialogue == isDialogue &&
        other.emotionTag == emotionTag;
  }

  @override
  int get hashCode => Object.hash(
    startCharOffset,
    endCharOffset,
    speakerRoleId,
    isDialogue,
    emotionTag,
  );
}

/// Speaker-annotated script for a single chapter.
@immutable
class ChapterAudioScript {
  ChapterAudioScript({
    required this.chapterId,
    required List<DialogueSpan> spans,
    this.analyzedByAi = false,
    this.analyzedAt,
  }) : spans = List<DialogueSpan>.unmodifiable(spans);

  final String chapterId;
  final List<DialogueSpan> spans;
  final bool analyzedByAi;
  final DateTime? analyzedAt;

  /// Finds the index of the span covering [charOffset], or the nearest
  /// following span if [charOffset] falls on whitespace between spans.
  int spanIndexForOffset(int charOffset) {
    if (spans.isEmpty) {
      return -1;
    }
    for (var i = 0; i < spans.length; i++) {
      if (spans[i].containsOffset(charOffset)) {
        return i;
      }
      if (spans[i].startCharOffset > charOffset) {
        return i;
      }
    }
    return spans.length - 1;
  }

  Map<String, dynamic> toJson() => {
    'chapterId': chapterId,
    'spans': spans.map((s) => s.toJson()).toList(),
    'analyzedByAi': analyzedByAi,
    'analyzedAt': analyzedAt?.toUtc().toIso8601String(),
  };

  factory ChapterAudioScript.fromJson(Map<String, dynamic> json) {
    final rawSpans = (json['spans'] as List<dynamic>?) ?? const [];
    return ChapterAudioScript(
      chapterId: json['chapterId'] as String,
      spans: rawSpans
          .map((e) => DialogueSpan.fromJson(e as Map<String, dynamic>))
          .toList(),
      analyzedByAi: (json['analyzedByAi'] as bool?) ?? false,
      analyzedAt: json['analyzedAt'] == null
          ? null
          : DateTime.parse(json['analyzedAt'] as String).toUtc(),
    );
  }
}

/// Per-book voice cast table mapping narrator and characters to voice profiles.
@immutable
class AudiobookCast {
  AudiobookCast({required this.narratorRoleId, required List<VoiceRole> roles})
    : roles = List<VoiceRole>.unmodifiable(roles) {
    if (this.roles.isEmpty) {
      throw const FormatException(
        'AudiobookCast must contain at least one VoiceRole',
      );
    }
  }

  final String narratorRoleId;
  final List<VoiceRole> roles;

  factory AudiobookCast.defaultCast() {
    final narrator = VoiceRole.defaultNarrator();
    return AudiobookCast(narratorRoleId: narrator.id, roles: [narrator]);
  }

  VoiceRole get narratorRole => roleById(narratorRoleId);

  /// Looks up a role by [roleId], safely falling back to the narrator role
  /// so unknown speaker IDs never crash playback.
  VoiceRole roleById(String roleId) {
    for (final role in roles) {
      if (role.id == roleId) {
        return role;
      }
    }
    for (final role in roles) {
      if (role.id == narratorRoleId) {
        return role;
      }
    }
    return roles.first;
  }

  AudiobookCast upsertRole(VoiceRole role) {
    final updated = <VoiceRole>[];
    var replaced = false;
    for (final existing in roles) {
      if (existing.id == role.id) {
        updated.add(role);
        replaced = true;
      } else {
        updated.add(existing);
      }
    }
    if (!replaced) {
      updated.add(role);
    }
    return AudiobookCast(narratorRoleId: narratorRoleId, roles: updated);
  }

  Map<String, dynamic> toJson() => {
    'narratorRoleId': narratorRoleId,
    'roles': roles.map((r) => r.toJson()).toList(),
  };

  factory AudiobookCast.fromJson(Map<String, dynamic> json) {
    final rawRoles = (json['roles'] as List<dynamic>?) ?? const [];
    final roles = rawRoles
        .map((e) => VoiceRole.fromJson(e as Map<String, dynamic>))
        .toList();
    return AudiobookCast(
      narratorRoleId: (json['narratorRoleId'] as String?) ?? 'narrator',
      roles: roles,
    );
  }
}

/// Selectable speech synthesis backend for audiobooks.
enum TtsEngineType {
  /// Zero-download on-device iOS `AVSpeechSynthesizer` (Siri / system voices).
  iosSystem,

  /// On-demand open-source neural multi-voice synthesis via `sherpa_onnx`
  /// (`kokoro-int8-multi-lang-v1_1`, ~140 MB cached locally).
  localKokoro,

  /// Optional remote BYOK OpenAI-compatible `/audio/speech` endpoint.
  cloudByok;

  static TtsEngineType fromName(String? value) {
    return switch (value) {
      'localKokoro' => TtsEngineType.localKokoro,
      'cloudByok' => TtsEngineType.cloudByok,
      _ => TtsEngineType.iosSystem,
    };
  }
}

/// Strategy for assigning voices across narration and character dialogue.
enum AudioNarrationMode {
  /// Uses the single narrator preset for the entire chapter.
  singleVoice,

  /// Zero-token deterministic quote splitter: alternates between narrator and
  /// dialogue voice presets automatically.
  multiRoleRule,

  /// Uses AI-attributed speaker roles per chapter (explicit user action) with
  /// rule fallback for unattributed dialogue.
  multiRoleAi;

  static AudioNarrationMode fromName(String? value) {
    return switch (value) {
      'singleVoice' => AudioNarrationMode.singleVoice,
      'multiRoleAi' => AudioNarrationMode.multiRoleAi,
      _ => AudioNarrationMode.multiRoleRule,
    };
  }
}

/// Audiobook sleep timer preset modes.
enum SleepTimerMode {
  off,
  minutes15,
  minutes30,
  minutes45,
  minutes60,
  endOfChapter,
  endOfTwoChapters;

  int? get durationMinutes => switch (this) {
    SleepTimerMode.minutes15 => 15,
    SleepTimerMode.minutes30 => 30,
    SleepTimerMode.minutes45 => 45,
    SleepTimerMode.minutes60 => 60,
    _ => null,
  };

  static SleepTimerMode fromName(String? value) {
    return switch (value) {
      'minutes15' => SleepTimerMode.minutes15,
      'minutes30' => SleepTimerMode.minutes30,
      'minutes45' => SleepTimerMode.minutes45,
      'minutes60' => SleepTimerMode.minutes60,
      'endOfChapter' => SleepTimerMode.endOfChapter,
      'endOfTwoChapters' => SleepTimerMode.endOfTwoChapters,
      _ => SleepTimerMode.off,
    };
  }
}

/// Fine-grained speakable sentence segment carved out of a [DialogueSpan],
/// keeping segments concise (<= 110 chars) for low-latency neural synthesis
/// and exact `charOffset` reading-listening synchronization.
@immutable
class SpeechSegment {
  const SpeechSegment({
    required this.segmentIndex,
    required this.startCharOffset,
    required this.endCharOffset,
    required this.speakerRoleId,
    required this.isDialogue,
    required this.text,
    this.emotion = SpeechEmotion.neutral,
    this.intensity = 0.0,
    this.prosody,
    this.endsParagraph = false,
    this.isChapterTitle = false,
  });

  final int segmentIndex;
  final int startCharOffset;
  final int endCharOffset;
  final String speakerRoleId;
  final bool isDialogue;
  final String text;
  final SpeechEmotion emotion;
  final double intensity;
  final ProsodyProfile? prosody;
  final bool endsParagraph;
  final bool isChapterTitle;

  String? get emotionTag =>
      emotion == SpeechEmotion.neutral ? null : emotion.name;

  bool containsOffset(int charOffset) =>
      charOffset >= startCharOffset && charOffset < endCharOffset;

  SpeechSegment copyWith({
    int? segmentIndex,
    int? startCharOffset,
    int? endCharOffset,
    String? speakerRoleId,
    bool? isDialogue,
    String? text,
    SpeechEmotion? emotion,
    double? intensity,
    ProsodyProfile? prosody,
    bool? endsParagraph,
    bool? isChapterTitle,
  }) {
    return SpeechSegment(
      segmentIndex: segmentIndex ?? this.segmentIndex,
      startCharOffset: startCharOffset ?? this.startCharOffset,
      endCharOffset: endCharOffset ?? this.endCharOffset,
      speakerRoleId: speakerRoleId ?? this.speakerRoleId,
      isDialogue: isDialogue ?? this.isDialogue,
      text: text ?? this.text,
      emotion: emotion ?? this.emotion,
      intensity: intensity ?? this.intensity,
      prosody: prosody ?? this.prosody,
      endsParagraph: endsParagraph ?? this.endsParagraph,
      isChapterTitle: isChapterTitle ?? this.isChapterTitle,
    );
  }
}

/// Selectable spoken Chinese dialect for audiobook playback.
enum AudioSpeechLanguage {
  mandarin,
  cantonese;

  static AudioSpeechLanguage fromName(String? value) {
    return switch (value) {
      'cantonese' => AudioSpeechLanguage.cantonese,
      _ => AudioSpeechLanguage.mandarin,
    };
  }
}

/// Runtime state snapshot for [AudioPlayerController].
@immutable
class AudioPlaybackState {
  const AudioPlaybackState({
    this.bookId,
    this.chapterIndex = 0,
    this.charOffset = 0,
    this.status = AudioPlaybackStatus.idle,
    this.playbackRate = 1.0,
    this.activeSpeakerRoleId,
    this.activeSegmentIndex = -1,
    this.activeSegmentStartOffset = 0,
    this.activeSegmentEndOffset = 0,
    this.totalSegments = 0,
    this.activeEngine = TtsEngineType.iosSystem,
    this.narrationMode = AudioNarrationMode.multiRoleRule,
    this.speechLanguage = AudioSpeechLanguage.mandarin,
    this.dramaMode = true,
    this.sleepTimerMode = SleepTimerMode.off,
    this.sleepRemainingSeconds = 0,
    this.isBuffering = false,
    this.errorMessage,
  });

  final String? bookId;
  final int chapterIndex;
  final int charOffset;
  final AudioPlaybackStatus status;
  final double playbackRate;
  final String? activeSpeakerRoleId;
  final int activeSegmentIndex;
  final int activeSegmentStartOffset;
  final int activeSegmentEndOffset;
  final int totalSegments;
  final TtsEngineType activeEngine;
  final AudioNarrationMode narrationMode;
  final AudioSpeechLanguage speechLanguage;
  final bool dramaMode;
  final SleepTimerMode sleepTimerMode;
  final int sleepRemainingSeconds;
  final bool isBuffering;
  final String? errorMessage;

  static const AudioPlaybackState idle = AudioPlaybackState();

  bool get isPlaying => status == AudioPlaybackStatus.playing;
  bool get isPaused => status == AudioPlaybackStatus.paused;
  bool get isPreparing => status == AudioPlaybackStatus.preparing;
  bool get hasActiveSession =>
      bookId != null &&
      (status == AudioPlaybackStatus.playing ||
          status == AudioPlaybackStatus.paused ||
          status == AudioPlaybackStatus.preparing);

  AudioPlaybackState copyWith({
    String? bookId,
    int? chapterIndex,
    int? charOffset,
    AudioPlaybackStatus? status,
    double? playbackRate,
    String? activeSpeakerRoleId,
    bool clearActiveSpeakerRoleId = false,
    int? activeSegmentIndex,
    int? activeSegmentStartOffset,
    int? activeSegmentEndOffset,
    int? totalSegments,
    TtsEngineType? activeEngine,
    AudioNarrationMode? narrationMode,
    AudioSpeechLanguage? speechLanguage,
    bool? dramaMode,
    SleepTimerMode? sleepTimerMode,
    int? sleepRemainingSeconds,
    bool? isBuffering,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AudioPlaybackState(
      bookId: bookId ?? this.bookId,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      charOffset: charOffset ?? this.charOffset,
      status: status ?? this.status,
      playbackRate: playbackRate ?? this.playbackRate,
      activeSpeakerRoleId: clearActiveSpeakerRoleId
          ? null
          : (activeSpeakerRoleId ?? this.activeSpeakerRoleId),
      activeSegmentIndex: activeSegmentIndex ?? this.activeSegmentIndex,
      activeSegmentStartOffset:
          activeSegmentStartOffset ?? this.activeSegmentStartOffset,
      activeSegmentEndOffset:
          activeSegmentEndOffset ?? this.activeSegmentEndOffset,
      totalSegments: totalSegments ?? this.totalSegments,
      activeEngine: activeEngine ?? this.activeEngine,
      narrationMode: narrationMode ?? this.narrationMode,
      speechLanguage: speechLanguage ?? this.speechLanguage,
      dramaMode: dramaMode ?? this.dramaMode,
      sleepTimerMode: sleepTimerMode ?? this.sleepTimerMode,
      sleepRemainingSeconds:
          sleepRemainingSeconds ?? this.sleepRemainingSeconds,
      isBuffering: isBuffering ?? this.isBuffering,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

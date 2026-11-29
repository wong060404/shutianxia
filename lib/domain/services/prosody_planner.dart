import 'dart:math' as math;

import '../models/audio_models.dart';

/// Unified prosody & cadence planner translating [SpeechSegment] emotion,
/// [VoiceRole] archetype, and structural boundaries (sentences, paragraphs,
/// speaker handoffs, chapter titles) into concrete [ProsodyProfile] parameters.
///
/// Pure Dart domain service shared across all TTS backends:
/// - Offline `sherpa_onnx` (Chaowen VITS / Kokoro v1.1 / Cantonese VITS)
/// - Native iOS `AVAudioEngine` + `AVAudioUnitTimePitch`
/// - Native iOS `AVSpeechSynthesizer` (Cantonese / fallback)
/// - Cloud BYOK (`gpt-4o-mini-tts` instructions & speed)
class ProsodyPlanner {
  const ProsodyPlanner._();

  static const double _singleSpeakerPitchCapCents = 400.0;
  static const double _multiSpeakerPitchCapCents = 100.0;
  static const int _speakerSwitchBreathMs = 120;
  static const int _paragraphPauseMs = 650;
  static const int _chapterTitlePauseMs = 1000;
  static const int _ellipsisPauseMs = 420;

  static final RegExp _trailingEllipsisOrDash = RegExp(
    r'(?:……|…|\.{3,}|——|--|—)[」』”"\s]*$',
  );

  static const List<String> _elderKeywords = [
    '長者',
    '长者',
    '老者',
    '老人',
    '前輩',
    '前辈',
    '師父',
    '师父',
    '爺爺',
    '爷爷',
    '奶奶',
    '老頭',
    '老头',
    'elder',
  ];

  static const List<String> _childKeywords = [
    '小孩',
    '孩童',
    '幼童',
    '童聲',
    '童声',
    '小女孩',
    '小男孩',
    '娃娃',
    'child',
  ];

  /// Computes a [ProsodyProfile] for [segment].
  ///
  /// When [dramaMode] is `false`, returns [ProsodyProfile.neutral] so flat
  /// baseline reading behaves identically to the pre-drama implementation.
  static ProsodyProfile plan({
    required SpeechSegment segment,
    required VoiceRole role,
    SpeechSegment? previousSegment,
    required bool dramaMode,
    bool isMultiSpeakerModel = false,
  }) {
    if (!dramaMode) {
      return ProsodyProfile.neutral;
    }

    final emotion = segment.isDialogue
        ? segment.emotion
        : SpeechEmotion.neutral;
    final intensity = segment.isDialogue
        ? segment.intensity.clamp(0.0, 1.0)
        : 0.0;

    // 1. Base emotion table (radio-drama expressive defaults).
    final base = _emotionBase(emotion);
    final emotionScale = emotion == SpeechEmotion.neutral
        ? 0.0
        : (0.65 + 0.35 * (intensity > 0 ? intensity : 0.85));

    var rateMul = 1.0 + (base.rateMul - 1.0) * emotionScale;
    var pitchCents = base.pitchCents * emotionScale;
    var gainDb = base.gainDb * emotionScale;
    var trailPauseMs = base.trailPauseMs;
    final silenceScale = base.silenceScale;

    // 2. Role differentiation & VoiceRole speed/pitch support.
    rateMul *= role.speed.clamp(0.75, 1.35);
    if (role.pitch > 0 && (role.pitch - 1.0).abs() > 0.001) {
      final rolePitchCents = 1200.0 * (math.log(role.pitch) / math.ln2);
      pitchCents += isMultiSpeakerModel
          ? rolePitchCents * 0.25
          : rolePitchCents * 0.65;
    }

    if (!isMultiSpeakerModel && segment.isDialogue) {
      final roleHint = '${role.name} ${role.tone} ${role.providerVoiceId ?? ''}'
          .toLowerCase();
      if (_containsAny(roleHint, _childKeywords)) {
        pitchCents += 400.0;
        rateMul *= 1.08;
      } else if (_containsAny(roleHint, _elderKeywords)) {
        pitchCents -= 150.0;
        rateMul *= 0.92;
      } else if (role.gender == VoiceGender.male) {
        pitchCents -= 250.0;
      } else if (role.gender == VoiceGender.female) {
        pitchCents += 250.0;
      } else {
        // Unspecified dialogue character still contrasts gently above narrator.
        pitchCents += 140.0;
      }
    }

    final pitchCap = isMultiSpeakerModel
        ? _multiSpeakerPitchCapCents
        : _singleSpeakerPitchCapCents;
    pitchCents = pitchCents.clamp(-pitchCap, pitchCap);

    // 3. Structural breathing & cadence pauses.
    var leadPauseMs = 0;
    if (previousSegment != null &&
        (previousSegment.isDialogue != segment.isDialogue ||
            previousSegment.speakerRoleId != segment.speakerRoleId)) {
      leadPauseMs = _speakerSwitchBreathMs;
    }

    if (_trailingEllipsisOrDash.hasMatch(segment.text)) {
      trailPauseMs = math.max(trailPauseMs, _ellipsisPauseMs);
    }
    if (segment.endsParagraph) {
      trailPauseMs = math.max(trailPauseMs, _paragraphPauseMs);
    }
    if (segment.isChapterTitle) {
      trailPauseMs = math.max(trailPauseMs, _chapterTitlePauseMs);
    }

    return ProsodyProfile(
      rateMul: rateMul.clamp(0.72, 1.38),
      pitchCents: pitchCents,
      leadPauseMs: leadPauseMs,
      trailPauseMs: trailPauseMs,
      gainDb: gainDb.clamp(-5.0, 2.5),
      silenceScale: silenceScale,
      emotion: emotion,
      intensity: intensity,
    );
  }

  /// Attaches planned [ProsodyProfile]s to an entire ordered list of
  /// [SpeechSegment]s.
  static List<SpeechSegment> attachProsody({
    required List<SpeechSegment> segments,
    required AudiobookCast cast,
    required bool dramaMode,
    bool isMultiSpeakerModel = false,
  }) {
    if (segments.isEmpty) {
      return const [];
    }
    final result = <SpeechSegment>[];
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final role = cast.roleById(seg.speakerRoleId);
      final prev = i > 0 ? segments[i - 1] : null;
      final profile = plan(
        segment: seg,
        role: role,
        previousSegment: prev,
        dramaMode: dramaMode,
        isMultiSpeakerModel: isMultiSpeakerModel,
      );
      result.add(seg.copyWith(prosody: profile));
    }
    return List<SpeechSegment>.unmodifiable(result);
  }

  /// Builds expressive Chinese vocal acting instructions for Cloud TTS models
  /// that support an `instructions` prompt (such as OpenAI `gpt-4o-mini-tts`).
  static String? buildCloudInstructions({
    required VoiceRole role,
    required SpeechEmotion emotion,
    required AudioSpeechLanguage speechLanguage,
    required bool dramaMode,
  }) {
    final parts = <String>[];
    if (speechLanguage == AudioSpeechLanguage.cantonese) {
      parts.add('請全程使用自然道地的香港廣東話（粵語）朗讀，發音清晰準確，切勿切換為普通話。');
    }

    if (!dramaMode) {
      return parts.isEmpty ? null : parts.join(' ');
    }

    final roleDesc = role.type == VoiceRoleType.narrator
        ? '旁白說書人，吐字清晰、節奏沉穩有畫面感'
        : '${role.name}${role.tone.isNotEmpty ? '（${role.tone}）' : ''}';

    final emotionDesc = switch (emotion) {
      SpeechEmotion.angry => '以廣播劇方式演繹，情緒憤怒、咬字有力、語速稍快、氣勢迫人',
      SpeechEmotion.surprised => '以廣播劇方式演繹，語氣驚訝、音調明顯上揚、帶出震驚感',
      SpeechEmotion.excited => '以廣播劇方式演繹，情緒激昂振奮、語調高揚且有力量',
      SpeechEmotion.whisper => '以廣播劇方式演繹，壓低聲音、輕聲耳語、語速放慢且氣聲柔和',
      SpeechEmotion.sad => '以廣播劇方式演繹，語氣悲傷低沉、語速放緩、略帶哽咽與停頓',
      SpeechEmotion.cold => '以廣播劇方式演繹，語氣冷淡疏離、聲線壓低、不帶溫度',
      SpeechEmotion.question => '以廣播劇方式演繹，疑問語氣鮮明、句尾自然上揚',
      SpeechEmotion.laugh => '以廣播劇方式演繹，帶著笑意、語調輕快明亮',
      SpeechEmotion.tense => '以廣播劇方式演繹，語氣緊張急促、充滿懸念與壓迫感',
      SpeechEmotion.neutral =>
        role.type == VoiceRoleType.narrator
            ? '以有聲書廣播劇旁白方式朗讀，抑揚頓挫自然、句讀呼吸分明'
            : '以廣播劇角色對白方式朗讀，自然生動、富有語氣起伏',
    };

    parts.add('角色：$roleDesc。$emotionDesc。');
    return parts.join(' ');
  }

  static _EmotionPreset _emotionBase(SpeechEmotion emotion) {
    return switch (emotion) {
      SpeechEmotion.angry => const _EmotionPreset(
        rateMul: 1.12,
        pitchCents: 120.0,
        trailPauseMs: 180,
        gainDb: 1.5,
        silenceScale: 0.10,
      ),
      SpeechEmotion.surprised => const _EmotionPreset(
        rateMul: 1.08,
        pitchCents: 180.0,
        trailPauseMs: 220,
        gainDb: 1.0,
        silenceScale: 0.12,
      ),
      SpeechEmotion.excited => const _EmotionPreset(
        rateMul: 1.08,
        pitchCents: 150.0,
        trailPauseMs: 200,
        gainDb: 1.2,
        silenceScale: 0.12,
      ),
      SpeechEmotion.whisper => const _EmotionPreset(
        rateMul: 0.90,
        pitchCents: -60.0,
        trailPauseMs: 260,
        gainDb: -4.0,
        silenceScale: 0.24,
      ),
      SpeechEmotion.sad => const _EmotionPreset(
        rateMul: 0.86,
        pitchCents: -120.0,
        trailPauseMs: 420,
        gainDb: -1.5,
        silenceScale: 0.28,
      ),
      SpeechEmotion.cold => const _EmotionPreset(
        rateMul: 0.94,
        pitchCents: -80.0,
        trailPauseMs: 300,
        gainDb: -0.5,
        silenceScale: 0.22,
      ),
      SpeechEmotion.question => const _EmotionPreset(
        rateMul: 1.00,
        pitchCents: 90.0,
        trailPauseMs: 260,
        gainDb: 0.0,
        silenceScale: 0.16,
      ),
      SpeechEmotion.laugh => const _EmotionPreset(
        rateMul: 1.06,
        pitchCents: 140.0,
        trailPauseMs: 200,
        gainDb: 0.5,
        silenceScale: 0.14,
      ),
      SpeechEmotion.tense => const _EmotionPreset(
        rateMul: 1.04,
        pitchCents: 40.0,
        trailPauseMs: 340,
        gainDb: 0.0,
        silenceScale: 0.26,
      ),
      SpeechEmotion.neutral => const _EmotionPreset(
        rateMul: 1.00,
        pitchCents: 0.0,
        trailPauseMs: 220,
        gainDb: 0.0,
        silenceScale: 0.15,
      ),
    };
  }

  static bool _containsAny(String text, List<String> keywords) {
    for (final kw in keywords) {
      if (text.contains(kw)) {
        return true;
      }
    }
    return false;
  }
}

class _EmotionPreset {
  const _EmotionPreset({
    required this.rateMul,
    required this.pitchCents,
    required this.trailPauseMs,
    required this.gainDb,
    required this.silenceScale,
  });

  final double rateMul;
  final double pitchCents;
  final int trailPauseMs;
  final double gainDb;
  final double silenceScale;
}

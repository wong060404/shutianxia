import 'package:meta/meta.dart';

import '../models/audio_models.dart';
import '../models/book.dart';

/// Inferred dramatic emotion and strength (`0.0..1.0`) for a dialogue span or
/// individual sentence segment.
@immutable
class EmotionCue {
  const EmotionCue({
    this.emotion = SpeechEmotion.neutral,
    this.intensity = 0.0,
  });

  static const EmotionCue neutral = EmotionCue();

  final SpeechEmotion emotion;
  final double intensity;

  @override
  bool operator ==(Object other) =>
      other is EmotionCue &&
      other.emotion == emotion &&
      other.intensity == intensity;

  @override
  int get hashCode => Object.hash(emotion, intensity);
}

/// Zero-latency, offline Chinese literary emotion analyzer.
///
/// Infers dramatic vocal emotions from Traditional & Simplified speech-reporting
/// verbs (`怒喝`, `冷笑道`, `輕聲問`, `哽咽`, etc.) in the ±12-character window
/// around dialogue quotations, combined with expressive punctuation cues
/// (`！？`, `！！`, `？`, `……`, `——`, `！`).
///
/// Narration spans always remain [SpeechEmotion.neutral] so the storyteller's
/// baseline voice stays steady while character dialogue carries vivid contrast.
class EmotionCueAnalyzer {
  const EmotionCueAnalyzer._();

  static const int _contextWindowChars = 12;

  static const List<String> _angryCues = [
    '怒道',
    '怒喝',
    '喝道',
    '吼道',
    '怒吼',
    '暴喝',
    '厲聲',
    '厉声',
    '咬牙',
    '怒斥',
    '叱道',
    '拍案',
    '大怒',
    '憤然',
    '愤然',
    '斥道',
    '咆哮',
    '嘶吼',
    '怒罵',
    '怒骂',
    '暴怒',
    '冷喝',
    '大喝',
  ];

  static const List<String> _coldCues = [
    '冷笑',
    '冷冷',
    '淡淡道',
    '淡淡說',
    '淡淡说',
    '漠然',
    '森然',
    '陰沉',
    '阴沉',
    '寒聲',
    '寒声',
    '冰冷',
    '不屑',
    '嗤笑',
    '冷哼',
    '冷聲',
    '冷声',
    '淡聲',
    '淡声',
    '面無表情',
    '面无表情',
  ];

  static const List<String> _whisperCues = [
    '輕聲',
    '轻声',
    '低聲',
    '低声',
    '悄聲',
    '悄声',
    '耳語',
    '耳语',
    '喃喃',
    '呢喃',
    '小聲',
    '小声',
    '輕輕道',
    '轻轻道',
    '輕輕說',
    '轻轻说',
    '壓低聲音',
    '压低声音',
    '低語',
    '低语',
    '密語',
    '密语',
    '微聲',
    '微声',
    '暗道',
  ];

  static const List<String> _sadCues = [
    '哽咽',
    '泣道',
    '哭道',
    '嘆道',
    '叹道',
    '嘆息',
    '叹息',
    '輕嘆',
    '轻叹',
    '長嘆',
    '长叹',
    '哀聲',
    '哀声',
    '悲聲',
    '悲声',
    '含淚',
    '含泪',
    '淚眼',
    '泪眼',
    '嗚咽',
    '呜咽',
    '黯然',
    '淒然',
    '凄然',
    '苦笑',
    '沙啞',
    '沙哑',
    '哀傷',
    '哀伤',
    '抽泣',
  ];

  static const List<String> _laughCues = [
    '笑道',
    '笑嘻嘻',
    '哈哈',
    '大笑',
    '輕笑',
    '轻笑',
    '微笑道',
    '微笑說',
    '微笑说',
    '笑著說',
    '笑着说',
    '笑著道',
    '笑着道',
    '笑問',
    '笑问',
    '咯咯',
    '嘿嘿',
    '呵呵',
    '噗嗤',
    '歡笑',
    '欢笑',
    '欣喜',
    '喜道',
    '大喜',
  ];

  static const List<String> _surprisedCues = [
    '驚道',
    '惊道',
    '失聲',
    '失声',
    '驚呼',
    '惊呼',
    '驚叫',
    '惊叫',
    '愕然',
    '駭然',
    '骇然',
    '震驚',
    '震惊',
    '驚訝',
    '惊讶',
    '錯愕',
    '错愕',
    '大驚',
    '大惊',
    '脫口而出',
    '脱口而出',
    '吃驚',
    '吃惊',
    '驚異',
    '惊异',
  ];

  static const List<String> _tenseCues = [
    '急道',
    '急忙',
    '顫聲',
    '颤声',
    '喘息',
    '焦急',
    '慌忙',
    '連忙',
    '连忙',
    '催促',
    '驚慌',
    '惊慌',
    '急切',
    '屏息',
    '緊張',
    '紧张',
    '喘道',
    '慌道',
  ];

  static final RegExp _outerQuotes = RegExp(r'^[「『“"\s]+|[」』”"\s]+$');
  static final RegExp _exclamQuestion = RegExp(r'！？|？！|!\?|\?!');
  static final RegExp _doubleExclam = RegExp(r'！！|!!');
  static final RegExp _trailingEllipsisOrDash = RegExp(
    r'(?:……|…|\.{3,}|——|--|—)$',
  );
  static final RegExp _trailingQuestion = RegExp(r'[？?]$');
  static final RegExp _trailingExclam = RegExp(r'[！!]$');

  /// Annotates every dialogue [DialogueSpan] in [script] with an inferred
  /// `emotionTag` without altering any text offsets or overwriting an explicit
  /// AI-provided `emotionTag`.
  static ChapterAudioScript annotateScript({
    required Chapter chapter,
    required ChapterAudioScript script,
  }) {
    if (script.spans.isEmpty || chapter.content.isEmpty) {
      return script;
    }
    final content = chapter.content;
    final annotated = <DialogueSpan>[];
    for (final span in script.spans) {
      if (!span.isDialogue) {
        annotated.add(span);
        continue;
      }
      final existing = SpeechEmotion.fromName(span.emotionTag);
      if (existing != SpeechEmotion.neutral) {
        annotated.add(span);
        continue;
      }
      final start = span.startCharOffset.clamp(0, content.length);
      final end = span.endCharOffset.clamp(start, content.length);
      final dialogueText = content.substring(start, end);
      final preceding = _slicePrecedingWindow(content, start);
      final following = _sliceFollowingWindow(content, end);
      final cue = analyzeDialogue(
        dialogueText: dialogueText,
        precedingContext: preceding,
        followingContext: following,
      );
      annotated.add(
        DialogueSpan(
          startCharOffset: span.startCharOffset,
          endCharOffset: span.endCharOffset,
          speakerRoleId: span.speakerRoleId,
          isDialogue: true,
          emotionTag: cue.emotion == SpeechEmotion.neutral
              ? null
              : cue.emotion.name,
        ),
      );
    }
    return ChapterAudioScript(
      chapterId: script.chapterId,
      spans: annotated,
      analyzedByAi: script.analyzedByAi,
      analyzedAt: script.analyzedAt,
    );
  }

  /// Infers emotion for a single quoted dialogue line from its surrounding
  /// narrator context and internal punctuation.
  static EmotionCue analyzeDialogue({
    required String dialogueText,
    String precedingContext = '',
    String followingContext = '',
    String? existingEmotionTag,
  }) {
    final explicit = SpeechEmotion.fromName(existingEmotionTag);
    if (explicit != SpeechEmotion.neutral) {
      return EmotionCue(emotion: explicit, intensity: 0.90);
    }

    final preWindow = _clipTailContext(precedingContext);
    final postWindow = _clipHeadContext(followingContext);
    final combinedContext = '$preWindow $postWindow';
    final cleanDialogue = dialogueText.replaceAll(_outerQuotes, '').trim();

    // Priority 1: Explicit speech verbs / manner cues around the quote.
    final hasExclam =
        cleanDialogue.contains('！') || cleanDialogue.contains('!');
    if (_containsAny(combinedContext, _angryCues)) {
      return EmotionCue(
        emotion: SpeechEmotion.angry,
        intensity: hasExclam ? 1.0 : 0.90,
      );
    }
    if (_containsAny(combinedContext, _surprisedCues)) {
      return EmotionCue(
        emotion: SpeechEmotion.surprised,
        intensity: hasExclam ? 1.0 : 0.90,
      );
    }
    if (_containsAny(combinedContext, _whisperCues)) {
      return const EmotionCue(emotion: SpeechEmotion.whisper, intensity: 0.85);
    }
    if (_containsAny(combinedContext, _sadCues)) {
      return const EmotionCue(emotion: SpeechEmotion.sad, intensity: 0.85);
    }
    if (_containsAny(combinedContext, _coldCues)) {
      return const EmotionCue(emotion: SpeechEmotion.cold, intensity: 0.80);
    }
    if (_containsAny(combinedContext, _laughCues)) {
      return const EmotionCue(emotion: SpeechEmotion.laugh, intensity: 0.80);
    }
    if (_containsAny(combinedContext, _tenseCues)) {
      return const EmotionCue(emotion: SpeechEmotion.tense, intensity: 0.80);
    }

    // Priority 2: Explicit onomatopoeic laughter inside the quote (takes
    // precedence over a generic trailing exclamation like 「哈哈哈，痛快！」).
    if (_containsAny(cleanDialogue, const ['哈哈', '嘿嘿', '咯咯', '呵呵'])) {
      return EmotionCue(
        emotion: SpeechEmotion.laugh,
        intensity: hasExclam ? 0.90 : 0.78,
      );
    }

    // Priority 3: Punctuation cues inside the dialogue itself.
    final punctCue = analyzePunctuation(cleanDialogue);
    if (punctCue.emotion != SpeechEmotion.neutral) {
      return punctCue;
    }

    return EmotionCue.neutral;
  }

  /// Refines a single sentence inside a dialogue span (or keeps narration
  /// neutral). Used both by the sentence chunker to avoid merging contrasting
  /// emotions and to attach per-sentence emotion tags to [SpeechSegment]s.
  static EmotionCue analyzeSentence(
    String sentenceText, {
    required bool isDialogue,
    SpeechEmotion spanEmotion = SpeechEmotion.neutral,
  }) {
    if (!isDialogue) {
      return EmotionCue.neutral;
    }
    final clean = sentenceText.replaceAll(_outerQuotes, '').trim();
    final punctCue = analyzePunctuation(clean);

    // Strong contextual emotions (angry, whisper, sad, cold, laugh, surprised,
    // tense) govern the whole span, unless a specific sub-sentence has an
    // unmistakable rising question or shock exclamation.
    if (spanEmotion != SpeechEmotion.neutral) {
      if (spanEmotion == SpeechEmotion.excited &&
          punctCue.emotion == SpeechEmotion.question) {
        return punctCue;
      }
      if (punctCue.emotion == SpeechEmotion.surprised &&
          spanEmotion != SpeechEmotion.angry) {
        return punctCue;
      }
      final boost = (clean.contains('！') || clean.contains('!')) ? 0.95 : 0.85;
      return EmotionCue(emotion: spanEmotion, intensity: boost);
    }

    if (_containsAny(clean, const ['哈哈', '嘿嘿', '咯咯', '呵呵'])) {
      return const EmotionCue(emotion: SpeechEmotion.laugh, intensity: 0.80);
    }
    if (punctCue.emotion != SpeechEmotion.neutral) {
      return punctCue;
    }
    return EmotionCue.neutral;
  }

  /// Pure punctuation emotion detector for a trimmed sentence string.
  static EmotionCue analyzePunctuation(String text) {
    final clean = text.replaceAll(_outerQuotes, '').trim();
    if (clean.isEmpty) {
      return EmotionCue.neutral;
    }
    if (_exclamQuestion.hasMatch(clean)) {
      return const EmotionCue(
        emotion: SpeechEmotion.surprised,
        intensity: 0.92,
      );
    }
    if (_doubleExclam.hasMatch(clean)) {
      return const EmotionCue(emotion: SpeechEmotion.excited, intensity: 0.95);
    }
    if (_trailingQuestion.hasMatch(clean)) {
      return const EmotionCue(emotion: SpeechEmotion.question, intensity: 0.78);
    }
    if (_trailingEllipsisOrDash.hasMatch(clean)) {
      return const EmotionCue(emotion: SpeechEmotion.tense, intensity: 0.72);
    }
    if (_trailingExclam.hasMatch(clean)) {
      return const EmotionCue(emotion: SpeechEmotion.excited, intensity: 0.72);
    }
    return EmotionCue.neutral;
  }

  static String _slicePrecedingWindow(String content, int quoteStart) {
    if (quoteStart <= 0) return '';
    final rawStart = (quoteStart - _contextWindowChars).clamp(0, quoteStart);
    final raw = content.substring(rawStart, quoteStart);
    return _clipTailContext(raw);
  }

  static String _sliceFollowingWindow(String content, int quoteEnd) {
    if (quoteEnd >= content.length) return '';
    final rawEnd = (quoteEnd + _contextWindowChars).clamp(
      quoteEnd,
      content.length,
    );
    final raw = content.substring(quoteEnd, rawEnd);
    return _clipHeadContext(raw);
  }

  /// Keeps at most [_contextWindowChars] after the last newline so cues from a
  /// previous paragraph never bleed into the current dialogue line.
  static String _clipTailContext(String text) {
    if (text.isEmpty) return '';
    final nl = text.lastIndexOf('\n');
    final line = nl == -1 ? text : text.substring(nl + 1);
    if (line.length <= _contextWindowChars) return line;
    return line.substring(line.length - _contextWindowChars);
  }

  /// Keeps at most [_contextWindowChars] before the first newline so cues from
  /// the next paragraph never bleed backward into the current dialogue line.
  static String _clipHeadContext(String text) {
    if (text.isEmpty) return '';
    final nl = text.indexOf('\n');
    final line = nl == -1 ? text : text.substring(0, nl);
    if (line.length <= _contextWindowChars) return line;
    return line.substring(0, _contextWindowChars);
  }

  static bool _containsAny(String haystack, List<String> needles) {
    if (haystack.isEmpty) return false;
    for (final needle in needles) {
      if (haystack.contains(needle)) {
        return true;
      }
    }
    return false;
  }
}

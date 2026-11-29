import '../models/audio_models.dart';
import '../models/book.dart';
import 'emotion_cue_analyzer.dart';

/// Pure-Dart sentence chunker converting speaker-annotated [ChapterAudioScript]
/// spans into speakable [SpeechSegment]s capped at [maxSegmentChars] characters
/// while preserving exact `[startCharOffset, endCharOffset)` ranges into
/// [Chapter.content] so reading highlights and listening progress stay locked 1:1.
class SpeechSentenceChunker {
  const SpeechSentenceChunker._();

  static const int defaultMaxSegmentChars = 76;
  static const int _minFluentChunkChars = 34;

  static final RegExp _hasSpeakableContent = RegExp(
    r'[\u4e00-\u9fff\u3400-\u4dbfA-Za-z0-9]',
  );

  static final RegExp _chapterHeadingPattern = RegExp(
    r'^(?:第[零一二三四五六七八九十百千萬两兩0-9]+[章回節节卷部篇集]|序章|楔子|尾聲|尾声|番外)',
  );

  static const Set<int> _hardDelimiters = {
    0x3002, // 。
    0xFF01, // ！
    0xFF1F, // ？
    0xFF1B, // ；
    0x002E, // .
    0x0021, // !
    0x003F, // ?
    0x003B, // ;
    0x000A, // \n
  };

  static const Set<int> _softDelimiters = {
    0xFF0C, // ，
    0x3001, // 、
    0xFF1A, // ：
    0x002C, // ,
    0x003A, // :
    0x0020, // space
  };

  static const Set<int> _closingQuotes = {
    0x300D, // 」
    0x300F, // 』
    0x201D, // ”
    0x2019, // ’
    0xFF09, // ）
    0x0029, // )
    0x300B, // 》
  };

  /// Splits [chapter] using pre-analyzed [script] (or single narrator fallback
  /// if [script.spans] is empty) into sequential, non-overlapping [SpeechSegment]s.
  static List<SpeechSegment> buildSegments({
    required Chapter chapter,
    required ChapterAudioScript script,
    bool singleVoiceOnly = false,
    String narratorRoleId = 'narrator',
    int maxSegmentChars = defaultMaxSegmentChars,
  }) {
    final content = chapter.content;
    if (content.isEmpty) {
      return const [];
    }

    final spans = script.spans.isEmpty
        ? [
            DialogueSpan(
              startCharOffset: 0,
              endCharOffset: content.length,
              speakerRoleId: narratorRoleId,
              isDialogue: false,
            ),
          ]
        : script.spans;

    final segments = <SpeechSegment>[];
    final safeMax = maxSegmentChars.clamp(24, 240);
    final normalizedTitle = chapter.title.trim();

    for (final span in spans) {
      final spanStart = span.startCharOffset.clamp(0, content.length);
      final spanEnd = span.endCharOffset.clamp(spanStart, content.length);
      if (spanEnd <= spanStart) {
        continue;
      }
      final effectiveRole = singleVoiceOnly
          ? narratorRoleId
          : span.speakerRoleId;
      final isDialogue = !singleVoiceOnly && span.isDialogue;
      final spanEmotion = isDialogue
          ? SpeechEmotion.fromName(span.emotionTag)
          : SpeechEmotion.neutral;

      var cursor = spanStart;
      while (cursor < spanEnd) {
        // Trim leading whitespace while keeping offset strictly accurate.
        while (cursor < spanEnd && _isWhitespace(content.codeUnitAt(cursor))) {
          cursor++;
        }
        if (cursor >= spanEnd) {
          break;
        }

        final remaining = spanEnd - cursor;
        int cutEnd;
        if (remaining <= safeMax) {
          cutEnd = _findFluentHardBreak(
            content,
            cursor,
            spanEnd,
            safeMax,
            respectEmotionBoundaries: isDialogue,
          );
        } else {
          final windowEnd = cursor + safeMax;
          cutEnd = _findBestBreak(
            content,
            cursor,
            windowEnd,
            spanEnd,
            safeMax,
            respectEmotionBoundaries: isDialogue,
          );
        }
        if (cutEnd <= cursor) {
          cutEnd = (cursor + safeMax).clamp(cursor + 1, spanEnd);
        }

        var trimmedEnd = cutEnd;
        while (trimmedEnd > cursor &&
            _isWhitespace(content.codeUnitAt(trimmedEnd - 1))) {
          trimmedEnd--;
        }

        if (trimmedEnd > cursor) {
          final slice = content.substring(cursor, trimmedEnd);
          if (_hasSpeakableContent.hasMatch(slice)) {
            final endsParagraph = _isFollowedByParagraphBreak(
              content,
              trimmedEnd,
            );
            final isTitle =
                segments.isEmpty &&
                !isDialogue &&
                endsParagraph &&
                slice.length <= 40 &&
                ((normalizedTitle.isNotEmpty && slice == normalizedTitle) ||
                    _chapterHeadingPattern.hasMatch(slice));
            final cue = EmotionCueAnalyzer.analyzeSentence(
              slice,
              isDialogue: isDialogue,
              spanEmotion: spanEmotion,
            );
            segments.add(
              SpeechSegment(
                segmentIndex: segments.length,
                startCharOffset: cursor,
                endCharOffset: trimmedEnd,
                speakerRoleId: effectiveRole,
                isDialogue: isDialogue,
                text: slice,
                emotion: cue.emotion,
                intensity: cue.intensity,
                endsParagraph: endsParagraph,
                isChapterTitle: isTitle,
              ),
            );
          }
        }
        cursor = cutEnd;
      }
    }

    return List<SpeechSegment>.unmodifiable(segments);
  }

  /// Finds the segment containing [charOffset], or the closest following segment.
  static int segmentIndexForOffset(
    List<SpeechSegment> segments,
    int charOffset,
  ) {
    if (segments.isEmpty) {
      return -1;
    }
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (seg.containsOffset(charOffset) || seg.startCharOffset > charOffset) {
        return i;
      }
    }
    return segments.length - 1;
  }

  /// Finds a natural sentence break, merging tiny consecutive same-paragraph
  /// sentences up to [safeMax] so neural TTS speaks fluently without choppy
  /// per-clause restarts. Always stops at newlines (`\n`) and never merges
  /// sentences with contrasting punctuation emotions in dialogue.
  static int _findFluentHardBreak(
    String text,
    int start,
    int limit,
    int safeMax, {
    bool respectEmotionBoundaries = false,
  }) {
    var bestEnd = _findFirstHardBreak(text, start, limit);
    if (respectEmotionBoundaries && bestEnd < limit) {
      final firstEmotion = EmotionCueAnalyzer.analyzePunctuation(
        text.substring(start, bestEnd),
      ).emotion;
      if (firstEmotion != SpeechEmotion.neutral) {
        return bestEnd;
      }
    }
    while (bestEnd < limit) {
      // Never merge across paragraph/line breaks.
      if (bestEnd > start && text.codeUnitAt(bestEnd - 1) == 0x0A) {
        break;
      }
      if (bestEnd - start >= _minFluentChunkChars) {
        break;
      }
      final nextEnd = _findFirstHardBreak(text, bestEnd, limit);
      if (nextEnd <= bestEnd || nextEnd - start > safeMax) {
        break;
      }
      if (respectEmotionBoundaries) {
        final prevEmotion = EmotionCueAnalyzer.analyzePunctuation(
          text.substring(start, bestEnd),
        ).emotion;
        final nextEmotion = EmotionCueAnalyzer.analyzePunctuation(
          text.substring(bestEnd, nextEnd),
        ).emotion;
        if (prevEmotion != nextEmotion) {
          break;
        }
      }
      bestEnd = nextEnd;
    }
    return bestEnd;
  }

  static int _findFirstHardBreak(String text, int start, int limit) {
    for (var i = start; i < limit; i++) {
      final code = text.codeUnitAt(i);
      if (_hardDelimiters.contains(code)) {
        var end = i + 1;
        // Consume consecutive punctuation runs (e.g. ！？, ！！, ...).
        while (end < limit &&
            _hardDelimiters.contains(text.codeUnitAt(end)) &&
            text.codeUnitAt(end) != 0x0A) {
          end++;
        }
        while (end < limit && _closingQuotes.contains(text.codeUnitAt(end))) {
          end++;
        }
        return end;
      }
      // Treat ellipsis (`……` / `…`) or em-dash (`——`) followed by speakable
      // text or end-of-span as a natural dramatic break while keeping the
      // punctuation attached to the clause tail.
      if (code == 0x2026 || code == 0x2014) {
        var end = i + 1;
        while (end < limit && text.codeUnitAt(end) == code) {
          end++;
        }
        while (end < limit && _closingQuotes.contains(text.codeUnitAt(end))) {
          end++;
        }
        if (end - start >= 4) {
          return end;
        }
      }
    }
    return limit;
  }

  static int _findBestBreak(
    String text,
    int start,
    int windowEnd,
    int spanEnd,
    int safeMax, {
    bool respectEmotionBoundaries = false,
  }) {
    final safeLimit = windowEnd.clamp(start, spanEnd);
    final hardFirst = _findFluentHardBreak(
      text,
      start,
      safeLimit,
      safeMax,
      respectEmotionBoundaries: respectEmotionBoundaries,
    );
    if (hardFirst < safeLimit) {
      return hardFirst;
    }

    // Prefer the rightmost soft delimiter in the upper half of the window.
    final minSplit = start + ((safeLimit - start) ~/ 3);
    for (var i = safeLimit - 1; i >= minSplit; i--) {
      if (_softDelimiters.contains(text.codeUnitAt(i))) {
        var end = i + 1;
        while (end < spanEnd && _closingQuotes.contains(text.codeUnitAt(end))) {
          end++;
        }
        return end;
      }
    }
    return safeLimit;
  }

  static bool _isFollowedByParagraphBreak(String content, int index) {
    var cursor = index;
    while (cursor < content.length) {
      final code = content.codeUnitAt(cursor);
      if (code == 0x0A) {
        return true;
      }
      if (code == 0x20 || code == 0x0D || code == 0x09 || code == 0x3000) {
        cursor++;
        continue;
      }
      return false;
    }
    return true;
  }

  static bool _isWhitespace(int code) =>
      code == 0x20 ||
      code == 0x0A ||
      code == 0x0D ||
      code == 0x09 ||
      code == 0x3000;
}

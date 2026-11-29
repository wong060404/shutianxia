import '../models/audio_models.dart';
import '../models/book.dart';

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
          cutEnd = _findFluentHardBreak(content, cursor, spanEnd, safeMax);
        } else {
          final windowEnd = cursor + safeMax;
          cutEnd = _findBestBreak(content, cursor, windowEnd, spanEnd, safeMax);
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
            segments.add(
              SpeechSegment(
                segmentIndex: segments.length,
                startCharOffset: cursor,
                endCharOffset: trimmedEnd,
                speakerRoleId: effectiveRole,
                isDialogue: isDialogue,
                text: slice,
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
  /// per-clause restarts. Always stops at newlines (`\n`).
  static int _findFluentHardBreak(
    String text,
    int start,
    int limit,
    int safeMax,
  ) {
    var bestEnd = _findFirstHardBreak(text, start, limit);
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
      bestEnd = nextEnd;
    }
    return bestEnd;
  }

  static int _findFirstHardBreak(String text, int start, int limit) {
    for (var i = start; i < limit; i++) {
      final code = text.codeUnitAt(i);
      if (_hardDelimiters.contains(code)) {
        var end = i + 1;
        while (end < limit && _closingQuotes.contains(text.codeUnitAt(end))) {
          end++;
        }
        return end;
      }
    }
    return limit;
  }

  static int _findBestBreak(
    String text,
    int start,
    int windowEnd,
    int spanEnd,
    int safeMax,
  ) {
    final safeLimit = windowEnd.clamp(start, spanEnd);
    final hardFirst = _findFluentHardBreak(text, start, safeLimit, safeMax);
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

  static bool _isWhitespace(int code) =>
      code == 0x20 ||
      code == 0x0A ||
      code == 0x0D ||
      code == 0x09 ||
      code == 0x3000;
}

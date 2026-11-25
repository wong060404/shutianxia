import '../models/audio_models.dart';
import '../models/book.dart';
import 'audiobook_interfaces.dart';

/// Zero-network, deterministic Chinese dialogue splitter implementing
/// [VoiceScriptAnalyzer].
///
/// Recognizes Traditional (`「…」`, `『…』`) and Simplified (`“…”`) dialogue
/// quotations and emits contiguous, non-overlapping [DialogueSpan]s covering
/// 100% of [Chapter.content] verbatim so reading and listening stay perfectly
/// synchronized by `charOffset`.
///
/// Future AI speaker attribution can refine `speakerRoleId` and `emotionTag`
/// on dialogue spans without altering the underlying offsets or original text.
class RuleDialogueAnalyzer implements VoiceScriptAnalyzer {
  const RuleDialogueAnalyzer({
    this.defaultDialogueRoleId = 'dialogue_character',
  });

  final String defaultDialogueRoleId;

  static const Map<int, int> _quotePairs = {
    0x300C: 0x300D, // 「 -> 」
    0x300E: 0x300F, // 『 -> 』
    0x201C: 0x201D, // “ -> ”
  };

  @override
  Future<ChapterAudioScript> analyze({
    required Chapter chapter,
    required AudiobookCast cast,
  }) async {
    return analyzeSync(chapter: chapter, cast: cast);
  }

  ChapterAudioScript analyzeSync({
    required Chapter chapter,
    required AudiobookCast cast,
  }) {
    final text = chapter.content;
    if (text.isEmpty) {
      return ChapterAudioScript(chapterId: chapter.id, spans: const []);
    }

    final spans = <DialogueSpan>[];
    final narratorId = cast.narratorRoleId;
    var cursor = 0;
    final length = text.length;

    void appendNarration(int start, int end) {
      if (end <= start) {
        return;
      }
      if (spans.isNotEmpty &&
          !spans.last.isDialogue &&
          spans.last.endCharOffset == start &&
          spans.last.speakerRoleId == narratorId) {
        final previous = spans.removeLast();
        spans.add(
          DialogueSpan(
            startCharOffset: previous.startCharOffset,
            endCharOffset: end,
            speakerRoleId: narratorId,
            isDialogue: false,
          ),
        );
        return;
      }
      spans.add(
        DialogueSpan(
          startCharOffset: start,
          endCharOffset: end,
          speakerRoleId: narratorId,
          isDialogue: false,
        ),
      );
    }

    while (cursor < length) {
      final quoteStart = _findNextOpeningQuote(text, cursor);
      if (quoteStart == -1) {
        appendNarration(cursor, length);
        break;
      }

      if (quoteStart > cursor) {
        appendNarration(cursor, quoteStart);
      }

      final openCode = text.codeUnitAt(quoteStart);
      final closeCode = _quotePairs[openCode]!;
      final quoteEnd = _findMatchingCloseQuote(text, quoteStart, closeCode);

      if (quoteEnd == -1) {
        // Unclosed quote: treat up to the next paragraph break as narration
        // and continue parsing subsequent paragraphs normally.
        final paragraphBreak = text.indexOf('\n\n', quoteStart + 1);
        final recoveryEnd = paragraphBreak == -1 ? length : paragraphBreak + 2;
        appendNarration(quoteStart, recoveryEnd);
        cursor = recoveryEnd;
        continue;
      }

      final spanEnd = quoteEnd + 1;
      spans.add(
        DialogueSpan(
          startCharOffset: quoteStart,
          endCharOffset: spanEnd,
          speakerRoleId: defaultDialogueRoleId,
          isDialogue: true,
        ),
      );
      cursor = spanEnd;
    }

    return ChapterAudioScript(
      chapterId: chapter.id,
      spans: spans,
      analyzedByAi: false,
    );
  }

  int _findNextOpeningQuote(String text, int start) {
    for (var i = start; i < text.length; i++) {
      if (_quotePairs.containsKey(text.codeUnitAt(i))) {
        return i;
      }
    }
    return -1;
  }

  int _findMatchingCloseQuote(String text, int openIndex, int closeCode) {
    final openCode = text.codeUnitAt(openIndex);
    var depth = 0;
    for (var i = openIndex; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if (code == openCode) {
        depth++;
      } else if (code == closeCode) {
        depth--;
        if (depth == 0) {
          return i;
        }
      } else if (code == 0x0A &&
          i + 1 < text.length &&
          text.codeUnitAt(i + 1) == 0x0A) {
        // Never allow an unclosed quote to cross paragraph boundaries.
        return -1;
      }
    }
    return -1;
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/audio_models.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/services/rule_dialogue_analyzer.dart';

void main() {
  const analyzer = RuleDialogueAnalyzer();
  final cast = AudiobookCast.defaultCast();

  group('RuleDialogueAnalyzer', () {
    test(
      'splits Traditional Chinese 「…」 and Simplified “…” dialogues verbatim',
      () async {
        const chapter = Chapter(
          id: 'ch-1',
          title: '第一章',
          content: '他笑著問：「你從哪裡來？」她答道：“我自江南来。”兩人相視而笑。',
        );

        final script = await analyzer.analyze(chapter: chapter, cast: cast);
        expect(script.analyzedByAi, isFalse);
        expect(script.spans.length, 5);

        expect(script.spans[0].isDialogue, isFalse);
        expect(script.spans[0].speakerRoleId, 'narrator');
        expect(script.spans[0].extractText(chapter.content), '他笑著問：');

        expect(script.spans[1].isDialogue, isTrue);
        expect(script.spans[1].extractText(chapter.content), '「你從哪裡來？」');

        expect(script.spans[2].isDialogue, isFalse);
        expect(script.spans[2].extractText(chapter.content), '她答道：');

        expect(script.spans[3].isDialogue, isTrue);
        expect(script.spans[3].extractText(chapter.content), '“我自江南来。”');

        expect(script.spans[4].isDialogue, isFalse);
        expect(script.spans[4].extractText(chapter.content), '兩人相視而笑。');

        // Extractive Contract invariant: lossless verbatim reconstruction.
        final reconstructed = script.spans
            .map((s) => s.extractText(chapter.content))
            .join();
        expect(reconstructed, chapter.content);
      },
    );

    test(
      'handles unclosed quotes safely without bleeding across paragraphs',
      () async {
        const chapter = Chapter(
          id: 'ch-2',
          title: '第二章',
          content: '他說：「這句忘了關引號\n\n下一段正常敘述。「這句有正常閉合。」',
        );

        final script = await analyzer.analyze(chapter: chapter, cast: cast);
        final reconstructed = script.spans
            .map((s) => s.extractText(chapter.content))
            .join();
        expect(reconstructed, chapter.content);
        expect(script.spans.length, 2);
        expect(script.spans[0].isDialogue, isFalse);
        expect(script.spans[1].isDialogue, isTrue);
        expect(script.spans[1].extractText(chapter.content), '「這句有正常閉合。」');
      },
    );
  });
}

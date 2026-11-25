import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/services/pagination_planner.dart';

class _MaxLengthMeasurer implements TextMeasurer {
  const _MaxLengthMeasurer(this.maxChars);

  final int maxChars;

  @override
  bool fits(String candidate) => candidate.length <= maxChars;
}

void main() {
  group('PaginationPlanner', () {
    test('returns empty list for empty string', () {
      final pages = PaginationPlanner.paginate(
        '',
        measurer: const _MaxLengthMeasurer(100),
      );
      expect(pages, isEmpty);
    });

    test(
      'breaks naturally at Chinese sentence punctuation with closing quotes',
      () {
        const text = '他推開門說道：「今日風雪甚大，切莫遠行。」屋內眾人聽罷皆沉默不語，唯有爐火劈啪作響。';
        // Max 24 chars reaches right after 「今日風雪甚大，切莫遠行。」 (21 chars) + 3 chars.
        final pages = PaginationPlanner.paginate(
          text,
          measurer: const _MaxLengthMeasurer(24),
        );

        expect(pages.length, greaterThanOrEqualTo(2));
        expect(pages.first.text, endsWith('。」'));
        expect(pages.map((p) => p.text).join(), text);
      },
    );

    test('never splits UTF-16 surrogate pairs (emoji and CJK Extension B)', () {
      // '𠀀' (U+20000) and '📖' (U+1F4D6) are each 2 UTF-16 code units.
      const text = '字𠀀📖文𠀀📖';
      final pages = PaginationPlanner.paginate(
        text,
        measurer: const _MaxLengthMeasurer(3),
      );

      expect(pages, isNotEmpty);
      for (final page in pages) {
        // Verify no page begins with a low surrogate or ends with a high surrogate.
        final firstUnit = page.text.codeUnitAt(0);
        final lastUnit = page.text.codeUnitAt(page.text.length - 1);
        expect(firstUnit >= 0xDC00 && firstUnit <= 0xDFFF, isFalse);
        expect(lastUnit >= 0xD800 && lastUnit <= 0xDBFF, isFalse);
      }
      expect(pages.map((p) => p.text).join(), text);
    });

    test(
      'makes forward progress even when viewport is smaller than one char',
      () {
        const text = '📖書天下';
        final pages = PaginationPlanner.paginate(
          text,
          measurer: const _MaxLengthMeasurer(0),
        );

        expect(pages.length, 4);
        expect(pages[0].text, '📖');
        expect(pages.map((p) => p.text).join(), text);
      },
    );

    test('prefers paragraph boundaries over mid-paragraph splits', () {
      const text = '第一段話說到這裡就結束了。\n\n第二段緊接著開始敘述新的情節與人物登場。';
      final pages = PaginationPlanner.paginate(
        text,
        measurer: const _MaxLengthMeasurer(18),
      );

      expect(pages.first.text, '第一段話說到這裡就結束了。\n\n');
      expect(pages[1].text.startsWith('第二段'), isTrue);
    });
  });
}

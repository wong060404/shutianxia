import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/services/web_book_cleaning.dart';

void main() {
  group('WebBookCleaning', () {
    test(
      'strips unmistakable web navigation chrome & promo lines verbatim',
      () {
        const raw = '''
上一章 | 目錄 | 下一章

話說天下大勢，分久必合，合久必分。

請記住本站域名：example.com，最新章節無彈窗免費閱讀！

周末七國分爭，併入於秦。及秦滅之後，楚、漢分爭，又併入於漢。

本章未完，請點擊下一頁

[編輯]
''';

        final cleaned = WebBookCleaning.stripCommonWebNoiseLines(raw);
        expect(cleaned, contains('話說天下大勢，分久必合，合久必分。'));
        expect(cleaned, contains('周末七國分爭，併入於秦。'));
        expect(cleaned, isNot(contains('請記住本站域名')));
        expect(cleaned, isNot(contains('上一章 | 目錄 | 下一章')));
        expect(cleaned, isNot(contains('本章未完')));
        expect(cleaned, isNot(contains('[編輯]')));
      },
    );

    test('never strips long genuine prose even if containing common words', () {
      final longProse =
          '${'這是一段超過一百五十字的長篇文學敘事，記述江南古鎮冬日初雪的微涼氣息與行人腳步。' * 4}即使段落裡出現收藏本站或目錄字樣也不得誤刪。';
      final cleaned = WebBookCleaning.stripCommonWebNoiseLines(longProse);
      expect(cleaned, longProse);
    });

    test(
      'applyExtractiveDropIndices removes flagged ad paragraphs verbatim',
      () {
        final paragraphs = [
          '本書由某某文學網免費提供，歡迎書友收藏！',
          '第一回 宴桃園豪傑三結義',
          '話說天下大勢，分久必合，合久必分。',
          '且說漢末靈帝中平元年，黃巾軍起。',
          '劉備、關羽、張飛三人於桃園結義。',
          '手機用戶請訪問 m.example.net 繼續閱讀。',
        ];

        final cleaned = WebBookCleaning.applyExtractiveDropIndices(
          paragraphs,
          const {0, 5, 99, -1},
        );
        expect(cleaned, isNot(contains('某某文學網')));
        expect(cleaned, isNot(contains('手機用戶請訪問')));
        expect(cleaned, contains('第一回 宴桃園豪傑三結義'));
        expect(cleaned, contains('話說天下大勢，分久必合，合久必分。'));
        expect(cleaned, contains('劉備、關羽、張飛三人於桃園結義。'));
      },
    );

    test('safety cap refuses overly aggressive AI dropIndices (> 45%)', () {
      final paragraphs = ['段落一：真實正文。', '段落二：真實正文。', '段落三：真實正文。', '段落四：真實正文。'];

      // Dropping 2 of 4 is 50% > 45% -> refused, keeps all paragraphs intact.
      final guarded = WebBookCleaning.applyExtractiveDropIndices(
        paragraphs,
        const {0, 1},
      );
      expect(guarded, paragraphs.join('\n\n'));
    });
  });
}

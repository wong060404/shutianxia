import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/services/chapterizer.dart';

void main() {
  group('Chapterizer', () {
    test(
      'splits Traditional and Simplified Chinese chapter headings with preface',
      () {
        const sample = '''
這是一段寫在正式章節之前的作者自序。

第一回 宴桃園豪傑三結義
話說天下大勢，分久必合，合久必分。

第2章 斩黄巾英雄首立功
且说董卓字仲颖，陇西临洮人也。

尾聲
滾滾長江東逝水。
''';

        final chapters = Chapterizer.split(sample);
        expect(chapters.length, 4);
        expect(chapters[0].title, '序言');
        expect(chapters[0].content, contains('作者自序'));
        expect(chapters[1].title, '第一回 宴桃園豪傑三結義');
        expect(chapters[2].title, '第2章 斩黄巾英雄首立功');
        expect(chapters[3].title, '尾聲');
      },
    );

    test('ignores quoted dialogue lines that look like headings', () {
      const sample = '''
第一章 啟程
主角笑著說：
「第二章才剛開始呢。」

第二章 旅途
他踏上了前往京城的路。
''';

      final chapters = Chapterizer.split(sample);
      expect(chapters.length, 2);
      expect(chapters[0].title, '第一章 啟程');
      expect(chapters[0].content, contains('「第二章才剛開始呢。」'));
      expect(chapters[1].title, '第二章 旅途');
    });

    test('falls back to paragraph chunks when fewer than 2 headings exist', () {
      final p1 = '甲' * 120;
      final p2 = '乙' * 120;
      final p3 = '丙' * 120;
      final chapters = Chapterizer.split('$p1\n\n$p2\n\n$p3', chunkSize: 200);

      expect(chapters.length, 3);
      expect(chapters[0].title, '第 1 部分');
      expect(chapters[1].title, '第 2 部分');
      expect(chapters[2].title, '第 3 部分');
    });

    test('splits classic English headings and rejects blank text', () {
      const english = '''
Chapter I
It is a truth universally acknowledged.

Chapter II
Mr. Bennet was among the earliest.
''';
      final chapters = Chapterizer.split(english);
      expect(chapters.length, 2);
      expect(chapters[0].title, 'Chapter I');
      expect(chapters[1].title, 'Chapter II');

      expect(() => Chapterizer.split('   \n\n  '), throwsFormatException);
    });
  });
}

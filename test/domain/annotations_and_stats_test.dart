import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/annotation.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/models/reading_stats.dart';

void main() {
  group('Annotations & Markdown export', () {
    test('Bookmark, BookNote, and BookAnnotations round-trip JSON cleanly', () {
      final now = DateTime.utc(2026, 11, 28, 10, 0);
      final bm = Bookmark(
        id: 'bm-1',
        bookId: 'book-1',
        chapterIndex: 1,
        charOffset: 42,
        chapterTitle: '第二回 張翼德怒鞭督郵',
        excerpt: '話說天下大勢，分久必合，合久必分。',
        createdAt: now,
      );
      final note = BookNote(
        id: 'note-1',
        bookId: 'book-1',
        chapterIndex: 0,
        startOffset: 0,
        endOffset: 16,
        chapterTitle: '第一回 宴桃園豪傑三結義',
        quote: '話說天下大勢，分久必合，合久必分。',
        note: '全書總綱，氣象萬千。',
        color: HighlightColor.celadon,
        createdAt: now,
        updatedAt: now,
      );
      final bundle = BookAnnotations(
        bookId: 'book-1',
        bookmarks: [bm],
        notes: [note],
      );

      final restored = BookAnnotations.fromJson(bundle.toJson());
      expect(restored.bookId, 'book-1');
      expect(restored.bookmarks.length, 1);
      expect(restored.bookmarks.first.charOffset, 42);
      expect(restored.notes.length, 1);
      expect(restored.notes.first.color, HighlightColor.celadon);
      expect(restored.notes.first.note, '全書總綱，氣象萬千。');

      final book = Book(
        id: 'book-1',
        title: '三國演義',
        author: '羅貫中',
        language: 'zh-Hant',
        license: LicenseClass.publicDomain,
        source: BookSource.wikisource,
        sourceName: '維基文庫',
        contentHash: 'hash-1',
        importedAt: now,
        chapters: const [
          Chapter(
            id: 'ch-1',
            title: '第一回 宴桃園豪傑三結義',
            content: '話說天下大勢，分久必合，合久必分。',
          ),
        ],
      );

      final mdHant = restored.exportAsMarkdown(book, preferTraditional: true);
      expect(mdHant, contains('# 《三國演義》'));
      expect(mdHant, contains('## 畫線摘錄與筆記'));
      expect(mdHant, contains('> 話說天下大勢，分久必合，合久必分。'));
      expect(mdHant, contains('筆記：全書總綱，氣象萬千。'));
      expect(mdHant, contains('## 書籤'));

      final mdHans = restored.exportAsMarkdown(book, preferTraditional: false);
      expect(mdHans, contains('## 划线摘录与笔记'));
      expect(mdHans, contains('笔记：全書總綱，氣象萬千。'));
      expect(mdHans, contains('## 书签'));
    });
  });

  group('ReadingStats', () {
    test(
      'tracks daily minutes, goal progress, and consecutive reading streaks',
      () {
        final day1 = DateTime(2026, 11, 26, 20, 0);
        final day2 = DateTime(2026, 11, 27, 21, 0);
        final day3 = DateTime(2026, 11, 28, 9, 0);

        var stats = ReadingStats.empty;
        expect(stats.currentStreakDays(day3), 0);

        stats = stats.recordSeconds(day1, 600); // 10 min
        stats = stats.recordSeconds(day2, 900); // 15 min
        // Still counts 2-day streak before reading on day3.
        expect(stats.currentStreakDays(day3), 2);
        expect(stats.todayMinutes(day3), 0);

        stats = stats.recordSeconds(
          day3,
          1200,
        ); // 20 min -> reaches 20-min goal!
        expect(stats.currentStreakDays(day3), 3);
        expect(stats.todayMinutes(day3), 20);
        expect(stats.todayGoalProgress(day3), 1.0);
        expect(stats.totalMinutes, 45);

        // JSON round-trip preserves daily buckets and goal.
        final restored = ReadingStats.fromJson(stats.toJson());
        expect(restored.currentStreakDays(day3), 3);
        expect(restored.totalMinutes, 45);

        // Skipping a day resets streak cleanly.
        final day5 = DateTime(2026, 11, 30, 10, 0);
        expect(restored.currentStreakDays(day5), 0);
      },
    );
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/services/book_search_engine.dart';

void main() {
  final sampleBook = Book(
    id: 'b-search',
    title: '三國演義節選',
    author: '羅貫中',
    language: 'zh-Hant',
    license: LicenseClass.publicDomain,
    source: BookSource.wikisource,
    sourceName: '維基文庫',
    contentHash: 'hash-search',
    importedAt: DateTime.utc(2026, 11, 28),
    chapters: const [
      Chapter(
        id: 'ch-1',
        title: '第一回 桃園結義',
        content: '劉備與關羽、張飛於桃園結義。諸葛亮尚未出山，但劉備志存高遠。',
      ),
      Chapter(
        id: 'ch-2',
        title: '第三十八回 定三分隆中決策',
        content: '三顧茅廬之後，諸葛亮展開西川地圖，論天下大勢。',
      ),
    ],
  );

  group('BookSearchEngine', () {
    test('finds matches across chapters with exact offsets and highlighted snippet ranges', () {
      final matches = BookSearchEngine.search(sampleBook, '諸葛亮');
      expect(matches.length, 2);

      expect(matches[0].chapterIndex, 0);
      expect(matches[0].chapterTitle, '第一回 桃園結義');
      expect(
        sampleBook.chapters[0].content.substring(
          matches[0].charOffset,
          matches[0].charOffset + matches[0].matchLength,
        ),
        '諸葛亮',
      );
      expect(
        matches[0].snippet.substring(
          matches[0].matchStartInSnippet,
          matches[0].matchEndInSnippet,
        ),
        '諸葛亮',
      );

      expect(matches[1].chapterIndex, 1);
      expect(matches[1].chapterTitle, '第三十八回 定三分隆中決策');
      expect(
        matches[1].snippet.substring(
          matches[1].matchStartInSnippet,
          matches[1].matchEndInSnippet,
        ),
        '諸葛亮',
      );
    });

    test(
      'handles empty query, missing matches, and maxResults cap cleanly',
      () {
        expect(BookSearchEngine.search(sampleBook, '   '), isEmpty);
        expect(BookSearchEngine.search(sampleBook, '孫悟空'), isEmpty);

        final capped = BookSearchEngine.search(sampleBook, '劉備', maxResults: 1);
        expect(capped.length, 1);
      },
    );
  });
}

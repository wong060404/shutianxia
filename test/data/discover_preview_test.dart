import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shutianxia/data/booksource/book_source_client.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/library_store.dart';
import 'package:shutianxia/data/local/progress_store.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/web_book_extractor.dart';
import 'package:shutianxia/data/remote/wikisource_client.dart';
import 'package:shutianxia/domain/booksource/book_source_model.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';
import 'package:shutianxia/state/library_controller.dart';

void main() {
  group('Pre-import CatalogBookPreview fetchers', () {
    test('BookSourceClient.fetchBookPreview extracts full metadata & chapter list without downloading chapter bodies', () async {
      final requestedPaths = <String>[];
      final mockHttp = MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path == '/book/88.html') {
          const html = '''
              <html>
                <body>
                  <h1 class="book-title">凡人修仙傳</h1>
                  <div class="book-author">忘語</div>
                  <div class="book-kind">仙俠修真</div>
                  <div class="book-words">770萬字</div>
                  <div class="book-latest">第2446章 飛升仙界</div>
                  <div class="book-intro">一個普通山村窮小子，偶然之下跨入江湖小門派。</div>
                  <ul class="toc-list">
                    <li><a href="/ch/1.html">第一章 山邊小村</a></li>
                    <li><a href="/ch/2.html">第二章 青牛鎮</a></li>
                    <li><a href="/ch/3.html">第三章 七玄門</a></li>
                  </ul>
                </body>
              </html>
            ''';
          return http.Response.bytes(
            utf8.encode(html),
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        fail('Should not fetch chapter body during preview: ${request.url}');
      });

      final client = BookSourceClient(httpClient: mockHttp);
      final source = LegadoBookSource.fromJson({
        'bookSourceName': '測試書屋',
        'bookSourceUrl': 'https://novel.example.com',
        'searchUrl': '/search?q={{key}}',
        'ruleSearch': {'bookList': 'li', 'name': 'a@text', 'bookUrl': 'a@href'},
        'ruleBookInfo': {
          'name': 'h1.book-title@text',
          'author': '.book-author@text',
          'kind': '.book-kind@text',
          'wordCount': '.book-words@text',
          'lastChapter': '.book-latest@text',
          'intro': '.book-intro@text',
        },
        'ruleToc': {
          'chapterList': '.toc-list li a',
          'chapterName': 'text',
          'chapterUrl': 'href',
        },
        'ruleContent': {'content': '#content@html'},
      });

      final preview = await client.fetchBookPreview(
        source: source,
        bookUrl: 'https://novel.example.com/book/88.html',
        fallbackTitle: '凡人修仙傳',
      );

      expect(requestedPaths, ['/book/88.html']);
      expect(preview.title, '凡人修仙傳');
      expect(preview.author, '忘語');
      expect(preview.kind, '仙俠修真');
      expect(preview.wordCount, '770萬字');
      expect(preview.lastChapter, '第2446章 飛升仙界');
      expect(preview.description, contains('普通山村窮小子'));
      expect(preview.chapters.map((c) => c.title).toList(), [
        '第一章 山邊小村',
        '第二章 青牛鎮',
        '第三章 七玄門',
      ]);
    });

    test('WikisourceCatalogClient.fetchBookPreview lists chapter subpages without fetching chapter bodies', () async {
      final calls = <String>[];
      final mockHttp = MockClient((request) async {
        final action = request.url.queryParameters['action'];
        final list = request.url.queryParameters['list'];
        calls.add('$action:${list ?? request.url.queryParameters['page']}');
        if (list == 'allpages') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'query': {
                  'allpages': [
                    {'title': '三國演義/第002回 張翼德怒鞭督郵'},
                    {'title': '三國演義/第001回 宴桃園豪傑三結義'},
                    {'title': '三國演義/第010回 勤王室馬騰舉義'},
                  ],
                },
              }),
            ),
            200,
          );
        }
        fail('Unexpected Wikisource request: ${request.url}');
      });

      final client = WikisourceCatalogClient(client: mockHttp);
      const book = CatalogBook(
        catalogId: 'wikisource',
        externalId: '三國演義',
        title: '三國演義',
        authors: ['羅貫中'],
        languages: ['zh-Hant'],
        copyright: false,
        webUrl: 'https://zh.wikisource.org/wiki/%E4%B8%89%E5%9C%8B%E6%BC%94%E7%BE%A9',
        description: '中國古典四大名著之一。',
        sourceUrl: 'https://zh.wikisource.org/wiki/%E4%B8%89%E5%9C%8B%E6%BC%94%E7%BE%A9',
        sourceName: '維基文庫',
      );

      final preview = await client.fetchBookPreview(book);

      expect(calls, ['query:allpages']);
      expect(preview.title, '三國演義');
      expect(preview.author, '羅貫中');
      expect(preview.chapters.map((c) => c.title).toList(), [
        '第001回 宴桃園豪傑三結義',
        '第002回 張翼德怒鞭督郵',
        '第010回 勤王室馬騰舉義',
      ]);
    });

    test('WebBookExtractor.fetchPreview extracts HTML chapter titles in one request and skips binary EPUB download', () async {
      var requestCount = 0;
      final mockHttp = MockClient((request) async {
        requestCount++;
        const html = '''
            <html>
              <head><title>山海經注 - 典藏古籍</title></head>
              <body>
                <article>
                  <p>山海經為先秦重要古籍，記載山川地理與神話傳說。</p>
                  <a href="/book/ch1.html">第一章 南山經</a>
                  <a href="/book/ch2.html">第二章 西山經</a>
                  <a href="/book/ch3.html">第三章 北山經</a>
                </article>
              </body>
            </html>
          ''';
        return http.Response.bytes(
          utf8.encode(html),
          200,
          headers: {'content-type': 'text/html; charset=utf-8'},
        );
      });

      final extractor = WebBookExtractor(client: mockHttp);

      final htmlPreview = await extractor.fetchPreview(
        'https://classics.example.org/book/index.html',
        fallbackTitle: '山海經注',
        fallbackAuthor: '郭璞',
      );
      expect(requestCount, 1);
      expect(htmlPreview.title, '山海經注');
      expect(htmlPreview.author, '郭璞');
      expect(htmlPreview.chapters.map((c) => c.title).toList(), [
        '第一章 南山經',
        '第二章 西山經',
        '第三章 北山經',
      ]);

      // Direct .epub link must NOT trigger any HTTP download for preview.
      final epubPreview = await extractor.fetchPreview(
        'https://classics.example.org/files/sample_book.epub',
        fallbackTitle: '古文選集',
        fallbackAuthor: '佚名',
      );
      expect(requestCount, 1);
      expect(epubPreview.chapters, isEmpty);
      expect(epubPreview.formatsSummary, contains('EPUB'));
      expect(epubPreview.note, isNotNull);
    });

    test('LibraryController.fetchCandidatePreview returns rich archive preview for Gutenberg books', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'shutianxia_preview_',
      );
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final paths = StoragePaths.forTesting(tempDir);
      final library = LibraryController(
        libraryStore: LibraryStore(
          paths: paths,
          backupControl: const NoOpBackupExclusionControl(),
        ),
        progressStore: ProgressStore(paths: paths),
        catalogRegistry: CatalogRegistry([
          WikisourceCatalogClient(
            client: MockClient((_) async => http.Response('{}', 200)),
          ),
        ]),
      );
      await library.initialize();
      addTearDown(library.dispose);

      const gutenbergBook = CatalogBook(
        catalogId: 'gutenberg',
        externalId: '23962',
        title: '紅樓夢',
        authors: ['曹雪芹'],
        languages: ['zh'],
        copyright: false,
        epubUrl: 'https://www.gutenberg.org/ebooks/23962.epub3.images',
        textUrl: 'https://www.gutenberg.org/ebooks/23962.txt.utf-8',
        description: '古典文學巨著。',
        sourceUrl: 'https://www.gutenberg.org/ebooks/23962',
        sourceName: 'Project Gutenberg',
      );

      final preview = await library.fetchCandidatePreview(
        candidate: gutenbergBook,
      );
      expect(preview.title, '紅樓夢');
      expect(preview.author, '曹雪芹');
      expect(preview.formatsSummary, contains('EPUB'));
      expect(preview.formatsSummary, contains('TXT'));
      expect(preview.note, isNotNull);
    });
  });

  group('Unlimited chapter import & transient retry regressions', () {
    test('BookSourceClient.fetchBook imports >200 chapters across >8 TOC pages and retries transient chapter failures', () async {
      const totalPages = 12;
      const perPage =
          25; // 300 chapters total (> old 200 cap & > old 8 TOC pages).
      final chapterAttempts = <int, int>{};

      final mockHttp = MockClient((request) async {
        final path = request.url.path;
        if (path == '/book/long.html' || path.startsWith('/toc/')) {
          final pageIndex = path == '/book/long.html'
              ? 1
              : int.parse(path.replaceAll(RegExp(r'[^0-9]'), ''));
          final start = (pageIndex - 1) * perPage + 1;
          final end = pageIndex * perPage;
          final buffer = StringBuffer('<html><body><h1>超長篇修仙錄</h1><ul>');
          for (var i = start; i <= end; i++) {
            buffer.write('<li><a href="/ch/$i.html">第$i章 修仙之路</a></li>');
          }
          buffer.write('</ul>');
          if (pageIndex < totalPages) {
            buffer.write(
              '<a class="next" href="/toc/${pageIndex + 1}.html">下一頁</a>',
            );
          }
          buffer.write('</body></html>');
          return http.Response.bytes(
            utf8.encode(buffer.toString()),
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }

        if (path.startsWith('/ch/')) {
          final idx = int.parse(path.replaceAll(RegExp(r'[^0-9]'), ''));
          final attempt = (chapterAttempts[idx] ?? 0) + 1;
          chapterAttempts[idx] = attempt;
          // Simulate transient HTTP 502 on first attempt for chapter 50 & 188.
          if ((idx == 50 || idx == 188) && attempt == 1) {
            return http.Response('Bad Gateway', 502);
          }
          return http.Response.bytes(
            utf8.encode(
              '<html><body><div id="content">這是第$idx章的完整正文內容，用於驗證不會在兩百章截斷。</div></body></html>',
            ),
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }

        return http.Response('Not found', 404);
      });

      final client = BookSourceClient(httpClient: mockHttp);
      final source = LegadoBookSource.fromJson({
        'bookSourceName': '超長測試書源',
        'bookSourceUrl': 'https://long.example.com',
        'searchUrl': '/search?q={{key}}',
        'ruleSearch': {'bookList': 'li', 'name': 'a@text', 'bookUrl': 'a@href'},
        'ruleBookInfo': {'name': 'h1@text'},
        'ruleToc': {
          'chapterList': 'ul li a',
          'chapterName': 'text',
          'chapterUrl': 'href',
          'nextTocUrl': 'a.next@href',
        },
        'ruleContent': {'content': '#content@html'},
      });

      final book = await client.fetchBook(
        source: source,
        bookUrl: 'https://long.example.com/book/long.html',
        fallbackTitle: '超長篇修仙錄',
      );

      expect(book.chapters.length, totalPages * perPage);
      expect(book.chapters.first.title, '第1章 修仙之路');
      expect(book.chapters.last.title, '第300章 修仙之路');
      expect(chapterAttempts[50], 2);
      expect(chapterAttempts[188], 2);
    });

    test('WikisourceCatalogClient follows apcontinue pagination and imports >180 subpages without truncation', () async {
      final mockHttp = MockClient((request) async {
        final list = request.url.queryParameters['list'];
        if (list == 'allpages') {
          final cont = request.url.queryParameters['apcontinue'];
          if (cont == null) {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'query': {
                    'allpages': [
                      for (var i = 1; i <= 120; i++) {'title': '資治通鑑/卷$i'},
                    ],
                  },
                  'continue': {'apcontinue': 'page_2'},
                }),
              ),
              200,
            );
          }
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'query': {
                  'allpages': [
                    for (var i = 121; i <= 220; i++) {'title': '資治通鑑/卷$i'},
                  ],
                },
              }),
            ),
            200,
          );
        }

        if (request.url.queryParameters['action'] == 'parse') {
          final page = request.url.queryParameters['page'] ?? '';
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'parse': {
                  'title': page,
                  'displaytitle': page,
                  'text':
                      '<article><p>$page 的完整古典史書正文段落，長度超過二十個字以確保正常收錄。</p></article>',
                },
              }),
            ),
            200,
          );
        }

        return http.Response('Not found', 404);
      });

      final client = WikisourceCatalogClient(client: mockHttp);
      const book = CatalogBook(
        catalogId: 'wikisource',
        externalId: '資治通鑑',
        title: '資治通鑑',
        authors: ['司馬光'],
        languages: ['zh-Hant'],
        copyright: false,
        webUrl: 'https://zh.wikisource.org/wiki/%E8%B3%87%E6%B2%BB%E9%80%9A%E9%91%91',
        sourceUrl: 'https://zh.wikisource.org/wiki/%E8%B3%87%E6%B2%BB%E9%80%9A%E9%91%91',
        sourceName: '維基文庫',
      );

      final preview = await client.fetchBookPreview(book);
      expect(preview.chapters.length, 220);

      final parsed = await client.fetchParsedBook(
        book,
        politeDelay: Duration.zero,
      );
      expect(parsed.chapters.length, 220);
      expect(parsed.chapters.last.title, '卷220');
    });

    test('WebBookExtractor.extractFromUrl extracts >120 chapters without artificial 80/120 cap', () async {
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/toc/index.html') {
          final buffer = StringBuffer(
            '<html><head><title>長篇公開典籍</title></head><body>',
          );
          for (var i = 1; i <= 140; i++) {
            buffer.write('<a href="/toc/ch$i.html">第$i章 篇章標題</a>');
          }
          buffer.write('</body></html>');
          return http.Response.bytes(
            utf8.encode(buffer.toString()),
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        if (request.url.path.startsWith('/toc/ch')) {
          final idx = request.url.path.replaceAll(RegExp(r'[^0-9]'), '');
          return http.Response.bytes(
            utf8.encode(
              '<html><body><article><p>這是公開網頁第$idx章的完整純文字正文內容，確保超過二十個字。</p></article></body></html>',
            ),
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });

      final extractor = WebBookExtractor(client: mockHttp);
      final parsed = await extractor.extractFromUrl(
        'https://open.example.org/toc/index.html',
        politeDelay: Duration.zero,
      );

      expect(parsed.chapters.length, 140);
      expect(parsed.chapters.last.title, '第140章 篇章標題');
    });
  });
}

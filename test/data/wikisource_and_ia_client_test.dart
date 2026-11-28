import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shutianxia/data/remote/internet_archive_client.dart';
import 'package:shutianxia/data/remote/wikisource_client.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';

void main() {
  group('WikisourceCatalogClient', () {
    test(
      'collapses subpages into root work titles and preserves snippets',
      () async {
        final mockHttp = MockClient((request) async {
          expect(request.url.queryParameters['list'], 'search');
          expect(request.url.queryParameters['variant'], 'zh-hant');
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'query': {
                  'search': [
                    {
                      'title': '三國演義/第001回',
                      'snippet': '<span class="searchmatch">三國</span>演義開篇桃園三結義',
                    },
                    {'title': '三國演義/第002回', 'snippet': '張翼德怒鞭督郵'},
                    {'title': '三國志', 'snippet': '晉代陳壽撰紀傳體史書'},
                  ],
                },
                'continue': {'sroffset': 25},
              }),
            ),
            200,
          );
        });

        final client = WikisourceCatalogClient(client: mockHttp);
        final result = await client.search(
          query: '三國',
          languageCode: 'zh-Hant',
        );

        expect(result.items.length, 2);
        expect(result.items[0].title, '三國演義');
        expect(result.items[0].copyright, isFalse);
        expect(result.items[0].description, contains('桃園三結義'));
        expect(result.items[1].title, '三國志');
        expect(result.hasMore, isTrue);
        expect(result.nextCursor, '25');
      },
    );

    test(
      'naturally sorts subpages and assembles multi-chapter ParsedBook',
      () async {
        final progressLog = <String>[];
        final mockHttp = MockClient((request) async {
          final action = request.url.queryParameters['action'];
          if (action == 'query' &&
              request.url.queryParameters['list'] == 'allpages') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'query': {
                    'allpages': [
                      {'title': '三國演義/第十回'},
                      {'title': '三國演義/第二回'},
                      {'title': '三國演義/第一回'},
                    ],
                  },
                }),
              ),
              200,
            );
          }

          if (action == 'parse') {
            final page = request.url.queryParameters['page']!;
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'parse': {
                    'title': page,
                    'displaytitle': page,
                    'text':
                        '<div class="mw-parser-output">'
                        '<div class="ws-noexport">本作品在全世界都屬於公有領域</div>'
                        '<p>這是「$page」的完整正文內容，話說天下大勢，分久必合，合久必分。</p>'
                        '</div>',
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
          externalId: '三國演義',
          title: '三國演義',
          authors: ['羅貫中'],
          languages: ['zh-Hant'],
          copyright: false,
          webUrl: 'https://zh.wikisource.org/wiki/%E4%B8%89%E5%9C%8B%E6%BC%94%E7%BE%A9',
          sourceUrl: 'https://zh.wikisource.org/wiki/%E4%B8%89%E5%9C%8B%E6%BC%94%E7%BE%A9',
          sourceName: '維基文庫',
        );

        final parsed = await client.fetchParsedBook(
          book,
          politeDelay: Duration.zero,
          onProgress: (done, total) => progressLog.add('$done/$total'),
        );

        expect(parsed.chapters.length, 3);
        // Naturally ordered: 第一回 -> 第二回 -> 第十回!
        expect(parsed.chapters[0].title, '第一回');
        expect(parsed.chapters[1].title, '第二回');
        expect(parsed.chapters[2].title, '第十回');
        expect(parsed.chapters[0].content, isNot(contains('公有領域')));
        expect(parsed.chapters[0].content, contains('話說天下大勢'));
        expect(parsed.licenseNotice, contains('維基文庫'));
        expect(progressLog, ['1/3', '2/3', '3/3']);
      },
    );
  });

  group('InternetArchiveCatalogClient', () {
    test('strictly preserves public-domain tri-state flag and resolves non-DRM files', () async {
      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/advancedsearch.php')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'response': {
                  'numFound': 2,
                  'docs': [
                    {
                      'identifier': 'shiji-1910',
                      'title': '史記（公版古籍）',
                      'creator': '司馬遷',
                      'language': 'chi',
                      'year': '1910',
                      'licenseurl':
                          'https://creativecommons.org/publicdomain/mark/1.0/',
                    },
                    {
                      'identifier': 'modern-2015',
                      'title': '現代版權未明書',
                      'creator': '未知作者',
                      'language': 'chi',
                      'year': '2015',
                    },
                  ],
                },
              }),
            ),
            200,
          );
        }

        if (request.url.path.endsWith('/metadata/shiji-1910/files')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'result': [
                  {'name': 'shiji_encrypted.epub', 'format': 'Encrypted EPUB'},
                  {'name': 'shiji_clean.epub', 'format': 'EPUB'},
                  {'name': 'shiji_djvu.txt', 'format': 'DjVuTXT'},
                ],
              }),
            ),
            200,
          );
        }

        return http.Response('Not found', 404);
      });

      final client = InternetArchiveCatalogClient(client: mockHttp);
      final res = await client.search(query: '史記', languageCode: 'zh');

      expect(res.items.length, 2);
      expect(res.items[0].copyright, isFalse);
      expect(res.items[1].copyright, isNull);

      final links = await client.resolveDownloadUrls('shiji-1910');
      expect(
        links.epubUrl,
        'https://archive.org/download/shiji-1910/shiji_clean.epub',
      );
      expect(
        links.textUrl,
        'https://archive.org/download/shiji-1910/shiji_djvu.txt',
      );
    });
  });
}

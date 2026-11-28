import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/gutendex_client.dart';
import 'package:shutianxia/domain/services/catalog_client.dart';
import 'package:shutianxia/domain/services/license_gate.dart';

void main() {
  group('GutendexClient', () {
    test('parses search results, preserves tri-state copyright, and sends User-Agent', () async {
      String? capturedUserAgent;
      Uri? capturedUri;

      final mockClient = MockClient((request) async {
        capturedUserAgent = request.headers['User-Agent'];
        capturedUri = request.url;
        final payload = {
          'count': 3,
          'next': 'https://gutendex.com/books?page=2&languages=zh&search=%E4%B8%89%E5%9C%8B',
          'results': [
            {
              'id': 23950,
              'title': '三國演義',
              'authors': [
                {'name': '羅貫中'},
              ],
              'languages': ['zh'],
              'copyright': false,
              'formats': {
                'application/epub+zip':
                    'http://www.gutenberg.org/ebooks/23950.epub.noimages',
                'text/plain; charset=utf-8':
                    'https://www.gutenberg.org/files/23950/23950-0.txt',
              },
            },
            {
              'id': 99991,
              'title': '受版權保護特例書籍',
              'authors': [],
              'languages': ['zh'],
              'copyright': true,
              'formats': {
                'text/plain; charset=utf-8':
                    'https://www.gutenberg.org/files/99991.txt',
              },
            },
            {
              'id': 99992,
              'title': '版權狀態未標註書籍',
              'authors': [],
              'languages': ['zh'],
              'copyright': null,
              'formats': {},
            },
          ],
        };
        return http.Response.bytes(
          utf8.encode(jsonEncode(payload)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final client = GutendexClient(client: mockClient);
      final registry = CatalogRegistry([client]);
      expect(registry.byId('gutenberg'), same(client));

      final result = await client.search(query: '三國', languageCode: 'zh_Hant');
      expect(capturedUserAgent, contains('ShuTianXia'));
      expect(capturedUri?.queryParameters['languages'], 'zh');
      expect(result.hasMore, isTrue);
      expect(result.items.length, 3);

      // Verify HTTPS upgrade on legacy http:// Gutenberg format URL.
      expect(
        result.items[0].epubUrl,
        'https://www.gutenberg.org/ebooks/23950.epub.noimages',
      );
      expect(result.items[0].copyright, isFalse);
      expect(result.items[1].copyright, isTrue);
      expect(result.items[2].copyright, isNull);

      // Verify integration with deterministic LicenseGate.
      const gate = LicenseGate();
      expect(
        gate.evaluateCatalogBook(result.items[0]).canImportFullText,
        isTrue,
      );
      expect(
        gate.evaluateCatalogBook(result.items[1]).canImportFullText,
        isFalse,
      );
      expect(
        gate.evaluateCatalogBook(result.items[2]).canImportFullText,
        isFalse,
      );
    });

    test(
      'enforces streaming download byte ceiling and HTTPS-only policy',
      () async {
        final oversizedClient = MockClient.streaming((
          request,
          bodyStream,
        ) async {
          return http.StreamedResponse(
            Stream<List<int>>.fromIterable([Uint8List(60), Uint8List(60)]),
            200,
          );
        });

        final client = GutendexClient(client: oversizedClient);
        expect(
          () => client.downloadBytes(
            'https://www.gutenberg.org/files/23950/23950-0.txt',
            maxBytes: 100,
          ),
          throwsA(isA<CatalogException>()),
        );

        expect(
          () => client.downloadBytes('http://evil.example.com/book.txt'),
          throwsA(isA<CatalogException>()),
        );
      },
    );

    test('surfaces HTTP error codes via CatalogException', () async {
      final rateLimited = MockClient(
        (_) async => http.Response('Too Many', 429),
      );
      final client = GutendexClient(client: rateLimited);

      expect(
        () => client.search(query: '紅樓夢'),
        throwsA(
          isA<CatalogException>().having(
            (e) => e.statusCode,
            'statusCode',
            429,
          ),
        ),
      );
    });

    test('retries transient HTTP 503 once and succeeds on retry', () async {
      var attempts = 0;
      final flakyClient = MockClient((request) async {
        attempts++;
        if (attempts == 1) {
          return http.Response('Service Unavailable', 503);
        }
        return http.Response.bytes(utf8.encode('第一章 恢復成功'), 200);
      });

      final client = GutendexClient(
        client: flakyClient,
        retryDelay: Duration.zero,
      );
      final bytes = await client.downloadBytes(
        'https://www.gutenberg.org/ebooks/23962.txt.utf-8',
      );
      expect(attempts, 2);
      expect(utf8.decode(bytes), '第一章 恢復成功');
    });

    test('fails over across official Gutenberg mirrors when www.gutenberg.org returns HTTP 503 and skips remaining URLs on overloaded host', () async {
      final visitedUrls = <String>[];
      final mirrorClient = MockClient((request) async {
        visitedUrls.add(request.url.toString());
        if (request.url.host == 'www.gutenberg.org') {
          return http.Response('Backend fetch failed', 503);
        }
        if (request.url.host == 'gutenberg.pglaf.org' &&
            request.url.path.endsWith('pg23962-images-3.epub')) {
          return http.Response('Not found', 404);
        }
        if (request.url.host == 'gutenberg.pglaf.org' &&
            request.url.path.endsWith('pg23962.epub')) {
          return http.Response.bytes(
            Uint8List.fromList([0x50, 0x4B, 0x03, 0x04]),
            200,
            headers: {'content-type': 'application/epub+zip'},
          );
        }
        return http.Response('Not found', 404);
      });

      final client = GutendexClient(
        client: mirrorClient,
        retryDelay: Duration.zero,
      );
      final book = GutendexClient.parseBookJson({
        'id': 23962,
        'title': '西遊記',
        'authors': [
          {'name': 'Wu, Cheng\'en'},
        ],
        'languages': ['zh'],
        'copyright': false,
        'formats': {
          'application/epub+zip':
              'https://www.gutenberg.org/ebooks/23962.epub3.images',
          'text/plain; charset=utf-8':
              'https://www.gutenberg.org/ebooks/23962.txt.utf-8',
        },
      })!;

      final epubCandidates = GutendexClient.candidateEpubUrlsFor(book);
      final textCandidates = GutendexClient.candidateTextUrlsFor(book);
      expect(
        epubCandidates,
        contains('https://gutenberg.pglaf.org/cache/epub/23962/pg23962.epub'),
      );
      expect(
        textCandidates,
        contains('https://gutenberg.pglaf.org/2/3/9/6/23962/23962-0.txt'),
      );

      final failedHosts = <String>{};
      final result = await client.downloadFirstAvailable(
        epubCandidates,
        failedHosts: failedHosts,
      );

      expect(
        result.url,
        'https://gutenberg.pglaf.org/cache/epub/23962/pg23962.epub',
      );
      expect(failedHosts, contains('www.gutenberg.org'));
      // Primary dynamic URL retried once (2), static cache probed once (1),
      // then www.gutenberg.org was circuit-broken before pg23962.epub!
      expect(
        visitedUrls,
        isNot(
          contains('https://www.gutenberg.org/cache/epub/23962/pg23962.epub'),
        ),
      );
    });

    test('rejects HTTP 200 HTML maintenance page on EPUB endpoint and falls back to official mirror', () async {
      final htmlMaintenanceClient = MockClient((request) async {
        if (request.url.host == 'www.gutenberg.org') {
          return http.Response(
            '<html><body>Project Gutenberg temporarily unavailable</body></html>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        if (request.url.host == 'gutenberg.pglaf.org') {
          return http.Response.bytes(
            Uint8List.fromList([0x50, 0x4B, 0x03, 0x04]),
            200,
            headers: {'content-type': 'application/epub+zip'},
          );
        }
        return http.Response('Not found', 404);
      });

      final client = GutendexClient(
        client: htmlMaintenanceClient,
        retryDelay: Duration.zero,
      );
      final result = await client.downloadFirstAvailable(const [
        'https://www.gutenberg.org/ebooks/23962.epub3.images',
        'https://gutenberg.pglaf.org/cache/epub/23962/pg23962.epub',
      ]);
      expect(
        result.url,
        'https://gutenberg.pglaf.org/cache/epub/23962/pg23962.epub',
      );
    });
  });
}

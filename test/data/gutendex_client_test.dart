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
  });
}

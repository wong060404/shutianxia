import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/ai_client.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/gutendex_client.dart';
import 'package:shutianxia/data/remote/web_book_extractor.dart';
import 'package:shutianxia/data/remote/web_search_client.dart';
import 'package:shutianxia/data/remote/wikisource_client.dart';
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/domain/models/book.dart';

void main() {
  group('AiStructurer discovery & extractive ad cleaning', () {
    test('detects native web search endpoints/models accurately', () {
      expect(
        AiStructurer.supportsNativeWebSearch(
          baseUrl: 'https://api.perplexity.ai',
          model: 'sonar',
        ),
        isTrue,
      );
      expect(
        AiStructurer.supportsNativeWebSearch(
          baseUrl: 'https://openrouter.ai/api/v1',
          model: 'deepseek/deepseek-chat:online',
        ),
        isTrue,
      );
      expect(
        AiStructurer.supportsNativeWebSearch(
          baseUrl: 'https://api.deepseek.com/v1',
          model: 'deepseek-chat',
        ),
        isFalse,
      );
    });

    test('planBookSearch enforces consent gate and filters non-HTTPS/LAN web candidates', () async {
      final mockAi = MockClient((request) async {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'searchQueries': ['三國演義', '三国演义'],
                      'summaryHint': '為您檢索三國演義公版典藏',
                      'webCandidates': [
                        {
                          'title': '三國演義公開頁',
                          'author': '羅貫中',
                          'description': '公開典藏版本',
                          'url': 'https://zh.wikisource.org/wiki/三國演義',
                        },
                        {
                          'title': '非法本機位址',
                          'author': 'x',
                          'description': 'bad',
                          'url': 'https://127.0.0.1/secret',
                        },
                        {
                          'title': '非 HTTPS 網址',
                          'author': 'x',
                          'description': 'bad',
                          'url': 'http://insecure.example.org/book',
                        },
                      ],
                    }),
                  },
                },
              ],
            }),
          ),
          200,
        );
      });

      final ai = AiStructurer(client: mockAi);

      // Without matching host consent -> throws AiConsentRequiredException.
      await expectLater(
        ai.planBookSearch(
          baseUrl: 'https://api.perplexity.ai',
          apiKey: 'sk-test',
          model: 'sonar',
          consentedHost: null,
          userQuery: '想看三國故事',
        ),
        throwsA(isA<AiConsentRequiredException>()),
      );

      final plan = await ai.planBookSearch(
        baseUrl: 'https://api.perplexity.ai',
        apiKey: 'sk-test',
        model: 'sonar',
        consentedHost: 'api.perplexity.ai',
        userQuery: '想看三國故事',
      );

      expect(plan.usedNativeWebSearch, isTrue);
      expect(plan.searchQueries, ['三國演義', '三国演义']);
      expect(plan.webCandidates.length, 1);
      expect(plan.webCandidates.first.title, '三國演義公開頁');
    });

    test(
      'identifyAdParagraphIndices strictly returns valid ad indices only',
      () async {
        final mockAi = MockClient((request) async {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'content': jsonEncode({
                        'dropIndices': [0, 3, 999],
                      }),
                    },
                  },
                ],
              }),
            ),
            200,
          );
        });

        final ai = AiStructurer(client: mockAi);
        final drops = await ai.identifyAdParagraphIndices(
          baseUrl: 'https://api.deepseek.com/v1',
          apiKey: 'sk-test',
          model: 'deepseek-chat',
          consentedHost: 'api.deepseek.com',
          paragraphs: [
            '獨家無廣告追書神器立即下載！',
            '話說天下大勢，分久必合，合久必分。',
            '玄德曰：「吾欲結義，共圖大事。」',
            '點擊收藏書籤防迷路。',
          ],
        );

        expect(drops, {0, 3});
      },
    );
  });

  group('WebSearchApiClient', () {
    test(
      'parses Tavily & Brave results and drops binary/HTTP/private links',
      () async {
        final mockSearch = MockClient((request) async {
          if (request.url.host == 'api.tavily.com') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'results': [
                    {
                      'title': '史記全文',
                      'url': 'https://archive.example.org/shiji.html',
                      'content': '司馬遷史記完整公開版',
                    },
                    {
                      'title': '忽略 PDF',
                      'url': 'https://archive.example.org/shiji.pdf',
                      'content': 'binary',
                    },
                    {
                      'title': '忽略私網',
                      'url': 'https://192.168.1.5/shiji.html',
                      'content': 'lan',
                    },
                  ],
                }),
              ),
              200,
            );
          }
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'web': {
                  'results': [
                    {
                      'title': '道德經公開本',
                      'url': 'https://classics.example.org/daodejing.txt',
                      'description': '老子道德經純文字版',
                    },
                  ],
                },
              }),
            ),
            200,
          );
        });

        final client = WebSearchApiClient(client: mockSearch);

        final tavily = await client.search(
          provider: WebSearchProvider.tavily,
          apiKey: 'tvly-secret',
          query: '史記',
        );
        expect(tavily.length, 1);
        expect(tavily.first.catalogId, 'web_discovery');
        expect(tavily.first.copyright, isNull);
        expect(tavily.first.discoveredByAi, isTrue);

        final brave = await client.search(
          provider: WebSearchProvider.brave,
          apiKey: 'bsa-secret',
          query: '道德經',
        );
        expect(brave.length, 1);
        expect(
          brave.first.textUrl,
          'https://classics.example.org/daodejing.txt',
        );
      },
    );
  });

  group('End-to-end multi-catalog isolation, AI discovery & deep cleaning', () {
    late Directory tempDir;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tempDir = await Directory.systemTemp.createTemp('shutianxia_ai_e2e_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Wikisource succeeds even when Gutendex errors, AI expands queries, and deep cleaning drops ad lines', () async {
      final wikisourceHttp = MockClient((request) async {
        final q = request.url.queryParameters['srsearch'] ?? '';
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'query': {
                'search': [
                  {
                    'title': q.contains('三國') ? '三國演義/第001回' : '史記/卷001',
                    'snippet': '經典公開文本',
                  },
                ],
              },
            }),
          ),
          200,
        );
      });

      // Simulate Gutendex timing out / failing -> must NOT break search!
      final failingGutendexHttp = MockClient(
        (_) async => http.Response('Gateway Timeout', 504),
      );

      final aiHttp = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final userContent =
            (body['messages'] as List).last['content'] as String;
        if (userContent.contains('paragraphs')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'content': jsonEncode({
                        'dropIndices': [0],
                      }),
                    },
                  },
                ],
              }),
            ),
            200,
          );
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'searchQueries': ['三國演義', '史記'],
                      'summaryHint': '已為您展開三國與史記公版典藏檢索',
                      'webCandidates': [],
                    }),
                  },
                },
              ],
            }),
          ),
          200,
        );
      });

      final webHtmlHttp = MockClient((request) async {
        return http.Response.bytes(
          utf8.encode('''
<html>
<head><title>網路公開故事</title></head>
<body>
  <article>
    <p>特別贊助：快來體驗超炫手遊禮包碼！</p>
    <p>第一段正文：春風拂過江南青石板路，茶館內書聲琅琅。</p>
    <p>第二段正文：說書先生輕拍醒木，道出一樁千年舊事。</p>
    <p>第三段正文：台下聽眾屏息凝神，靜待下文分解。</p>
  </article>
</body>
</html>
'''),
          200,
          headers: {'content-type': 'text/html; charset=utf-8'},
        );
      });

      final container = await AppContainer.create(
        storagePaths: StoragePaths.forTesting(tempDir),
        backupControl: const NoOpBackupExclusionControl(),
        keyStore: InMemoryAiKeyStore(),
        catalogRegistry: CatalogRegistry([
          WikisourceCatalogClient(client: wikisourceHttp),
          GutendexClient(client: failingGutendexHttp),
        ]),
        aiStructurer: AiStructurer(client: aiHttp),
        webBookExtractor: WebBookExtractor(client: webHtmlHttp),
      );

      try {
        final settings = container.settingsController;
        final search = container.searchController;
        final library = container.libraryController;

        await settings.saveAiConfig(
          enabled: true,
          baseUrl: 'https://api.deepseek.com/v1',
          model: 'deepseek-chat',
          newApiKey: 'sk-deepseek-test',
          aiDeepCleaningEnabled: true,
        );
        await settings.grantAiConsentForHost('api.deepseek.com');

        // 1. AI search succeeds even with failing Gutendex and merges expanded queries.
        await search.searchWithAi(
          query: '想看三國歷史名著',
          settingsController: settings,
          preferTraditional: true,
        );
        expect(search.error, isNull);
        expect(search.usedAiDiscovery, isTrue);
        expect(search.results.map((b) => b.title), containsAll(['三國演義', '史記']));

        // 2. Direct pasted HTTPS URL creates instant web_discovery card.
        await search.search('https://open.example.org/story.html');
        expect(search.error, isNull);
        expect(search.results.length, 1);
        expect(search.results.first.isWebDiscovery, isTrue);

        // 3. Import public web book with attestation + deep AI cleaning enabled.
        final outcome = await library.importPublicWebBook(
          candidate: search.results.first,
          attested: true,
          settingsController: settings,
        );
        expect(outcome.isSuccess, isTrue);
        final book = outcome.importedBook!;
        expect(book.source, BookSource.webImport);
        expect(book.license, LicenseClass.userOwned);
        final text = book.chapters.first.content;
        expect(text, isNot(contains('超炫手遊禮包碼')));
        expect(text, contains('春風拂過江南青石板路'));
        expect(text, contains('說書先生輕拍醒木'));
      } finally {
        container.dispose();
      }
    });
  });
}

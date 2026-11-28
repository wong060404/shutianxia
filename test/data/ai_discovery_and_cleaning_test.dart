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
          baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
          model: 'qwen-plus',
        ),
        isTrue,
      );
      expect(
        AiStructurer.supportsNativeWebSearch(
          baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
          model: 'glm-4-flash',
        ),
        isTrue,
      );
      expect(
        AiStructurer.supportsNativeWebSearch(
          baseUrl: 'https://api.moonshot.cn/v1',
          model: 'moonshot-v1-8k',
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

    test('Qwen sends enable_search and falls back cleanly on HTTP 400', () async {
      var callCount = 0;
      final seenPayloads = <Map<String, dynamic>>[];
      final mockAi = MockClient((request) async {
        callCount++;
        expect(
          request.url.toString(),
          'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions',
        );
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        seenPayloads.add(body);
        if (callCount == 1) {
          return http.Response(
            jsonEncode({
              'error': {'message': 'This model does not support enable_search'},
            }),
            400,
          );
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'searchQueries': ['骆驼祥子', '老舍'],
                      'summaryHint': '已为您展开《骆驼祥子》关键词',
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

      final ai = AiStructurer(client: mockAi);
      final plan = await ai.planBookSearch(
        // Also verifies smart base URL path auto-completion when user omits path.
        baseUrl: 'https://dashscope.aliyuncs.com',
        apiKey: 'sk-qwen-test',
        model: 'qwen-legacy',
        consentedHost: 'dashscope.aliyuncs.com',
        userQuery: '骆驼',
        preferTraditionalChinese: false,
      );

      expect(callCount, 2);
      expect(seenPayloads[0]['enable_search'], isTrue);
      expect(seenPayloads[1].containsKey('enable_search'), isFalse);
      expect(plan.usedNativeWebSearch, isFalse);
      expect(plan.searchQueries, ['骆驼祥子', '老舍']);
    });

    test(
      'Zhipu GLM sends web_search tool and harvests top-level web_search URLs',
      () async {
        Map<String, dynamic>? capturedBody;
        final mockAi = MockClient((request) async {
          expect(
            request.url.toString(),
            'https://open.bigmodel.cn/api/paas/v4/chat/completions',
          );
          capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'content': jsonEncode({
                        'searchQueries': ['骆驼祥子'],
                        'summaryHint': '已联网找到《骆驼祥子》公开页面',
                        'webCandidates': [],
                      }),
                    },
                  },
                ],
                'web_search': [
                  {
                    'title': '骆驼祥子全文阅读',
                    'link': 'https://books.example.cn/luotuoxiangzi.html',
                    'content': '老舍长篇小说公开文本',
                  },
                  {
                    'title': '忽略 PDF',
                    'link': 'https://books.example.cn/luotuoxiangzi.pdf',
                    'content': 'binary',
                  },
                ],
              }),
            ),
            200,
          );
        });

        final ai = AiStructurer(client: mockAi);
        final plan = await ai.planBookSearch(
          baseUrl: 'https://open.bigmodel.cn',
          apiKey: 'zhipu-key',
          model: 'glm-4-flash',
          consentedHost: 'open.bigmodel.cn',
          userQuery: '骆驼祥子',
          preferTraditionalChinese: false,
        );

        expect(capturedBody!['tools'], isList);
        expect(plan.usedNativeWebSearch, isTrue);
        expect(plan.webCandidates.length, 1);
        expect(
          plan.webCandidates.first.url,
          'https://books.example.cn/luotuoxiangzi.html',
        );
      },
    );

    test(
      'Kimi Moonshot completes bounded builtin_function \$web_search loop',
      () async {
        var turns = 0;
        final mockAi = MockClient((request) async {
          turns++;
          expect(
            request.url.toString(),
            'https://api.moonshot.cn/v1/chat/completions',
          );
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (turns == 1) {
            expect(body['tools'], isList);
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'choices': [
                    {
                      'finish_reason': 'tool_calls',
                      'message': {
                        'role': 'assistant',
                        'content': '',
                        'tool_calls': [
                          {
                            'id': 'call_1',
                            'type': 'builtin_function',
                            'function': {
                              'name': r'$web_search',
                              'arguments': '{"query":"骆驼祥子"}',
                            },
                          },
                        ],
                      },
                    },
                  ],
                }),
              ),
              200,
            );
          }
          final messages = body['messages'] as List<dynamic>;
          expect(
            messages.any(
              (m) =>
                  m is Map &&
                  m['role'] == 'tool' &&
                  m['tool_call_id'] == 'call_1',
            ),
            isTrue,
          );
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'finish_reason': 'stop',
                    'message': {
                      'content': jsonEncode({
                        'searchQueries': ['骆驼祥子'],
                        'summaryHint': 'Kimi 已联网检索',
                        'webCandidates': [
                          {
                            'title': '骆驼祥子在线版',
                            'author': '老舍',
                            'description': '公开文本',
                            'url': 'https://lit.example.cn/xiangzi',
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
        final plan = await ai.planBookSearch(
          baseUrl: 'https://api.moonshot.cn',
          apiKey: 'sk-kimi-test',
          model: 'moonshot-v1-8k',
          consentedHost: 'api.moonshot.cn',
          userQuery: '骆驼祥子',
          preferTraditionalChinese: false,
        );

        expect(turns, 2);
        expect(plan.usedNativeWebSearch, isTrue);
        expect(plan.webCandidates.length, 1);
        expect(plan.webCandidates.first.title, '骆驼祥子在线版');
      },
    );

    test('testConnection enforces host consent, reports latency, and scrubs keys on error', () async {
      final mockAi = MockClient((request) async {
        if (request.headers['Authorization'] == 'Bearer sk-bad-secret-12345') {
          return http.Response(
            jsonEncode({
              'error': {'message': 'Invalid key sk-bad-secret-12345 for model'},
            }),
            400,
          );
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'OK'},
                },
              ],
            }),
          ),
          200,
        );
      });

      final ai = AiStructurer(client: mockAi);

      await expectLater(
        ai.testConnection(
          baseUrl: 'https://api.deepseek.com/v1',
          apiKey: 'sk-good',
          model: 'deepseek-chat',
          consentedHost: null,
        ),
        throwsA(isA<AiConsentRequiredException>()),
      );

      final ok = await ai.testConnection(
        baseUrl: 'https://api.deepseek.com/v1',
        apiKey: 'sk-good',
        model: 'deepseek-chat',
        consentedHost: 'api.deepseek.com',
      );
      expect(ok.host, 'api.deepseek.com');
      expect(ok.supportsNativeWebSearch, isFalse);

      try {
        await ai.testConnection(
          baseUrl: 'https://api.deepseek.com/v1',
          apiKey: 'sk-bad-secret-12345',
          model: 'deepseek-chat',
          consentedHost: 'api.deepseek.com',
        );
        fail('Expected AiException');
      } on AiException catch (e) {
        expect(e.statusCode, 400);
        expect(e.message, isNot(contains('sk-bad-secret-12345')));
      }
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
    test('parses Bocha, Zhipu, Tavily & Brave results and drops binary/HTTP/private links', () async {
      final mockSearch = MockClient((request) async {
        if (request.url.host == 'api.bochaai.com') {
          expect(request.headers['Authorization'], 'Bearer bocha-secret');
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'code': 200,
                'data': {
                  'webPages': {
                    'value': [
                      {
                        'name': '骆驼祥子全文',
                        'url': 'https://open.example.cn/xiangzi.html',
                        'snippet': '摘要片段',
                        'summary': '老舍经典小说完整公开阅读页',
                      },
                      {
                        'name': '忽略本机',
                        'url': 'https://127.0.0.1/bad.html',
                        'snippet': 'local',
                      },
                    ],
                  },
                },
              }),
            ),
            200,
          );
        }
        if (request.url.host == 'open.bigmodel.cn') {
          expect(request.headers['Authorization'], 'Bearer zhipu-secret');
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'search_result': [
                  {
                    'title': '呐喊公开版',
                    'link': 'https://lit.example.cn/nahan.html',
                    'content': '鲁迅短篇小说集',
                  },
                ],
              }),
            ),
            200,
          );
        }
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

      final bocha = await client.search(
        provider: WebSearchProvider.bocha,
        apiKey: 'bocha-secret',
        query: '骆驼祥子',
      );
      expect(bocha.length, 1);
      expect(bocha.first.title, '骆驼祥子全文');
      expect(bocha.first.description, '老舍经典小说完整公开阅读页');

      final zhipu = await client.search(
        provider: WebSearchProvider.zhipu,
        apiKey: 'zhipu-secret',
        query: '呐喊',
      );
      expect(zhipu.length, 1);
      expect(zhipu.first.title, '呐喊公开版');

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
      expect(brave.first.textUrl, 'https://classics.example.org/daodejing.txt');
    });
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

    test('instant consent pre-check avoids waiting for slow catalogs, and Bocha works when all overseas catalogs fail', () async {
      var catalogCalls = 0;
      final failingCatalog = MockClient((_) async {
        catalogCalls++;
        throw Exception('Connection timed out');
      });

      final bochaHttp = MockClient((request) async {
        expect(request.url.host, 'api.bochaai.com');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'code': 200,
              'data': {
                'webPages': {
                  'value': [
                    {
                      'name': '骆驼祥子全文阅读',
                      'url': 'https://open.example.cn/luotuo.html',
                      'summary': '老舍著长篇小说',
                    },
                  ],
                },
              },
            }),
          ),
          200,
        );
      });

      final container = await AppContainer.create(
        storagePaths: StoragePaths.forTesting(tempDir),
        backupControl: const NoOpBackupExclusionControl(),
        keyStore: InMemoryAiKeyStore(),
        catalogRegistry: CatalogRegistry([
          WikisourceCatalogClient(client: failingCatalog),
        ]),
        aiStructurer: AiStructurer(
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
        webSearchClient: WebSearchApiClient(client: bochaHttp),
      );

      try {
        final settings = container.settingsController;
        final search = container.searchController;

        // 1. Key saved while AI switch is OFF -> Simplified Chinese error points directly to the disabled toggle.
        await settings.saveAiConfig(
          enabled: false,
          baseUrl: 'https://api.deepseek.com/v1',
          model: 'deepseek-chat',
          newApiKey: 'sk-deepseek',
        );
        expect(settings.hasApiKeyButDisabled, isTrue);

        await search.searchWithAi(
          query: '骆驼',
          settingsController: settings,
          preferTraditional: false,
        );
        expect(search.error, contains('尚未开启“启用 BYOK AI”开关'));

        // 2. Enabling AI without host consent triggers instant consent prompt WITHOUT calling catalogs.
        catalogCalls = 0;
        await settings.updateAiEnabled(true);
        await search.searchWithAi(
          query: '骆驼',
          settingsController: settings,
          preferTraditional: false,
        );
        expect(search.aiConsentRequiredHost, 'api.deepseek.com');
        expect(catalogCalls, 0);

        // 3. Bocha Search API still returns real results even when LLM is disabled & all overseas catalogs fail.
        await settings.updateAiEnabled(false);
        await settings.saveAiConfig(
          enabled: false,
          baseUrl: 'https://api.deepseek.com/v1',
          model: 'deepseek-chat',
          webSearchProvider: WebSearchProvider.bocha,
          newSearchApiKey: 'bocha-test-key',
        );
        await search.searchWithAi(
          query: '骆驼',
          settingsController: settings,
          preferTraditional: false,
        );
        expect(search.error, isNull);
        expect(search.results.length, 1);
        expect(search.results.first.title, '骆驼祥子全文阅读');
      } finally {
        container.dispose();
      }
    });
  });
}

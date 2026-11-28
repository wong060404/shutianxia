import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/data/booksource/book_source_client.dart';
import 'package:shutianxia/data/booksource/book_source_repository.dart';
import 'package:shutianxia/data/booksource/legado_rule_evaluator.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/domain/booksource/book_source_model.dart';
import 'package:shutianxia/domain/booksource/legado_url_template.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';
import 'package:shutianxia/domain/services/catalog_client.dart';
import 'package:shutianxia/state/book_source_controller.dart';
import 'package:shutianxia/state/search_controller.dart';
import 'package:shutianxia/state/settings_controller.dart';

class _CountingCatalogClient implements CatalogClient {
  _CountingCatalogClient({this.items = const []});

  final List<CatalogBook> items;
  int searchCalls = 0;

  @override
  String get catalogId => 'wikisource';

  @override
  String get displayName => '維基文庫';

  @override
  Future<CatalogSearchResult> search({
    required String query,
    String? languageCode,
    String? cursor,
  }) async {
    searchCalls++;
    return CatalogSearchResult(items: items, hasMore: false);
  }

  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 50 * 1024 * 1024,
  }) async => Uint8List(0);

  @override
  void close() {}
}

void main() {
  group('Bundled shuyuan asset parsing', () {
    test('parses real shuyuan file and classifies executable sources', () {
      final file = File('shuyuan');
      expect(file.existsSync(), isTrue);

      final sources = LegadoBookSource.parseListJson(file.readAsStringSync());
      expect(sources.length, greaterThan(1000));

      final executable = sources.where((s) => s.isExecutable).toList();
      expect(executable.length, greaterThan(350));

      // Verify cleanBaseUrl strips Legado `#note` fragments.
      final annotated = sources.firstWhere((s) => s.url.contains('#'));
      expect(annotated.cleanBaseUrl.contains('#'), isFalse);
    });
  });

  group('LegadoUrlTemplate & LegadoRuleEvaluator', () {
    test('resolves GET, POST, GBK charset, and relative URLs', () {
      final postSpec = LegadoUrlTemplate.resolve(
        template: 'https://example.com/modules/article/search.php,{"method":"POST","body":"searchkey={{key}}","charset":"GBK"}',
        baseUrl: 'https://example.com#note',
        key: '西遊記',
        encodeQuery: BookSourceClient.encodeQueryByCharset,
      );
      expect(postSpec, isNotNull);
      expect(postSpec!.method, 'POST');
      expect(postSpec.charset, 'GBK');
      expect(
        postSpec.uri.toString(),
        'https://example.com/modules/article/search.php',
      );
      expect(postSpec.body, startsWith('searchkey=%'));
      // UTF-8 encoding of 西遊記 has 9 bytes, GBK has 6 bytes (%XX * 6 = 18 chars).
      expect(postSpec.body!.substring('searchkey='.length).length, 18);

      final relSpec = LegadoUrlTemplate.resolve(
        template: '/search?q={{key}}&p={{page}}',
        baseUrl: 'https://books.example.org/#tag',
        key: '三國',
        page: 2,
      );
      expect(relSpec!.uri.host, 'books.example.org');
      expect(relSpec.uri.queryParameters['p'], '2');
    });

    test(
      'evaluates JSoup Default, index exclusions, XPath, JSONPath, and regex',
      () {
        const html = '''
      <html>
        <head>
          <meta property="og:novel:author" content="羅貫中" />
        </head>
        <body>
          <div class="search_result">
            <ul>
              <li>
                <h3><a href="/book/101.html">三國演義小說全本</a></h3>
                <p>東漢末年風雲起。</p>
              </li>
            </ul>
          </div>
          <div class="listmain">
            <dd><a href="/latest.html">最新章節</a></dd>
            <dd><a href="/ch1.html">第一回 宴桃園豪傑三結義</a></dd>
            <dd><a href="/ch2.html">第二回 張翼德怒鞭督郵</a></dd>
          </div>
          <div id="content">
            <p>話說天下大勢，分久必合，合久必分。</p>
            <p>天才一秒記住本站地址 www.demo.com</p>
          </div>
        </body>
      </html>
      ''';

        final evaluator = LegadoRuleEvaluator();
        final root = LegadoRuleEvaluator.parseRoot(html);

        // Search book list + regex cleanup
        final list = evaluator.evaluateElements(
          root,
          'class.search_result.0@tag.li',
        );
        expect(list.length, 1);
        final title = evaluator.evaluateString(list.first, 'tag.h3@text##小說.*');
        expect(title, '三國演義');
        final href = evaluator.evaluateString(list.first, 'tag.a@href');
        expect(href, '/book/101.html');

        // XPath meta author
        final author = evaluator.evaluateString(
          root,
          '//meta[@property="og:novel:author"]/@content',
        );
        expect(author, '羅貫中');

        // TOC exclusion `!0`
        final chapters = evaluator.evaluateElements(
          root,
          'class.listmain@dd!0',
        );
        expect(chapters.length, 2);
        expect(
          evaluator.evaluateString(chapters.first, 'tag.a@text'),
          '第一回 宴桃園豪傑三結義',
        );

        // JSONPath
        final jsonRoot = LegadoRuleEvaluator.parseRoot(
          jsonEncode({
            'data': {
              'bookList': [
                {'title': '紅樓夢', 'authorName': '曹雪芹'},
              ],
            },
          }),
        );
        final jsonItems = evaluator.evaluateElements(
          jsonRoot,
          r'$.data.bookList',
        );
        expect(jsonItems.length, 1);
        expect(evaluator.evaluateString(jsonItems.first, r'$.title'), '紅樓夢');
        expect(
          evaluator.evaluateString(jsonItems.first, r'$.authorName'),
          '曹雪芹',
        );
      },
    );
  });

  group('BookSourceClient & Source-First Priority Search', () {
    final sampleSourceJson = jsonEncode([
      {
        'bookSourceName': '測試書源',
        'bookSourceUrl': 'https://source.example.com',
        'bookSourceType': 0,
        'enabled': true,
        'searchUrl': '/search?q={{key}}',
        'ruleSearch': {
          'bookList': 'class.result@tag.li',
          'name': 'tag.a@text',
          'author': 'class.author@text',
          'bookUrl': 'tag.a@href',
          'intro': 'tag.p@text',
        },
        'ruleBookInfo': {
          'name': 'tag.h1@text',
          'author': 'class.meta-author@text',
          'intro': 'class.meta-intro@text',
        },
        'ruleToc': {
          'chapterList': 'id.toc@tag.a',
          'chapterName': 'text',
          'chapterUrl': 'href',
        },
        'ruleContent': {'content': 'id.body@html', 'replaceRegex': '##廣告浮水印.*'},
      },
    ]);

    test('fetches search hits, TOC, and cleaned chapter content', () async {
      final mockHttp = MockClient((request) async {
        final path = request.url.path;
        if (path == '/search') {
          return http.Response(
            '''
            <ul class="result">
              <li>
                <a href="/book/1">凡人修仙傳</a>
                <span class="author">忘語</span>
                <p>一個普通山村窮小子。</p>
              </li>
            </ul>
            ''',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        if (path == '/book/1') {
          return http.Response(
            '''
            <h1>凡人修仙傳</h1>
            <div class="meta-author">忘語</div>
            <div class="meta-intro">修仙經典長篇。</div>
            <div id="toc">
              <a href="/book/1/ch1.html">第一章 山邊小村</a>
              <a href="/book/1/ch2.html">第二章 七玄門</a>
            </div>
            ''',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        if (path == '/book/1/ch1.html') {
          return http.Response(
            '<div id="body"><p>第一章 山邊小村</p><p>韓立站在村口。</p><p>廣告浮水印請收藏</p></div>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        if (path == '/book/1/ch2.html') {
          return http.Response(
            '<div id="body"><p>七玄門位於彩霞山之上。</p></div>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final client = BookSourceClient(httpClient: mockHttp);
      final source = LegadoBookSource.parseListJson(sampleSourceJson).first;

      final hits = await client.searchSingleSource(source, '凡人修仙傳');
      expect(hits.length, 1);
      expect(hits.first.bookName, '凡人修仙傳');
      expect(hits.first.author, '忘語');
      expect(hits.first.bookUrl, 'https://source.example.com/book/1');

      final parsed = await client.fetchBook(
        source: source,
        bookUrl: hits.first.bookUrl,
        fallbackTitle: hits.first.bookName,
      );
      expect(parsed.title, '凡人修仙傳');
      expect(parsed.author, '忘語');
      expect(parsed.chapters.length, 2);
      expect(parsed.chapters.first.content, '韓立站在村口。');
      expect(parsed.chapters.first.content, isNot(contains('廣告浮水印')));
    });

    test('searches built-in sources FIRST and skips online catalogs when hits exist, falling back only on 0 hits', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final mockHttp = MockClient((request) async {
        final q = request.url.queryParameters['q'] ?? '';
        if (q.contains('凡人')) {
          return http.Response(
            '<ul class="result"><li><a href="/book/1">凡人修仙傳</a><span class="author">忘語</span></li></ul>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        return http.Response(
          '<ul class="result"></ul>',
          200,
          headers: {'content-type': 'text/html; charset=utf-8'},
        );
      });

      final repo = BookSourceRepository(
        preferences: prefs,
        assetLoader: () async => sampleSourceJson,
      );
      final sourceClient = BookSourceClient(httpClient: mockHttp);
      final sourceController = BookSourceController(
        repository: repo,
        client: sourceClient,
      );
      await sourceController.initialize();

      final onlineCatalog = _CountingCatalogClient(
        items: const [
          CatalogBook(
            catalogId: 'wikisource',
            externalId: 'w1',
            title: '道德經',
            authors: ['老子'],
            languages: ['zh'],
            copyright: false,
            webUrl: 'https://zh.wikisource.org/wiki/道德經',
            sourceUrl: 'https://zh.wikisource.org/wiki/道德經',
            sourceName: '維基文庫',
          ),
        ],
      );
      final settings = SettingsController(
        preferences: prefs,
        keyStore: InMemoryAiKeyStore(),
      );
      await settings.initialize();

      final search = CatalogSearchController(
        registry: CatalogRegistry([onlineCatalog]),
        bookSourceController: sourceController,
      );

      // 1. Hit in built-in book source -> online catalog MUST NOT be called!
      await search.searchWithAi(
        query: '凡人',
        settingsController: settings,
        preferTraditional: true,
      );
      expect(search.searchStage, SearchSourceStage.bookSource);
      expect(search.results.length, 1);
      expect(search.results.first.isBookSource, isTrue);
      expect(onlineCatalog.searchCalls, 0);

      // 2. Miss in built-in book source -> automatically falls back online!
      await search.searchWithAi(
        query: '道德經',
        settingsController: settings,
        preferTraditional: true,
      );
      expect(search.searchStage, SearchSourceStage.onlineFallback);
      expect(onlineCatalog.searchCalls, 1);
      expect(search.results.length, 1);
      expect(search.results.first.title, '道德經');

      // 3. Explicit online fallback bypasses book sources even when book source has hits.
      await search.searchWithAi(
        query: '凡人',
        settingsController: settings,
        preferTraditional: true,
      );
      expect(onlineCatalog.searchCalls, 1);
      await search.searchOnlineFallback(
        settingsController: settings,
        preferTraditional: true,
      );
      expect(onlineCatalog.searchCalls, 2);

      search.dispose();
      sourceController.dispose();
      settings.dispose();
    });
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/data/booksource/book_source_client.dart';
import 'package:shutianxia/data/booksource/book_source_repository.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/web_search_client.dart';
import 'package:shutianxia/domain/booksource/book_source_model.dart';
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';
import 'package:shutianxia/domain/services/catalog_client.dart';
import 'package:shutianxia/domain/services/search_relevance.dart';
import 'package:shutianxia/state/book_source_controller.dart';
import 'package:shutianxia/state/search_controller.dart';
import 'package:shutianxia/state/settings_controller.dart';

import 'dart:typed_data';

class _StubCatalogClient implements CatalogClient {
  _StubCatalogClient({
    required this.catalogId,
    required this.displayName,
    required this.onSearch,
  });

  @override
  final String catalogId;
  @override
  final String displayName;
  final List<CatalogBook> Function(String query) onSearch;

  @override
  Future<CatalogSearchResult> search({
    required String query,
    String? languageCode,
    String? cursor,
  }) async {
    return CatalogSearchResult(items: onSearch(query), hasMore: false);
  }

  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 200 * 1024 * 1024,
  }) async => Uint8List(0);

  @override
  void close() {}
}

void main() {
  group('SearchRelevance script folding, filtering, and ranking', () {
    test('sanitizes brackets and folds Traditional Chinese to Simplified', () {
      expect(SearchRelevance.sanitizeQuery('《凡人修仙傳》'), '凡人修仙傳');
      expect(SearchRelevance.toSimplified('凡人修仙傳'), '凡人修仙传');
      expect(SearchRelevance.toSimplified('鬥破蒼穹'), '斗破苍穹');
      expect(SearchRelevance.toSimplified('詭秘之主'), '诡秘之主');
      expect(SearchRelevance.toSimplified('劍來'), '剑来');
      expect(SearchRelevance.toSimplified('三國演義 羅貫中'), '三国演义 罗贯中');
      expect(
        SearchRelevance.stripSiteTitleSuffix('凡人修仙传最新章节_无弹窗_笔趣阁'),
        '凡人修仙传',
      );
    });

    test('filters out unrelated book-source recommendations & nav chrome', () {
      expect(
        SearchRelevance.isRelevantBookSourceHit(
          query: '《凡人修仙傳》',
          title: '凡人修仙传',
          author: '忘语',
        ),
        isTrue,
      );
      expect(
        SearchRelevance.isRelevantBookSourceHit(
          query: '凡人修仙傳',
          title: '霸道总裁爱上我',
          author: '某作者',
        ),
        isFalse,
      );
      expect(
        SearchRelevance.isRelevantBookSourceHit(query: '三國演義', title: '首页'),
        isFalse,
      );
    });

    test('ranks exact title + author match above spin-offs and reviews', () {
      final exactScore = SearchRelevance.scoreResult(
        query: '凡人修仙傳 忘語',
        title: '凡人修仙传',
        author: '忘语',
        catalogId: 'book_source',
        hasLastChapter: true,
      );
      final spinoffScore = SearchRelevance.scoreResult(
        query: '凡人修仙傳 忘語',
        title: '凡人修仙传之开局签到十万年同人',
        author: '路人甲',
        catalogId: 'book_source',
      );
      final reviewScore = SearchRelevance.scoreResult(
        query: '凡人修仙傳 忘語',
        title: '凡人修仙传读后感与剧情解析',
        author: '',
        catalogId: 'web_discovery',
      );

      expect(exactScore, greaterThan(spinoffScore));
      expect(spinoffScore, greaterThan(reviewScore));
    });
  });

  group('End-to-end BookSource & WebSearch precision', () {
    test('BookSourceClient folds Traditional query to Simplified, drops junk recommendations, and ranks exact title first', () async {
      final seenQueries = <String>[];
      final mockHttp = MockClient((request) async {
        final q = request.url.queryParameters['q'] ?? '';
        seenQueries.add(q);
        if (q == '凡人修仙传') {
          return http.Response.bytes(
            utf8.encode('''
                <ul class="result">
                  <li><a href="/home">首页</a></li>
                  <li><a href="/hot/99">霸道总裁爱上我</a><span class="author">无关作者</span></li>
                  <li><a href="/book/2">凡人修仙传之无敌系统同人</a><span class="author">同人作者</span></li>
                  <li><a href="/book/1">凡人修仙传</a><span class="author">忘语</span></li>
                </ul>
              '''),
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        return http.Response('<ul class="result"></ul>', 200);
      });

      final client = BookSourceClient(httpClient: mockHttp);
      final source = LegadoBookSource.fromJson({
        'bookSourceName': '簡體測試書源',
        'bookSourceUrl': 'https://simp.example.com',
        'searchUrl': '/search?q={{key}}',
        'ruleSearch': {
          'bookList': 'ul.result li',
          'name': 'a@text',
          'author': '.author@text',
          'bookUrl': 'a@href',
        },
        'ruleBookInfo': {'name': 'h1@text'},
        'ruleToc': {
          'chapterList': 'a',
          'chapterName': 'text',
          'chapterUrl': 'href',
        },
        'ruleContent': {'content': '#content@html'},
      });

      final hits = await client.searchAcrossSources(
        sources: [source],
        query: '《凡人修仙傳》',
      );

      expect(seenQueries, ['凡人修仙传']);
      expect(hits.length, 2);
      expect(hits.first.bookName, '凡人修仙传');
      expect(hits.first.author, '忘语');
      expect(hits.any((h) => h.bookName == '霸道总裁爱上我'), isFalse);
      expect(hits.any((h) => h.bookName == '首页'), isFalse);
    });

    test('WebSearchApiClient filters encyclopedia/social/video/shopping sites and cleans SEO suffixes', () async {
      final mockHttp = MockClient((request) async {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'data': {
                'webPages': {
                  'value': [
                    {
                      'name': '凡人修仙传 - 百度百科',
                      'url': 'https://baike.baidu.com/item/凡人修仙传',
                      'snippet': '百科词条',
                    },
                    {
                      'name': '凡人修仙传 (豆瓣)',
                      'url': 'https://book.douban.com/subject/12345/',
                      'snippet': '豆瓣书评',
                    },
                    {
                      'name': '如何评价凡人修仙传？ - 知乎',
                      'url': 'https://www.zhihu.com/question/999',
                      'snippet': '知乎讨论',
                    },
                    {
                      'name': '凡人修仙传动画 - 哔哩哔哩',
                      'url': 'https://www.bilibili.com/bangumi/play/123',
                      'snippet': '视频播放',
                    },
                    {
                      'name': '凡人修仙传最新章节_无弹窗_笔趣阁',
                      'url': 'https://read.example.org/book/1001/',
                      'snippet': '第一章 山边小村',
                    },
                  ],
                },
              },
            }),
          ),
          200,
        );
      });

      final webSearch = WebSearchApiClient(client: mockHttp);
      final results = await webSearch.search(
        provider: WebSearchProvider.bocha,
        apiKey: 'sk-bocha-test',
        query: '"凡人修仙传" 在线阅读 目录',
      );

      expect(results.length, 1);
      expect(results.first.title, '凡人修仙传');
      expect(results.first.webUrl, 'https://read.example.org/book/1001/');
    });

    test('CatalogSearchController falls back online when book source only returns unrelated hot recommendations, and ranks exact title first across catalogs', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final junkSourceJson = jsonEncode([
        {
          'bookSourceName': '只推熱榜的書源',
          'bookSourceUrl': 'https://junk.example.com',
          'bookSourceType': 0,
          'enabled': true,
          'searchUrl': '/search?q={{key}}',
          'ruleSearch': {
            'bookList': 'li',
            'name': 'a@text',
            'bookUrl': 'a@href',
          },
          'ruleBookInfo': {'name': 'h1@text'},
          'ruleToc': {
            'chapterList': 'a',
            'chapterName': 'text',
            'chapterUrl': 'href',
          },
          'ruleContent': {'content': '#c@html'},
        },
      ]);

      final junkHttp = MockClient((request) async {
        return http.Response.bytes(
          utf8.encode('<ul><li><a href="/hot/1">完全不相關的總裁文</a></li></ul>'),
          200,
          headers: {'content-type': 'text/html; charset=utf-8'},
        );
      });

      final repo = BookSourceRepository(
        preferences: prefs,
        assetLoader: () async => junkSourceJson,
      );
      final sourceController = BookSourceController(
        repository: repo,
        client: BookSourceClient(httpClient: junkHttp),
      );
      await sourceController.initialize();

      final wikiCatalog = _StubCatalogClient(
        catalogId: 'wikisource',
        displayName: '維基文庫',
        onSearch: (q) => const [
          CatalogBook(
            catalogId: 'wikisource',
            externalId: 'w-commentary',
            title: '某縣志附錄提及紅樓夢讀後感',
            authors: ['清代佚名'],
            languages: ['zh-Hant'],
            copyright: false,
            webUrl: 'https://zh.wikisource.org/wiki/commentary',
            sourceUrl: 'https://zh.wikisource.org/wiki/commentary',
            sourceName: '維基文庫',
          ),
        ],
      );
      final archiveCatalog = _StubCatalogClient(
        catalogId: 'internet_archive',
        displayName: 'Internet Archive',
        onSearch: (q) => const [
          CatalogBook(
            catalogId: 'internet_archive',
            externalId: 'ia-hlm',
            title: '紅樓夢',
            authors: ['曹雪芹'],
            languages: ['zh'],
            copyright: false,
            epubUrl: 'https://archive.org/download/hlm/hlm.epub',
            sourceUrl: 'https://archive.org/details/ia-hlm',
            sourceName: 'Internet Archive',
          ),
        ],
      );

      final settings = SettingsController(
        preferences: prefs,
        keyStore: InMemoryAiKeyStore(),
      );
      await settings.initialize();

      final search = CatalogSearchController(
        registry: CatalogRegistry([wikiCatalog, archiveCatalog]),
        bookSourceController: sourceController,
      );

      await search.searchWithAi(
        query: '《紅樓夢》',
        settingsController: settings,
        preferTraditional: true,
      );

      // Junk book-source recommendations were filtered -> auto online fallback!
      expect(search.searchStage, SearchSourceStage.onlineFallback);
      // Exact match《紅樓夢》from Internet Archive MUST outrank loose Wikisource commentary!
      expect(search.results.first.title, '紅樓夢');
      expect(search.results.first.catalogId, 'internet_archive');

      search.dispose();
      sourceController.dispose();
      settings.dispose();
    });
  });
}

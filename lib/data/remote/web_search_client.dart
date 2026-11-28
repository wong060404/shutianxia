import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/app_settings.dart';
import '../../domain/models/catalog_book.dart';
import '../../domain/services/search_relevance.dart';
import 'ai_client.dart';

/// Thrown when an optional third-party web search API call fails.
///
/// Security invariant: NEVER embed the user's Search API key in [message].
class WebSearchException implements Exception {
  const WebSearchException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode == null
      ? 'WebSearchException: $message'
      : 'WebSearchException($statusCode): $message';
}

/// Optional BYOK web search API client supporting Bocha, Zhipu, Tavily, and
/// Brave Search so users with standard non-browsing LLM models (e.g. DeepSeek)
/// can discover public web reading pages cleanly in both Mainland China and
/// global networks without an in-app browser.
class WebSearchApiClient {
  WebSearchApiClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  static const Set<String> _ignoredBinaryExtensions = {
    '.pdf',
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.webp',
    '.svg',
    '.mp4',
    '.mp3',
    '.m4a',
    '.wav',
    '.zip',
    '.rar',
    '.7z',
    '.tar',
    '.gz',
    '.exe',
    '.dmg',
    '.apk',
    '.ipa',
  };

  /// Non-book encyclopedia, social, video, Q&A, and shopping hosts filtered out
  /// so web search surfaces genuine readable book/TOC pages instead of reviews.
  static const List<String> _blockedNonBookHostPatterns = [
    'baike.baidu.com',
    'wikipedia.org',
    'douban.com',
    'zhihu.com',
    'bilibili.com',
    'youtube.com',
    'youtu.be',
    'jd.com',
    'taobao.com',
    'tmall.com',
    'amazon.',
    'weibo.com',
    'xiaohongshu.com',
    'tieba.baidu.com',
    'douyin.com',
    'kuaishou.com',
    'tiktok.com',
    'reddit.com',
    'facebook.com',
    'twitter.com',
    'instagram.com',
    'goodreads.com',
  ];

  static bool isNonBookHost(String host) {
    final lower = host.trim().toLowerCase();
    if (lower.isEmpty || lower == 'x.com' || lower.endsWith('.x.com')) {
      return true;
    }
    for (final pattern in _blockedNonBookHostPatterns) {
      if (pattern.endsWith('.')) {
        if (lower.contains(pattern)) {
          return true;
        }
      } else if (lower == pattern || lower.endsWith('.$pattern')) {
        return true;
      }
    }
    return false;
  }

  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;

  Future<List<CatalogBook>> search({
    required WebSearchProvider provider,
    required String apiKey,
    required String query,
    int maxResults = 6,
    String languageCode = 'zh',
  }) async {
    final trimmedKey = apiKey.trim();
    final trimmedQuery = query.trim();
    if (provider == WebSearchProvider.none ||
        trimmedKey.isEmpty ||
        trimmedQuery.isEmpty) {
      return const [];
    }

    return switch (provider) {
      WebSearchProvider.bocha => _searchBocha(
        apiKey: trimmedKey,
        query: trimmedQuery,
        maxResults: maxResults,
        languageCode: languageCode,
      ),
      WebSearchProvider.zhipu => _searchZhipu(
        apiKey: trimmedKey,
        query: trimmedQuery,
        maxResults: maxResults,
        languageCode: languageCode,
      ),
      WebSearchProvider.tavily => _searchTavily(
        apiKey: trimmedKey,
        query: trimmedQuery,
        maxResults: maxResults,
        languageCode: languageCode,
      ),
      WebSearchProvider.brave => _searchBrave(
        apiKey: trimmedKey,
        query: trimmedQuery,
        maxResults: maxResults,
        languageCode: languageCode,
      ),
      WebSearchProvider.none => const [],
    };
  }

  Future<List<CatalogBook>> _searchBocha({
    required String apiKey,
    required String query,
    required int maxResults,
    required String languageCode,
  }) async {
    final uri = Uri.parse('https://api.bochaai.com/v1/web-search');
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'query': query,
              'summary': true,
              'count': maxResults.clamp(1, 10),
            }),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const WebSearchException('博查搜尋 API 回應逾時，請稍後再試。');
    } catch (_) {
      throw const WebSearchException('無法連線至博查搜尋服務，請檢查網路狀態。');
    }

    _checkStatus(response, providerName: '博查');

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const WebSearchException('無法解析博查回傳的搜尋結果。');
    }
    if (decoded is! Map<String, dynamic>) {
      return const [];
    }

    final data = decoded['data'];
    final webPages = (data is Map<String, dynamic>
        ? data['webPages']
        : decoded['webPages']);
    if (webPages is! Map<String, dynamic> || webPages['value'] is! List) {
      return const [];
    }

    final rawList = (webPages['value'] as List<dynamic>).map((entry) {
      if (entry is Map<String, dynamic>) {
        final summary = (entry['summary'] as String?)?.trim() ?? '';
        final snippet = (entry['snippet'] as String?)?.trim() ?? '';
        return <String, dynamic>{
          ...entry,
          '_desc': summary.isNotEmpty ? summary : snippet,
        };
      }
      return entry;
    }).toList();

    return _parseResults(
      rawList,
      titleKey: 'name',
      urlKey: 'url',
      snippetKey: '_desc',
      languageCode: languageCode,
    );
  }

  Future<List<CatalogBook>> _searchZhipu({
    required String apiKey,
    required String query,
    required int maxResults,
    required String languageCode,
  }) async {
    final uri = Uri.parse('https://open.bigmodel.cn/api/paas/v4/web_search');
    final boundedQuery = query.length <= 70 ? query : query.substring(0, 70);
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'search_engine': 'search_std',
              'search_query': boundedQuery,
              'count': maxResults.clamp(1, 10),
            }),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const WebSearchException('智譜聯網搜尋 API 回應逾時，請稍後再試。');
    } catch (_) {
      throw const WebSearchException('無法連線至智譜聯網搜尋服務，請檢查網路狀態。');
    }

    _checkStatus(response, providerName: '智譜聯網');

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const WebSearchException('無法解析智譜聯網回傳的搜尋結果。');
    }
    if (decoded is! Map<String, dynamic>) {
      return const [];
    }

    final rawResults = decoded['search_result'];
    if (rawResults is! List) {
      return const [];
    }

    return _parseResults(
      rawResults,
      titleKey: 'title',
      urlKey: 'link',
      snippetKey: 'content',
      languageCode: languageCode,
    );
  }

  Future<List<CatalogBook>> _searchTavily({
    required String apiKey,
    required String query,
    required int maxResults,
    required String languageCode,
  }) async {
    final uri = Uri.parse('https://api.tavily.com/search');
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'api_key': apiKey,
              'query': query,
              'search_depth': 'basic',
              'max_results': maxResults.clamp(1, 10),
              'include_answer': false,
            }),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const WebSearchException('聯網搜尋 API 回應逾時，請稍後再試。');
    } catch (_) {
      throw const WebSearchException('無法連線至 Tavily 搜尋服務，請檢查網路狀態。');
    }

    _checkStatus(response, providerName: 'Tavily');

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const WebSearchException('無法解析 Tavily 回傳的搜尋結果。');
    }
    if (decoded is! Map<String, dynamic>) {
      return const [];
    }

    final rawResults = decoded['results'];
    if (rawResults is! List) {
      return const [];
    }

    return _parseResults(
      rawResults,
      titleKey: 'title',
      urlKey: 'url',
      snippetKey: 'content',
      languageCode: languageCode,
    );
  }

  Future<List<CatalogBook>> _searchBrave({
    required String apiKey,
    required String query,
    required int maxResults,
    required String languageCode,
  }) async {
    final uri = Uri.https('api.search.brave.com', '/res/v1/web/search', {
      'q': query,
      'count': '${maxResults.clamp(1, 10)}',
    });

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'X-Subscription-Token': apiKey,
              'Accept': 'application/json',
            },
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const WebSearchException('聯網搜尋 API 回應逾時，請稍後再試。');
    } catch (_) {
      throw const WebSearchException('無法連線至 Brave 搜尋服務，請檢查網路狀態。');
    }

    _checkStatus(response, providerName: 'Brave Search');

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const WebSearchException('無法解析 Brave Search 回傳的搜尋結果。');
    }
    if (decoded is! Map<String, dynamic>) {
      return const [];
    }

    final web = decoded['web'];
    if (web is! Map<String, dynamic> || web['results'] is! List) {
      return const [];
    }

    return _parseResults(
      web['results'] as List<dynamic>,
      titleKey: 'title',
      urlKey: 'url',
      snippetKey: 'description',
      languageCode: languageCode,
    );
  }

  void _checkStatus(http.Response response, {required String providerName}) {
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw WebSearchException(
        '$providerName API Key 驗證失敗或權限不足（HTTP ${response.statusCode}）。',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode == 429) {
      throw WebSearchException(
        '$providerName 搜尋次數已達上限，請稍後再試（HTTP 429）。',
        statusCode: 429,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WebSearchException(
        '$providerName 服務回傳錯誤（HTTP ${response.statusCode}）。',
        statusCode: response.statusCode,
      );
    }
  }

  List<CatalogBook> _parseResults(
    List<dynamic> rawResults, {
    required String titleKey,
    required String urlKey,
    required String snippetKey,
    required String languageCode,
  }) {
    final seenUrls = <String>{};
    final items = <CatalogBook>[];

    for (final raw in rawResults) {
      if (raw is! Map<String, dynamic>) {
        continue;
      }
      final rawUrl = (raw[urlKey] as String?)?.trim() ?? '';
      if (rawUrl.isEmpty) {
        continue;
      }

      Uri uri;
      try {
        uri = validateRemotePublicHttpsUri(rawUrl, label: '公開網頁');
      } on AiException {
        continue;
      }

      if (isNonBookHost(uri.host)) {
        continue;
      }

      final lowerPath = uri.path.toLowerCase();
      if (_ignoredBinaryExtensions.any(lowerPath.endsWith)) {
        continue;
      }

      final normalizedUrl = uri.toString();
      if (!seenUrls.add(normalizedUrl)) {
        continue;
      }

      final rawTitle = AiStructurer.sanitizeTitle(
        (raw[titleKey] as String?) ?? '',
      );
      final title = SearchRelevance.stripSiteTitleSuffix(rawTitle);
      if (title.isEmpty) {
        continue;
      }
      final snippet = AiStructurer.sanitizeTitle(
        (raw[snippetKey] as String?) ?? '',
      );

      final isEpub = lowerPath.endsWith('.epub');
      final isTxt = lowerPath.endsWith('.txt');

      items.add(
        CatalogBook(
          catalogId: 'web_discovery',
          externalId: normalizedUrl,
          title: title,
          authors: const [],
          languages: [languageCode],
          // Arbitrary public web results always require Class B user rights
          // attestation before extraction.
          copyright: null,
          epubUrl: isEpub ? normalizedUrl : null,
          textUrl: isTxt ? normalizedUrl : null,
          webUrl: normalizedUrl,
          description: snippet,
          discoveredByAi: true,
          sourceUrl: normalizedUrl,
          sourceName: uri.host,
        ),
      );
    }

    return items;
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

import 'package:flutter/foundation.dart';

import '../data/remote/ai_client.dart';
import '../data/remote/catalog_registry.dart';
import '../data/remote/web_search_client.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/catalog_book.dart';
import '../domain/services/catalog_client.dart';
import 'settings_controller.dart';

/// Manages unified multi-catalog and AI-assisted book discovery state
/// independently from Library and Reader state so search loading/errors never
/// clobber other screens.
class CatalogSearchController extends ChangeNotifier {
  CatalogSearchController({
    required CatalogRegistry registry,
    this._aiStructurer,
    this._webSearchClient,
  }) : _registry = registry,
       _activeCatalogId = registry.defaultClient.catalogId;

  final CatalogRegistry _registry;
  final AiStructurer? _aiStructurer;
  final WebSearchApiClient? _webSearchClient;

  String _activeCatalogId;
  String? _sourceFilter;
  String _query = '';
  String? _languageFilter = 'zh';
  List<CatalogBook> _results = const [];
  final Map<String, String?> _nextCursors = <String, String?>{};
  bool _isSearching = false;
  bool _isLoadingMore = false;
  bool _usedAiDiscovery = false;
  String? _aiSummaryHint;
  String? _aiConsentRequiredHost;
  String? _partialWarning;
  String? _error;
  int _requestToken = 0;
  bool _disposed = false;

  List<CatalogClient> get availableCatalogs => _registry.clients;
  CatalogClient get activeCatalog =>
      _registry.byId(_activeCatalogId) ?? _registry.defaultClient;
  String? get sourceFilter => _sourceFilter;
  String get query => _query;
  String? get languageFilter => _languageFilter;
  List<CatalogBook> get results => List<CatalogBook>.unmodifiable(_results);
  List<CatalogBook> get filteredResults {
    if (_sourceFilter == null) {
      return results;
    }
    if (_sourceFilter == 'archive_group') {
      return List<CatalogBook>.unmodifiable(
        _results.where(
          (item) =>
              item.catalogId == 'internet_archive' ||
              item.catalogId == 'gutenberg',
        ),
      );
    }
    return List<CatalogBook>.unmodifiable(
      _results.where((item) => item.catalogId == _sourceFilter),
    );
  }

  bool get hasMore => _nextCursors.values.any((c) => c != null && c.isNotEmpty);
  bool get isSearching => _isSearching;
  bool get isLoadingMore => _isLoadingMore;
  bool get usedAiDiscovery => _usedAiDiscovery;
  String? get aiSummaryHint => _aiSummaryHint;
  String? get aiConsentRequiredHost => _aiConsentRequiredHost;
  String? get partialWarning => _partialWarning;
  String? get error => _error;

  void selectCatalog(String catalogId) {
    if (_activeCatalogId == catalogId || _registry.byId(catalogId) == null) {
      return;
    }
    _activeCatalogId = catalogId;
    clear();
  }

  void setSourceFilter(String? sourceId) {
    if (_sourceFilter == sourceId) {
      return;
    }
    _sourceFilter = sourceId;
    _safeNotify();
  }

  void setLanguageFilter(String? languageCode) {
    if (_languageFilter == languageCode) {
      return;
    }
    _languageFilter = languageCode;
    // Invalidate any in-flight requests and previous language's pagination cursors.
    _requestToken++;
    _nextCursors.clear();
    _isSearching = false;
    _isLoadingMore = false;
    _safeNotify();
  }

  void clearAiConsentPrompt() {
    if (_aiConsentRequiredHost != null) {
      _aiConsentRequiredHost = null;
      _safeNotify();
    }
  }

  /// Detects whether [raw] looks like a web URL pasted directly by the user.
  static bool looksLikeUrl(String raw) {
    final trimmed = raw.trim().toLowerCase();
    return trimmed.startsWith('https://') ||
        trimmed.startsWith('http://') ||
        trimmed.startsWith('www.');
  }

  /// Searches all registered public-domain catalogs in parallel (with per-source
  /// error isolation), or creates a direct public web candidate if [query] is a
  /// pasted URL.
  Future<void> search(
    String query, {
    bool preferTraditional = true,
    SettingsController? settingsController,
  }) async {
    final token = ++_requestToken;
    _query = query.trim();
    _isSearching = true;
    _isLoadingMore = false;
    _usedAiDiscovery = false;
    _aiSummaryHint = null;
    _aiConsentRequiredHost = null;
    _partialWarning = null;
    _error = null;
    _nextCursors.clear();
    _safeNotify();

    try {
      if (looksLikeUrl(_query)) {
        _handleDirectUrlQuery(_query, token: token);
        return;
      }

      final outcome = await _searchCatalogsParallel(
        query: _query,
        languageCode: _languageFilter,
      );
      if (token != _requestToken || _disposed) {
        return;
      }

      _results = _dedupeAndRank(outcome.items);
      _nextCursors
        ..clear()
        ..addAll(outcome.nextCursors);

      if (_results.isEmpty && outcome.errors.isNotEmpty) {
        _error = _formatCatalogFailureMessage(
          outcome: outcome,
          preferTraditional: preferTraditional,
          settingsController: settingsController,
          aiPlan: null,
          canUseWebSearchApi: false,
        );
      } else if (outcome.errors.isNotEmpty) {
        _partialWarning = _localizeCatalogWarning(
          outcome.errors.first,
          preferTraditional: preferTraditional,
        );
      }
    } catch (e) {
      if (token != _requestToken || _disposed) {
        return;
      }
      _error = preferTraditional ? '搜尋失敗：$e' : '搜索失败：$e';
    } finally {
      if (token == _requestToken && !_disposed) {
        _isSearching = false;
        _safeNotify();
      }
    }
  }

  /// Dual-mode AI-assisted discovery:
  /// - Performs a synchronous Apple 5.1.2(i) host consent pre-check BEFORE
  ///   starting network I/O so the consent dialog pops up immediately instead of
  ///   waiting for overseas catalog timeouts.
  /// - Queries public-domain catalogs in parallel with BYOK AI query planning
  ///   (including native web search for Qwen / Zhipu GLM / Kimi / Perplexity /
  ///   OpenRouter `:online`) and optional Search APIs (Bocha / Zhipu / Tavily /
  ///   Brave).
  Future<void> searchWithAi({
    required String query,
    required SettingsController settingsController,
    required bool preferTraditional,
  }) async {
    final trimmed = query.trim();
    final settings = settingsController.settings;
    final canUseAi =
        trimmed.isNotEmpty &&
        !looksLikeUrl(trimmed) &&
        settings.aiEnabled &&
        settingsController.hasApiKey &&
        _aiStructurer != null;
    final canUseWebSearchApi =
        trimmed.isNotEmpty &&
        !looksLikeUrl(trimmed) &&
        settings.webSearchProvider != WebSearchProvider.none &&
        settingsController.hasSearchApiKey &&
        _webSearchClient != null;

    if (!canUseAi && !canUseWebSearchApi) {
      return search(
        trimmed,
        preferTraditional: preferTraditional,
        settingsController: settingsController,
      );
    }

    // Synchronous Apple 5.1.2(i) host consent pre-check BEFORE firing any
    // catalog network request so the user sees the consent prompt immediately.
    if (canUseAi) {
      try {
        final uri = validateRemoteAiBaseUrl(settings.aiBaseUrl);
        final targetHost = uri.host.toLowerCase();
        if (settings.aiConsentedHost == null ||
            settings.aiConsentedHost!.trim().toLowerCase() != targetHost) {
          _query = trimmed;
          _error = null;
          _partialWarning = null;
          _aiConsentRequiredHost = targetHost;
          _isSearching = false;
          _safeNotify();
          return;
        }
      } on AiException catch (e) {
        _query = trimmed;
        _error = e.message;
        _isSearching = false;
        _safeNotify();
        return;
      }
    }

    final token = ++_requestToken;
    _query = trimmed;
    _isSearching = true;
    _isLoadingMore = false;
    _usedAiDiscovery = false;
    _aiSummaryHint = null;
    _aiConsentRequiredHost = null;
    _partialWarning = null;
    _error = null;
    _nextCursors.clear();
    _safeNotify();

    try {
      final apiKey = canUseAi ? await settingsController.readApiKey() : null;
      if (token != _requestToken || _disposed) {
        return;
      }
      final hasLiveAiKey =
          canUseAi && apiKey != null && apiKey.trim().isNotEmpty;

      // Kick off immediate catalog search in parallel with AI query planning.
      final baseCatalogFuture = _searchCatalogsParallel(
        query: trimmed,
        languageCode: _languageFilter,
      );

      AiBookSearchPlan? plan;
      String? aiWarning;
      if (hasLiveAiKey) {
        try {
          plan = await _aiStructurer.planBookSearch(
            baseUrl: settings.aiBaseUrl,
            apiKey: apiKey,
            model: settings.aiModel,
            consentedHost: settings.aiConsentedHost,
            userQuery: trimmed,
            preferTraditionalChinese: preferTraditional,
          );
        } on AiConsentRequiredException catch (e) {
          _aiConsentRequiredHost = e.targetHost;
          return;
        } on AiException catch (e) {
          aiWarning = e.message;
        } catch (_) {
          aiWarning = preferTraditional
              ? 'AI 找書規劃暫時無法連線，已為您檢索其他來源。'
              : 'AI 找书规划暂时无法连接，已为您检索其他来源。';
        }
      }

      // Run optional external Search API (Bocha / Zhipu / Tavily / Brave) in
      // parallel with remaining catalog requests, even if LLM planning failed
      // or LLM was left disabled.
      Future<({List<CatalogBook> items, String? error})>? webSearchFuture;
      if (canUseWebSearchApi) {
        final searchKey = await settingsController.readSearchApiKey();
        if (token != _requestToken || _disposed) {
          return;
        }
        if (searchKey != null && searchKey.trim().isNotEmpty) {
          final webQuery = (plan != null && plan.searchQueries.isNotEmpty)
              ? plan.searchQueries.first
              : trimmed;
          final suffix = preferTraditional ? '全文 閱讀' : '全文 阅读';
          webSearchFuture = _webSearchClient
              .search(
                provider: settings.webSearchProvider,
                apiKey: searchKey,
                query: '$webQuery $suffix',
                languageCode: preferTraditional ? 'zh-Hant' : 'zh-Hans',
              )
              .then((hits) => (items: hits, error: null as String?))
              .catchError(
                (Object e) => (
                  items: const <CatalogBook>[],
                  error: e is WebSearchException
                      ? e.message
                      : (preferTraditional ? '聯網搜尋服務暫時無法使用。' : '联网搜索服务暂时无法使用。'),
                ),
              );
        }
      }

      final baseOutcome = await baseCatalogFuture;
      final webSearchOutcome = webSearchFuture == null
          ? null
          : await webSearchFuture;
      if (token != _requestToken || _disposed) {
        return;
      }

      final combined = <CatalogBook>[...baseOutcome.items];
      final cursors = Map<String, String?>.from(baseOutcome.nextCursors);

      if (plan != null) {
        _usedAiDiscovery = true;
        if (plan.summaryHint.isNotEmpty) {
          _aiSummaryHint = plan.summaryHint;
        } else if (plan.searchQueries.isNotEmpty) {
          final joined = plan.searchQueries.take(3).join(' / ');
          _aiSummaryHint = preferTraditional
              ? 'AI 已展開檢索詞：$joined'
              : 'AI 已展开检索词：$joined';
        }

        // 1. Add validated native web-search candidates (Qwen / Zhipu / Kimi /
        //    Perplexity / OpenRouter :online).
        for (final candidate in plan.webCandidates) {
          combined.add(_toWebDiscoveryBook(candidate, preferTraditional));
        }

        // 2. Run up to 2 expanded canonical queries across catalogs ONLY if at
        //    least one catalog was reachable in the initial round (avoids
        //    doubling timeout latency when overseas catalogs are blocked).
        final extraQueries = plan.searchQueries
            .where((q) => q.toLowerCase() != trimmed.toLowerCase())
            .take(2)
            .toList();

        if (extraQueries.isNotEmpty && baseOutcome.succeededCount > 0) {
          final extraOutcomes = await Future.wait(
            extraQueries.map(
              (q) => _searchCatalogsParallel(
                query: q,
                languageCode: _languageFilter,
              ),
            ),
          );
          if (token != _requestToken || _disposed) {
            return;
          }
          for (final extra in extraOutcomes) {
            combined.addAll(
              extra.items.map((item) => item.copyWith(discoveredByAi: true)),
            );
          }
        }
      }

      if (webSearchOutcome != null && webSearchOutcome.items.isNotEmpty) {
        _usedAiDiscovery = true;
        combined.addAll(webSearchOutcome.items);
      }

      _results = _dedupeAndRank(combined);
      _nextCursors
        ..clear()
        ..addAll(cursors);

      final nonCatalogWarnings = <String>[
        ?aiWarning,
        if (webSearchOutcome?.error != null) webSearchOutcome!.error!,
      ];

      if (_results.isEmpty) {
        if (nonCatalogWarnings.isNotEmpty) {
          _error = nonCatalogWarnings.first;
        } else if (baseOutcome.errors.isNotEmpty) {
          _error = _formatCatalogFailureMessage(
            outcome: baseOutcome,
            preferTraditional: preferTraditional,
            settingsController: settingsController,
            aiPlan: plan,
            canUseWebSearchApi: canUseWebSearchApi,
          );
        }
      } else if (nonCatalogWarnings.isNotEmpty) {
        _partialWarning = nonCatalogWarnings.first;
      } else if (baseOutcome.errors.isNotEmpty &&
          baseOutcome.succeededCount > 0) {
        _partialWarning = _localizeCatalogWarning(
          baseOutcome.errors.first,
          preferTraditional: preferTraditional,
        );
      }
    } catch (e) {
      if (token != _requestToken || _disposed) {
        return;
      }
      _error = preferTraditional ? 'AI 找書失敗：$e' : 'AI 找书失败：$e';
    } finally {
      if (token == _requestToken && !_disposed) {
        _isSearching = false;
        _safeNotify();
      }
    }
  }

  Future<void> loadMore() async {
    if (_isSearching || _isLoadingMore || !hasMore) {
      return;
    }
    final token = _requestToken;
    final pendingCursors = Map<String, String>.fromEntries(
      _nextCursors.entries
          .where((e) => e.value != null && e.value!.isNotEmpty)
          .where((e) => _sourceFilter == null || e.key == _sourceFilter)
          .map((e) => MapEntry(e.key, e.value!)),
    );
    if (pendingCursors.isEmpty) {
      return;
    }

    _isLoadingMore = true;
    _error = null;
    _safeNotify();

    try {
      final futures = pendingCursors.entries.map((entry) async {
        final client = _registry.byId(entry.key);
        if (client == null) {
          return (
            catalogId: entry.key,
            result: null as CatalogSearchResult?,
            error: null as String?,
          );
        }
        try {
          final res = await client.search(
            query: _query,
            languageCode: _languageFilter,
            cursor: entry.value,
          );
          return (catalogId: entry.key, result: res, error: null as String?);
        } on CatalogException catch (e) {
          return (
            catalogId: entry.key,
            result: null as CatalogSearchResult?,
            error: e.message,
          );
        } catch (e) {
          return (
            catalogId: entry.key,
            result: null as CatalogSearchResult?,
            error: '載入更多結果失敗：$e',
          );
        }
      });

      final responses = await Future.wait(futures);
      if (token != _requestToken || _disposed) {
        return;
      }

      final nextItems = <CatalogBook>[..._results];
      final errors = <String>[];
      var addedAny = false;
      for (final res in responses) {
        if (res.result != null) {
          nextItems.addAll(res.result!.items);
          _nextCursors[res.catalogId] = res.result!.hasMore
              ? res.result!.nextCursor
              : null;
          if (res.result!.items.isNotEmpty) {
            addedAny = true;
          }
        } else {
          _nextCursors[res.catalogId] = null;
          if (res.error != null) {
            errors.add(res.error!);
          }
        }
      }

      _results = _dedupeAndRank(nextItems);
      if (!addedAny && errors.isNotEmpty) {
        _error = errors.first;
      }
    } finally {
      if (token == _requestToken && !_disposed) {
        _isLoadingMore = false;
        _safeNotify();
      }
    }
  }

  void clear() {
    _requestToken++;
    _query = '';
    _results = const [];
    _nextCursors.clear();
    _isSearching = false;
    _isLoadingMore = false;
    _usedAiDiscovery = false;
    _aiSummaryHint = null;
    _aiConsentRequiredHost = null;
    _partialWarning = null;
    _error = null;
    _safeNotify();
  }

  void clearError() {
    if (_error != null || _partialWarning != null) {
      _error = null;
      _partialWarning = null;
      _safeNotify();
    }
  }

  void _handleDirectUrlQuery(String rawInput, {required int token}) {
    final normalizedInput = rawInput.toLowerCase().startsWith('www.')
        ? 'https://$rawInput'
        : rawInput;
    Uri uri;
    try {
      uri = validateRemotePublicHttpsUri(normalizedInput, label: '公開網頁');
    } on AiException catch (e) {
      if (token == _requestToken && !_disposed) {
        _results = const [];
        _error = e.message;
      }
      return;
    }

    final normalizedUrl = uri.toString();
    final lowerPath = uri.path.toLowerCase();
    final rawSlug = uri.pathSegments.isNotEmpty
        ? Uri.decodeComponent(uri.pathSegments.last)
        : uri.host;
    final cleanTitle = rawSlug
        .replaceAll(RegExp(r'\.(html?|epub|txt)$', caseSensitive: false), '')
        .trim();

    if (token == _requestToken && !_disposed) {
      _results = [
        CatalogBook(
          catalogId: 'web_discovery',
          externalId: normalizedUrl,
          title: cleanTitle.isEmpty ? uri.host : cleanTitle,
          authors: const [],
          languages: [_languageFilter ?? 'zh'],
          copyright: null,
          epubUrl: lowerPath.endsWith('.epub') ? normalizedUrl : null,
          textUrl: lowerPath.endsWith('.txt') ? normalizedUrl : null,
          webUrl: normalizedUrl,
          description: normalizedUrl,
          discoveredByAi: false,
          sourceUrl: normalizedUrl,
          sourceName: uri.host,
        ),
      ];
    }
  }

  Future<
    ({
      List<CatalogBook> items,
      Map<String, String?> nextCursors,
      List<String> errors,
      int succeededCount,
    })
  >
  _searchCatalogsParallel({
    required String query,
    required String? languageCode,
  }) async {
    final clients = _registry.clients;
    final futures = clients.map((client) async {
      try {
        final result = await client.search(
          query: query,
          languageCode: languageCode,
        );
        return (
          catalogId: client.catalogId,
          result: result,
          error: null as String?,
        );
      } on CatalogException catch (e) {
        return (
          catalogId: client.catalogId,
          result: null as CatalogSearchResult?,
          error: e.message,
        );
      } catch (e) {
        return (
          catalogId: client.catalogId,
          result: null as CatalogSearchResult?,
          error: '${client.displayName} 查詢失敗：$e',
        );
      }
    });

    final outcomes = await Future.wait(futures);
    final items = <CatalogBook>[];
    final nextCursors = <String, String?>{};
    final errors = <String>[];
    var succeededCount = 0;

    for (final outcome in outcomes) {
      if (outcome.result != null) {
        succeededCount++;
        items.addAll(outcome.result!.items);
        if (outcome.result!.hasMore &&
            outcome.result!.nextCursor != null &&
            outcome.result!.nextCursor!.isNotEmpty) {
          nextCursors[outcome.catalogId] = outcome.result!.nextCursor;
        }
      } else if (outcome.error != null) {
        errors.add(outcome.error!);
      }
    }

    return (
      items: items,
      nextCursors: nextCursors,
      errors: errors,
      succeededCount: succeededCount,
    );
  }

  static String _formatCatalogFailureMessage({
    required ({
      List<CatalogBook> items,
      Map<String, String?> nextCursors,
      List<String> errors,
      int succeededCount,
    })
    outcome,
    required bool preferTraditional,
    required SettingsController? settingsController,
    required AiBookSearchPlan? aiPlan,
    required bool canUseWebSearchApi,
  }) {
    final firstError = outcome.errors.isNotEmpty ? outcome.errors.first : '';
    final isTimeoutOrNetwork =
        firstError.contains('逾時') ||
        firstError.contains('連線') ||
        firstError.contains('超时') ||
        firstError.contains('连接');

    if (settingsController != null && settingsController.hasApiKeyButDisabled) {
      return preferTraditional
          ? '公版書庫連線逾時，且偵測到您已儲存 API Key 但尚未開啟「啟用 BYOK AI」開關；請前往「設定」開啟開關後重試。'
          : '海外公版书库连接超时，且检测到您已保存 API Key 但尚未开启“启用 BYOK AI”开关；请前往“设置”开启开关后重试。';
    }

    if (outcome.succeededCount == 0 && isTimeoutOrNetwork) {
      if (aiPlan != null &&
          !aiPlan.usedNativeWebSearch &&
          !canUseWebSearchApi) {
        final modelName = settingsController?.settings.aiModel ?? '';
        return preferTraditional
            ? 'AI 已展開檢索詞，但海外公版書庫在目前網路逾時，且模型（$modelName）不含內建聯網搜尋。建議在「設定」加配「博查／智譜／Tavily」搜尋 API，或改用支援原生聯網的模型（通義千問／智譜 GLM／Kimi／Perplexity），也可直接貼上公開 https:// 連結匯入。'
            : 'AI 已展开检索词，但海外公版书库在当前网络超时，且模型（$modelName）不含内置联网搜索。建议在“设置”加配“博查 / 智谱 / Tavily”搜索 API，或改用支持原生联网的模型（通义千问 / 智谱 GLM / Kimi / Perplexity），也可直接粘贴公开 https:// 链接导入。';
      }
      return preferTraditional
          ? '海外公版書庫（維基文庫／Internet Archive／Gutenberg）連線逾時。若目前網路無法直連海外站點，請前往「設定」啟用支援原生聯網的 AI（通義千問／智譜 GLM／Kimi）或博查／智譜搜尋 API，亦可直接貼上公開 https:// 網頁連結匯入。'
          : '海外公版书库（维基文库 / Internet Archive / Gutenberg）连接超时。若当前网络无法直连海外站点，请前往“设置”启用支持原生联网的 AI（通义千问 / 智谱 GLM / Kimi）或博查 / 智谱搜索 API，也可直接粘贴公开 https:// 网页链接导入。';
    }

    return _localizeCatalogWarning(
      firstError,
      preferTraditional: preferTraditional,
    );
  }

  static String _localizeCatalogWarning(
    String message, {
    required bool preferTraditional,
  }) {
    if (preferTraditional) {
      return message;
    }
    return message
        .replaceAll('維基文庫', '维基文库')
        .replaceAll('查詢逾時', '查询超时')
        .replaceAll('請稍後再試', '请稍后再试')
        .replaceAll('無法連線至', '无法连接至')
        .replaceAll('回應錯誤', '响应错误')
        .replaceAll('回傳格式異常', '返回格式异常')
        .replaceAll('回傳結構無效', '返回结构无效')
        .replaceAll('公版書目錄', '公版书目录')
        .replaceAll('查詢失敗', '查询失败');
  }

  static CatalogBook _toWebDiscoveryBook(
    AiDiscoveredWebCandidate candidate,
    bool preferTraditional,
  ) {
    final uri = Uri.parse(candidate.url);
    final lowerPath = uri.path.toLowerCase();
    return CatalogBook(
      catalogId: 'web_discovery',
      externalId: candidate.url,
      title: candidate.title,
      authors: candidate.author.isEmpty ? const [] : [candidate.author],
      languages: [preferTraditional ? 'zh-Hant' : 'zh-Hans'],
      copyright: null,
      epubUrl: lowerPath.endsWith('.epub') ? candidate.url : null,
      textUrl: lowerPath.endsWith('.txt') ? candidate.url : null,
      webUrl: candidate.url,
      description: candidate.description,
      discoveredByAi: true,
      sourceUrl: candidate.url,
      sourceName: uri.host,
    );
  }

  static List<CatalogBook> _dedupeAndRank(List<CatalogBook> input) {
    final seenKeys = <String>{};
    final seenUrls = <String>{};
    final deduped = <CatalogBook>[];
    for (final item in input) {
      if (!seenKeys.add(item.sourceKey)) {
        continue;
      }
      final urlKey = item.webUrl?.trim().toLowerCase();
      if (urlKey != null && urlKey.isNotEmpty && !seenUrls.add(urlKey)) {
        continue;
      }
      deduped.add(item);
    }

    // Preserve deterministic catalog order: Wikisource -> Internet Archive ->
    // Gutenberg -> Web Discovery (keeping relative relevance within each group).
    int priorityOf(CatalogBook book) {
      return switch (book.catalogId) {
        'wikisource' => 0,
        'internet_archive' => 1,
        'gutenberg' => 2,
        'web_discovery' => 3,
        _ => 4,
      };
    }

    final indexed = [
      for (var i = 0; i < deduped.length; i++) (index: i, book: deduped[i]),
    ];
    indexed.sort((a, b) {
      final p = priorityOf(a.book).compareTo(priorityOf(b.book));
      if (p != 0) {
        return p;
      }
      return a.index.compareTo(b.index);
    });

    return [for (final e in indexed) e.book];
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

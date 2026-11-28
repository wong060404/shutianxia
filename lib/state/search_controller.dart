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
  Future<void> search(String query) async {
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
        _error = outcome.errors.first;
      } else if (outcome.errors.isNotEmpty) {
        _partialWarning = outcome.errors.first;
      }
    } catch (e) {
      if (token != _requestToken || _disposed) {
        return;
      }
      _error = '搜尋失敗：$e';
    } finally {
      if (token == _requestToken && !_disposed) {
        _isSearching = false;
        _safeNotify();
      }
    }
  }

  /// Dual-mode AI-assisted discovery:
  /// - Always queries fast public-domain catalogs (Wikisource / IA / Gutenberg)
  ///   so results arrive immediately even if one catalog or AI errors out.
  /// - When BYOK AI is enabled & configured, expands natural-language / 繁簡
  ///   queries via [AiStructurer.planBookSearch] (respecting Apple 5.1.2(i)
  ///   explicit host consent), collects verified web candidates from native
  ///   web-search models, and optionally calls Tavily / Brave Search API.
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

    if (!canUseAi) {
      return search(trimmed);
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
      final apiKey = await settingsController.readApiKey();
      if (token != _requestToken || _disposed) {
        return;
      }
      if (apiKey == null || apiKey.trim().isEmpty) {
        // Fallback smoothly to normal multi-catalog search.
        final fallback = await _searchCatalogsParallel(
          query: trimmed,
          languageCode: _languageFilter,
        );
        if (token != _requestToken || _disposed) {
          return;
        }
        _results = _dedupeAndRank(fallback.items);
        _nextCursors
          ..clear()
          ..addAll(fallback.nextCursors);
        if (_results.isEmpty && fallback.errors.isNotEmpty) {
          _error = fallback.errors.first;
        }
        return;
      }

      // Kick off immediate catalog search in parallel with AI query planning.
      final baseCatalogFuture = _searchCatalogsParallel(
        query: trimmed,
        languageCode: _languageFilter,
      );

      AiBookSearchPlan? plan;
      String? aiWarning;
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
      } on AiException catch (e) {
        aiWarning = e.message;
      } catch (_) {
        aiWarning = 'AI 找書規劃暫時無法連線，已為您顯示公版書庫結果。';
      }

      final baseOutcome = await baseCatalogFuture;
      if (token != _requestToken || _disposed) {
        return;
      }

      final combined = <CatalogBook>[...baseOutcome.items];
      final warnings = <String>[...baseOutcome.errors, ?aiWarning];
      final cursors = Map<String, String?>.from(baseOutcome.nextCursors);

      if (plan != null) {
        _usedAiDiscovery = true;
        if (plan.summaryHint.isNotEmpty) {
          _aiSummaryHint = plan.summaryHint;
        }

        // 1. Add validated native web-search candidates (e.g. Perplexity / :online).
        for (final candidate in plan.webCandidates) {
          combined.add(_toWebDiscoveryBook(candidate, preferTraditional));
        }

        // 2. Run up to 2 expanded canonical queries across catalogs in parallel.
        final extraQueries = plan.searchQueries
            .where((q) => q.toLowerCase() != trimmed.toLowerCase())
            .take(2)
            .toList();

        if (extraQueries.isNotEmpty) {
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

        // 3. Optional external Search API (Tavily / Brave) for non-browsing models.
        if (settings.webSearchProvider != WebSearchProvider.none &&
            settingsController.hasSearchApiKey &&
            _webSearchClient != null) {
          final searchKey = await settingsController.readSearchApiKey();
          if (token != _requestToken || _disposed) {
            return;
          }
          if (searchKey != null && searchKey.trim().isNotEmpty) {
            final webQuery = plan.searchQueries.isNotEmpty
                ? plan.searchQueries.first
                : trimmed;
            try {
              final webHits = await _webSearchClient.search(
                provider: settings.webSearchProvider,
                apiKey: searchKey,
                query: '$webQuery 全文 閱讀',
                languageCode: preferTraditional ? 'zh-Hant' : 'zh-Hans',
              );
              if (token != _requestToken || _disposed) {
                return;
              }
              combined.addAll(webHits);
            } on WebSearchException catch (e) {
              warnings.add(e.message);
            }
          }
        }
      }

      _results = _dedupeAndRank(combined);
      _nextCursors
        ..clear()
        ..addAll(cursors);

      if (_results.isEmpty && warnings.isNotEmpty) {
        _error = warnings.first;
      } else if (warnings.isNotEmpty) {
        _partialWarning = warnings.first;
      }
    } catch (e) {
      if (token != _requestToken || _disposed) {
        return;
      }
      _error = 'AI 找書失敗：$e';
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

    for (final outcome in outcomes) {
      if (outcome.result != null) {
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

    return (items: items, nextCursors: nextCursors, errors: errors);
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

import 'package:flutter/foundation.dart';

import '../data/remote/catalog_registry.dart';
import '../domain/models/catalog_book.dart';
import '../domain/services/catalog_client.dart';

/// Manages public-domain catalog search state independently from Library and
/// Reader state so search errors/loading never clobber other screens.
class CatalogSearchController extends ChangeNotifier {
  CatalogSearchController({required CatalogRegistry registry})
    : _registry = registry,
      _activeCatalogId = registry.defaultClient.catalogId;

  final CatalogRegistry _registry;
  String _activeCatalogId;
  String _query = '';
  String? _languageFilter = 'zh';
  List<CatalogBook> _results = const [];
  String? _nextCursor;
  bool _hasMore = false;
  bool _isSearching = false;
  bool _isLoadingMore = false;
  String? _error;
  int _requestToken = 0;

  List<CatalogClient> get availableCatalogs => _registry.clients;
  CatalogClient get activeCatalog =>
      _registry.byId(_activeCatalogId) ?? _registry.defaultClient;
  String get query => _query;
  String? get languageFilter => _languageFilter;
  List<CatalogBook> get results => List<CatalogBook>.unmodifiable(_results);
  bool get hasMore => _hasMore;
  bool get isSearching => _isSearching;
  bool get isLoadingMore => _isLoadingMore;
  String? get error => _error;

  void selectCatalog(String catalogId) {
    if (_activeCatalogId == catalogId || _registry.byId(catalogId) == null) {
      return;
    }
    _activeCatalogId = catalogId;
    clear();
  }

  void setLanguageFilter(String? languageCode) {
    if (_languageFilter == languageCode) {
      return;
    }
    _languageFilter = languageCode;
    // Invalidate any in-flight requests and previous language's pagination cursor.
    _requestToken++;
    _nextCursor = null;
    _hasMore = false;
    _isSearching = false;
    _isLoadingMore = false;
    notifyListeners();
  }

  Future<void> search(String query) async {
    final token = ++_requestToken;
    _query = query.trim();
    _isSearching = true;
    _isLoadingMore = false;
    _error = null;
    notifyListeners();

    try {
      final response = await activeCatalog.search(
        query: _query,
        languageCode: _languageFilter,
      );
      if (token != _requestToken) {
        return;
      }
      _results = response.items;
      _hasMore = response.hasMore;
      _nextCursor = response.nextCursor;
    } on CatalogException catch (e) {
      if (token != _requestToken) {
        return;
      }
      _error = e.message;
    } catch (e) {
      if (token != _requestToken) {
        return;
      }
      _error = '搜尋失敗：$e';
    } finally {
      if (token == _requestToken) {
        _isSearching = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMore() async {
    if (_isSearching || _isLoadingMore || !_hasMore || _nextCursor == null) {
      return;
    }
    final token = _requestToken;
    final cursor = _nextCursor;
    _isLoadingMore = true;
    _error = null;
    notifyListeners();

    try {
      final response = await activeCatalog.search(
        query: _query,
        languageCode: _languageFilter,
        cursor: cursor,
      );
      if (token != _requestToken) {
        return;
      }
      _results = [..._results, ...response.items];
      _hasMore = response.hasMore;
      _nextCursor = response.nextCursor;
    } on CatalogException catch (e) {
      if (token != _requestToken) {
        return;
      }
      _error = e.message;
    } catch (e) {
      if (token != _requestToken) {
        return;
      }
      _error = '載入更多結果失敗：$e';
    } finally {
      if (token == _requestToken) {
        _isLoadingMore = false;
        notifyListeners();
      }
    }
  }

  void clear() {
    _requestToken++;
    _query = '';
    _results = const [];
    _nextCursor = null;
    _hasMore = false;
    _isSearching = false;
    _isLoadingMore = false;
    _error = null;
    notifyListeners();
  }

  void clearError() {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }
}

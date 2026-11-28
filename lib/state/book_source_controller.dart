import 'package:flutter/foundation.dart';

import '../data/booksource/book_source_client.dart';
import '../data/booksource/book_source_repository.dart';
import '../domain/booksource/book_source_model.dart';

/// Manages the bundled Legado (`shuyuan`) built-in book sources, user
/// enable/disable toggles, and live source-first search execution.
class BookSourceController extends ChangeNotifier {
  BookSourceController({
    BookSourceRepository? repository,
    BookSourceClient? client,
  }) : _repository = repository ?? BookSourceRepository(),
       _client = client ?? BookSourceClient(),
       _ownsClient = client == null;

  final BookSourceRepository _repository;
  final BookSourceClient _client;
  final bool _ownsClient;

  List<LegadoBookSource> _sources = const [];
  final Map<String, LegadoBookSource> _byId = <String, LegadoBookSource>{};
  Set<String> _disabledIds = <String>{};
  Set<String> _enabledOverrides = <String>{};
  bool _initialized = false;
  bool _disposed = false;

  BookSourceClient get client => _client;
  bool get isInitialized => _initialized;
  List<LegadoBookSource> get allSources => List.unmodifiable(_sources);
  int get totalCount => _sources.length;

  List<LegadoBookSource> get executableSources =>
      List.unmodifiable(_sources.where((s) => s.isExecutable));

  int get executableCount => _sources.where((s) => s.isExecutable).length;

  List<LegadoBookSource> get enabledExecutableSources => List.unmodifiable(
    _sources.where((s) => s.isExecutable && isSourceEnabled(s)),
  );

  int get enabledExecutableCount =>
      _sources.where((s) => s.isExecutable && isSourceEnabled(s)).length;

  bool isSourceEnabled(LegadoBookSource source) {
    if (_disabledIds.contains(source.id)) {
      return false;
    }
    if (_enabledOverrides.contains(source.id)) {
      return true;
    }
    return source.enabledByDefault;
  }

  LegadoBookSource? findById(String sourceId) => _byId[sourceId.trim()];

  Future<void> initialize() async {
    final loaded = await _repository.loadBuiltInSources();
    final toggles = await _repository.loadUserToggles();
    if (_disposed) {
      return;
    }
    _sources = loaded;
    _byId
      ..clear()
      ..addEntries(loaded.map((s) => MapEntry(s.id, s)));
    _disabledIds = toggles.disabledIds;
    _enabledOverrides = toggles.enabledOverrides;
    _initialized = true;
    _safeNotify();
  }

  Future<void> setSourceEnabled(String sourceId, bool enabled) async {
    final id = sourceId.trim();
    if (!_byId.containsKey(id)) {
      return;
    }
    if (enabled) {
      _disabledIds.remove(id);
      _enabledOverrides.add(id);
    } else {
      _enabledOverrides.remove(id);
      _disabledIds.add(id);
    }
    _safeNotify();
    await _repository.saveUserToggles(
      disabledIds: _disabledIds,
      enabledOverrides: _enabledOverrides,
    );
  }

  Future<void> enableAllExecutable() async {
    for (final src in _sources) {
      if (src.isExecutable) {
        _disabledIds.remove(src.id);
        _enabledOverrides.add(src.id);
      }
    }
    _safeNotify();
    await _repository.saveUserToggles(
      disabledIds: _disabledIds,
      enabledOverrides: _enabledOverrides,
    );
  }

  Future<void> disableAllSources() async {
    _enabledOverrides.clear();
    _disabledIds = _sources.map((s) => s.id).toSet();
    _safeNotify();
    await _repository.saveUserToggles(
      disabledIds: _disabledIds,
      enabledOverrides: _enabledOverrides,
    );
  }

  /// Searches all currently enabled executable built-in book sources.
  Future<List<BookSourceSearchHit>> searchEnabledSources(
    String query, {
    void Function(BookSourceSearchProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!_initialized) {
      await initialize();
    }
    final active = enabledExecutableSources;
    if (active.isEmpty) {
      return const [];
    }
    return _client.searchAcrossSources(
      sources: active,
      query: query,
      onProgress: onProgress,
      isCancelled: isCancelled,
    );
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_ownsClient) {
      _client.close();
    }
    super.dispose();
  }
}

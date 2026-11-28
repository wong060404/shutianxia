import 'dart:isolate';

import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/booksource/book_source_model.dart';

/// Loads built-in Legado (`shuyuan`) book sources from the bundled asset and
/// persists user enable/disable preferences locally.
class BookSourceRepository {
  BookSourceRepository({
    this._preferences,
    Future<String> Function()? assetLoader,
  }) : _assetLoader = assetLoader ?? _defaultAssetLoader;

  static const String builtInAssetPath = 'shuyuan';
  static const int _isolateParseThresholdChars = 100 * 1024;
  static const String _disabledIdsKey = 'book_sources_disabled_ids_v1';
  static const String _enabledOverrideIdsKey =
      'book_sources_enabled_override_ids_v1';

  SharedPreferences? _preferences;
  final Future<String> Function() _assetLoader;

  static Future<String> _defaultAssetLoader() =>
      rootBundle.loadString(builtInAssetPath);

  Future<SharedPreferences> _prefs() async {
    return _preferences ??= await SharedPreferences.getInstance();
  }

  /// Loads all bundled book sources from the `shuyuan` asset, offloading large
  /// JSON payloads to a background Isolate so the UI never freezes.
  Future<List<LegadoBookSource>> loadBuiltInSources() async {
    try {
      final raw = await _assetLoader();
      if (raw.length > _isolateParseThresholdChars) {
        return await Isolate.run(() => LegadoBookSource.parseListJson(raw));
      }
      return LegadoBookSource.parseListJson(raw);
    } catch (_) {
      return const [];
    }
  }

  Future<({Set<String> disabledIds, Set<String> enabledOverrides})>
  loadUserToggles() async {
    final prefs = await _prefs();
    final disabled = (prefs.getStringList(_disabledIdsKey) ?? const []).toSet();
    final enabled = (prefs.getStringList(_enabledOverrideIdsKey) ?? const [])
        .toSet();
    return (disabledIds: disabled, enabledOverrides: enabled);
  }

  Future<void> saveUserToggles({
    required Set<String> disabledIds,
    required Set<String> enabledOverrides,
  }) async {
    final prefs = await _prefs();
    await prefs.setStringList(_disabledIdsKey, disabledIds.toList());
    await prefs.setStringList(
      _enabledOverrideIdsKey,
      enabledOverrides.toList(),
    );
  }
}

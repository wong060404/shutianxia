import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction over platform secure credential storage (iOS Keychain / Android
/// EncryptedSharedPreferences) so BYOK API keys never touch SharedPreferences,
/// JSON files, or debug logs.
abstract interface class AiKeyStore {
  Future<String?> readApiKey();
  Future<bool> hasApiKey();
  Future<void> saveApiKey(String apiKey);
  Future<void> clearApiKey();

  /// Optional third-party web search API key (e.g. Tavily / Brave) kept in
  /// platform secure storage alongside the BYOK LLM key.
  Future<String?> readSearchApiKey();
  Future<bool> hasSearchApiKey();
  Future<void> saveSearchApiKey(String apiKey);
  Future<void> clearSearchApiKey();
}

/// Production [AiKeyStore] backed by `flutter_secure_storage`.
///
/// iOS compliance note: intentionally omits `groupId` / `accessGroup` so no
/// Keychain Sharing entitlement is required for free or paid signing profiles.
class SecureAiKeyStore implements AiKeyStore {
  SecureAiKeyStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String keyName = 'ai.apiKey';
  static const String searchKeyName = 'ai.searchApiKey';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readApiKey() async {
    final value = await _storage.read(key: keyName);
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  @override
  Future<bool> hasApiKey() async => (await readApiKey()) != null;

  @override
  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await clearApiKey();
      return;
    }
    await _storage.write(key: keyName, value: trimmed);
  }

  @override
  Future<void> clearApiKey() => _storage.delete(key: keyName);

  @override
  Future<String?> readSearchApiKey() async {
    final value = await _storage.read(key: searchKeyName);
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  @override
  Future<bool> hasSearchApiKey() async => (await readSearchApiKey()) != null;

  @override
  Future<void> saveSearchApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await clearSearchApiKey();
      return;
    }
    await _storage.write(key: searchKeyName, value: trimmed);
  }

  @override
  Future<void> clearSearchApiKey() => _storage.delete(key: searchKeyName);
}

/// Fast in-memory key store for unit and widget testing.
class InMemoryAiKeyStore implements AiKeyStore {
  String? _key;
  String? _searchKey;

  @override
  Future<String?> readApiKey() async => _key;

  @override
  Future<bool> hasApiKey() async => _key != null && _key!.isNotEmpty;

  @override
  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    _key = trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<void> clearApiKey() async {
    _key = null;
  }

  @override
  Future<String?> readSearchApiKey() async => _searchKey;

  @override
  Future<bool> hasSearchApiKey() async =>
      _searchKey != null && _searchKey!.isNotEmpty;

  @override
  Future<void> saveSearchApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    _searchKey = trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<void> clearSearchApiKey() async {
    _searchKey = null;
  }
}

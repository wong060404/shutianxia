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

  /// Optional dedicated Cloud BYOK TTS API key (if unset, callers may reuse
  /// the main BYOK AI key when the provider uses the same account).
  Future<String?> readTtsApiKey();
  Future<bool> hasTtsApiKey();
  Future<void> saveTtsApiKey(String apiKey);
  Future<void> clearTtsApiKey();
}

/// Production [AiKeyStore] backed by `flutter_secure_storage`.
///
/// iOS compliance note: intentionally omits `groupId` / `accessGroup` so no
/// Keychain Sharing entitlement is required for free or paid signing profiles.
/// Uses `first_unlock_this_device` and delete-before-write so overwriting keys
/// across reinstalls or accessibility updates never fails with iOS Keychain
/// `-25299` (`errSecDuplicateItem`).
class SecureAiKeyStore implements AiKeyStore {
  SecureAiKeyStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  static const String keyName = 'ai.apiKey';
  static const String searchKeyName = 'ai.searchApiKey';
  static const String ttsKeyName = 'ai.ttsApiKey';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readApiKey() => _safeRead(keyName);

  @override
  Future<bool> hasApiKey() async => (await readApiKey()) != null;

  @override
  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await clearApiKey();
      return;
    }
    await _safeWrite(keyName, trimmed);
  }

  @override
  Future<void> clearApiKey() => _safeDelete(keyName);

  @override
  Future<String?> readSearchApiKey() => _safeRead(searchKeyName);

  @override
  Future<bool> hasSearchApiKey() async => (await readSearchApiKey()) != null;

  @override
  Future<void> saveSearchApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await clearSearchApiKey();
      return;
    }
    await _safeWrite(searchKeyName, trimmed);
  }

  @override
  Future<void> clearSearchApiKey() => _safeDelete(searchKeyName);

  @override
  Future<String?> readTtsApiKey() => _safeRead(ttsKeyName);

  @override
  Future<bool> hasTtsApiKey() async => (await readTtsApiKey()) != null;

  @override
  Future<void> saveTtsApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await clearTtsApiKey();
      return;
    }
    await _safeWrite(ttsKeyName, trimmed);
  }

  @override
  Future<void> clearTtsApiKey() => _safeDelete(ttsKeyName);

  Future<String?> _safeRead(String key) async {
    try {
      final value = await _storage.read(key: key);
      final trimmed = value?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  Future<void> _safeWrite(String key, String value) async {
    // Delete any pre-existing entry first to avoid iOS Keychain `-25299`
    // (errSecDuplicateItem) across reinstalls or accessibility changes.
    try {
      await _storage.delete(key: key);
    } catch (_) {
      // Best-effort cleanup before write.
    }
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      // Retry once after an additional delete in case a stale item conflicted.
      try {
        await _storage.delete(key: key);
      } catch (_) {}
      await _storage.write(key: key, value: value);
    }
  }

  Future<void> _safeDelete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {
      // Deleting a non-existent or already-cleared item is a safe no-op.
    }
  }
}

/// Fast in-memory key store for unit and widget testing.
class InMemoryAiKeyStore implements AiKeyStore {
  String? _key;
  String? _searchKey;
  String? _ttsKey;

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

  @override
  Future<String?> readTtsApiKey() async => _ttsKey;

  @override
  Future<bool> hasTtsApiKey() async => _ttsKey != null && _ttsKey!.isNotEmpty;

  @override
  Future<void> saveTtsApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    _ttsKey = trimmed.isEmpty ? null : trimmed;
  }

  @override
  Future<void> clearTtsApiKey() async {
    _ttsKey = null;
  }
}

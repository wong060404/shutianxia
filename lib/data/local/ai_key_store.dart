import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction over platform secure credential storage (iOS Keychain / Android
/// EncryptedSharedPreferences) so BYOK API keys never touch SharedPreferences,
/// JSON files, or debug logs.
abstract interface class AiKeyStore {
  Future<String?> readApiKey();
  Future<bool> hasApiKey();
  Future<void> saveApiKey(String apiKey);
  Future<void> clearApiKey();
}

/// Production [AiKeyStore] backed by `flutter_secure_storage`.
///
/// iOS compliance note: intentionally omits `groupId` / `accessGroup` so no
/// Keychain Sharing entitlement is required for free or paid signing profiles.
class SecureAiKeyStore implements AiKeyStore {
  SecureAiKeyStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String keyName = 'ai.apiKey';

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
}

/// Fast in-memory key store for unit and widget testing.
class InMemoryAiKeyStore implements AiKeyStore {
  String? _key;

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
}

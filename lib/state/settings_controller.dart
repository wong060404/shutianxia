import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local/ai_key_store.dart';
import '../data/remote/ai_client.dart';
import '../domain/models/app_settings.dart';

/// Manages app appearance, reader typography, remote BYOK AI configuration,
/// Apple 5.1.2(i) AI host consent, and onboarding completion.
class SettingsController extends ChangeNotifier {
  SettingsController({this._preferences, AiKeyStore? keyStore})
    : _keyStore = keyStore ?? SecureAiKeyStore();

  static const _kThemeMode = 'settings.themeMode';
  static const _kReaderTheme = 'settings.readerTheme';
  static const _kReaderFontSize = 'settings.readerFontSize';
  static const _kReaderLineHeight = 'settings.readerLineHeight';
  static const _kReaderFont = 'settings.readerFont';
  static const _kReaderFlowMode = 'settings.readerFlowMode';
  static const _kReaderMarginPreset = 'settings.readerMarginPreset';
  static const _kReaderBrightnessDim = 'settings.readerBrightnessDim';
  static const _kLibraryViewMode = 'settings.libraryViewMode';
  static const _kLibrarySortOrder = 'settings.librarySortOrder';
  static const _kAiEnabled = 'settings.aiEnabled';
  static const _kAiBaseUrl = 'settings.aiBaseUrl';
  static const _kAiModel = 'settings.aiModel';
  static const _kAiConsentedHost = 'settings.aiConsentedHost';
  static const _kAiDeepCleaningEnabled = 'settings.aiDeepCleaningEnabled';
  static const _kWebSearchProvider = 'settings.webSearchProvider';
  static const _kOnboardingDone = 'settings.onboardingDone';

  SharedPreferences? _preferences;
  final AiKeyStore _keyStore;

  AppSettings _settings = AppSettings.defaults;
  bool _hasApiKey = false;
  bool _hasSearchApiKey = false;
  bool _initialized = false;
  String? _error;

  AppSettings get settings => _settings;
  bool get hasApiKey => _hasApiKey;
  bool get hasSearchApiKey => _hasSearchApiKey;
  bool get isInitialized => _initialized;
  String? get error => _error;

  Future<void> initialize() async {
    _preferences ??= await SharedPreferences.getInstance();
    final prefs = _preferences!;
    _settings = AppSettings(
      themeMode: AppThemeMode.fromName(prefs.getString(_kThemeMode)),
      readerTheme: ReaderTheme.fromName(prefs.getString(_kReaderTheme)),
      readerFontSize: (prefs.getDouble(_kReaderFontSize) ?? 18.0).clamp(
        13.0,
        30.0,
      ),
      readerLineHeight: (prefs.getDouble(_kReaderLineHeight) ?? 1.65).clamp(
        1.25,
        2.2,
      ),
      readerFont: ReaderFont.fromName(prefs.getString(_kReaderFont)),
      readerFlowMode: ReaderFlowMode.fromName(
        prefs.getString(_kReaderFlowMode),
      ),
      readerMarginPreset: ReaderMarginPreset.fromName(
        prefs.getString(_kReaderMarginPreset),
      ),
      readerBrightnessDim: (prefs.getDouble(_kReaderBrightnessDim) ?? 0.0)
          .clamp(0.0, 0.6),
      libraryViewMode: LibraryViewMode.fromName(
        prefs.getString(_kLibraryViewMode),
      ),
      librarySortOrder: LibrarySortOrder.fromName(
        prefs.getString(_kLibrarySortOrder),
      ),
      aiEnabled: prefs.getBool(_kAiEnabled) ?? false,
      aiBaseUrl: prefs.getString(_kAiBaseUrl) ?? AppSettings.defaultAiBaseUrl,
      aiModel: prefs.getString(_kAiModel) ?? AppSettings.defaultAiModel,
      aiConsentedHost: _emptyToNull(prefs.getString(_kAiConsentedHost)),
      aiDeepCleaningEnabled: prefs.getBool(_kAiDeepCleaningEnabled) ?? false,
      webSearchProvider: WebSearchProvider.fromName(
        prefs.getString(_kWebSearchProvider),
      ),
      onboardingDone: prefs.getBool(_kOnboardingDone) ?? false,
    );
    _hasApiKey = await _keyStore.hasApiKey();
    _hasSearchApiKey = await _keyStore.hasSearchApiKey();
    _initialized = true;
    notifyListeners();
  }

  void clearError() {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }

  Future<void> updateThemeMode(AppThemeMode mode) async {
    _settings = _settings.copyWith(themeMode: mode);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setString(_kThemeMode, mode.name);
  }

  Future<void> updateReaderSettings({
    ReaderTheme? readerTheme,
    double? readerFontSize,
    double? readerLineHeight,
    ReaderFont? readerFont,
    ReaderFlowMode? readerFlowMode,
    ReaderMarginPreset? readerMarginPreset,
    double? readerBrightnessDim,
  }) async {
    _settings = _settings.copyWith(
      readerTheme: readerTheme,
      readerFontSize: readerFontSize,
      readerLineHeight: readerLineHeight,
      readerFont: readerFont,
      readerFlowMode: readerFlowMode,
      readerMarginPreset: readerMarginPreset,
      readerBrightnessDim: readerBrightnessDim,
    );
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setString(_kReaderTheme, _settings.readerTheme.name);
    await prefs.setDouble(_kReaderFontSize, _settings.readerFontSize);
    await prefs.setDouble(_kReaderLineHeight, _settings.readerLineHeight);
    await prefs.setString(_kReaderFont, _settings.readerFont.name);
    await prefs.setString(_kReaderFlowMode, _settings.readerFlowMode.name);
    await prefs.setString(
      _kReaderMarginPreset,
      _settings.readerMarginPreset.name,
    );
    await prefs.setDouble(_kReaderBrightnessDim, _settings.readerBrightnessDim);
  }

  Future<void> updateLibraryLayout({
    LibraryViewMode? viewMode,
    LibrarySortOrder? sortOrder,
  }) async {
    _settings = _settings.copyWith(
      libraryViewMode: viewMode,
      librarySortOrder: sortOrder,
    );
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setString(_kLibraryViewMode, _settings.libraryViewMode.name);
    await prefs.setString(_kLibrarySortOrder, _settings.librarySortOrder.name);
  }

  Future<void> updateAiDeepCleaning(bool enabled) async {
    _settings = _settings.copyWith(aiDeepCleaningEnabled: enabled);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setBool(_kAiDeepCleaningEnabled, enabled);
  }

  Future<void> updateWebSearchProvider(WebSearchProvider provider) async {
    _settings = _settings.copyWith(webSearchProvider: provider);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setString(_kWebSearchProvider, provider.name);
  }

  /// Validates remote HTTPS-only AI config and persists settings.
  ///
  /// Automatically invalidates [AppSettings.aiConsentedHost] whenever the
  /// configured API host changes so the user must re-consent to the new host.
  Future<bool> saveAiConfig({
    required bool enabled,
    required String baseUrl,
    required String model,
    String? newApiKey,
    bool? aiDeepCleaningEnabled,
    WebSearchProvider? webSearchProvider,
    String? newSearchApiKey,
  }) async {
    _error = null;
    final rawUrl = baseUrl.trim();
    final rawModel = model.trim();
    final effectiveUrl = (!enabled && rawUrl.isEmpty)
        ? _settings.aiBaseUrl
        : rawUrl;
    final effectiveModel = (!enabled && rawModel.isEmpty)
        ? _settings.aiModel
        : rawModel;

    String? nextConsentedHost = _settings.aiConsentedHost;
    try {
      final parsedUri = validateRemoteAiBaseUrl(effectiveUrl);
      if (nextConsentedHost != null &&
          nextConsentedHost.toLowerCase() != parsedUri.host.toLowerCase()) {
        nextConsentedHost = null;
      }
    } on AiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    }

    if (effectiveModel.isEmpty) {
      _error = '請輸入模型名稱（例如 gpt-4o-mini）。';
      notifyListeners();
      return false;
    }

    final trimmedUrl = effectiveUrl;
    final trimmedModel = effectiveModel;

    if (newApiKey != null && newApiKey.trim().isNotEmpty) {
      await _keyStore.saveApiKey(newApiKey.trim());
      _hasApiKey = true;
    }
    if (newSearchApiKey != null && newSearchApiKey.trim().isNotEmpty) {
      await _keyStore.saveSearchApiKey(newSearchApiKey.trim());
      _hasSearchApiKey = true;
    }

    _settings = _settings.copyWith(
      aiEnabled: enabled,
      aiBaseUrl: trimmedUrl,
      aiModel: trimmedModel,
      aiConsentedHost: nextConsentedHost,
      clearAiConsentedHost: nextConsentedHost == null,
      aiDeepCleaningEnabled: aiDeepCleaningEnabled,
      webSearchProvider: webSearchProvider,
    );
    notifyListeners();

    final prefs = await _prefs();
    await prefs.setBool(_kAiEnabled, _settings.aiEnabled);
    await prefs.setString(_kAiBaseUrl, _settings.aiBaseUrl);
    await prefs.setString(_kAiModel, _settings.aiModel);
    await prefs.setBool(
      _kAiDeepCleaningEnabled,
      _settings.aiDeepCleaningEnabled,
    );
    await prefs.setString(
      _kWebSearchProvider,
      _settings.webSearchProvider.name,
    );
    if (nextConsentedHost == null) {
      await prefs.remove(_kAiConsentedHost);
    } else {
      await prefs.setString(_kAiConsentedHost, nextConsentedHost);
    }
    return true;
  }

  Future<void> grantAiConsentForHost(String host) async {
    final normalized = host.trim().toLowerCase();
    _settings = _settings.copyWith(aiConsentedHost: normalized);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setString(_kAiConsentedHost, normalized);
  }

  Future<void> revokeAiConsent() async {
    _settings = _settings.copyWith(clearAiConsentedHost: true);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.remove(_kAiConsentedHost);
  }

  Future<String?> readApiKey() => _keyStore.readApiKey();

  Future<void> clearApiKey() async {
    await _keyStore.clearApiKey();
    _hasApiKey = false;
    notifyListeners();
  }

  Future<String?> readSearchApiKey() => _keyStore.readSearchApiKey();

  Future<void> saveSearchApiKey(String apiKey) async {
    await _keyStore.saveSearchApiKey(apiKey);
    _hasSearchApiKey = await _keyStore.hasSearchApiKey();
    notifyListeners();
  }

  Future<void> clearSearchApiKey() async {
    await _keyStore.clearSearchApiKey();
    _hasSearchApiKey = false;
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    if (_settings.onboardingDone) {
      return;
    }
    _settings = _settings.copyWith(onboardingDone: true);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setBool(_kOnboardingDone, true);
  }

  Future<SharedPreferences> _prefs() async {
    _preferences ??= await SharedPreferences.getInstance();
    return _preferences!;
  }

  static String? _emptyToNull(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local/ai_key_store.dart';
import '../data/local/custom_font_store.dart';
import '../data/remote/ai_client.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/audio_models.dart';

typedef FontRegistrar = Future<void> Function(
  String familyName,
  Uint8List bytes,
);

/// Manages app appearance, reader typography (built-in + custom imported fonts),
/// remote BYOK AI configuration, Apple 5.1.2(i) AI host consent, and onboarding.
class SettingsController extends ChangeNotifier {
  SettingsController({
    this._preferences,
    AiKeyStore? keyStore,
    this._aiStructurer,
    this._customFontStore,
    FontRegistrar? fontRegistrar,
  }) : _keyStore = keyStore ?? SecureAiKeyStore(),
       _fontRegistrar = fontRegistrar ?? _defaultRegisterFont;

  static const _kThemeMode = 'settings.themeMode';
  static const _kReaderTheme = 'settings.readerTheme';
  static const _kReaderFontSize = 'settings.readerFontSize';
  static const _kReaderLineHeight = 'settings.readerLineHeight';
  static const _kReaderLetterSpacing = 'settings.readerLetterSpacing';
  static const _kReaderParagraphSpacing = 'settings.readerParagraphSpacing';
  static const _kReaderFont = 'settings.readerFont';
  static const _kCustomFontFamily = 'settings.customFontFamily';
  static const _kReaderFlowMode = 'settings.readerFlowMode';
  static const _kReaderPageTurnEffect = 'settings.readerPageTurnEffect';
  static const _kReaderTapTurnMode = 'settings.readerTapTurnMode';
  static const _kReaderMarginPreset = 'settings.readerMarginPreset';
  static const _kReaderScriptMode = 'settings.readerScriptMode';
  static const _kReaderTextAlign = 'settings.readerTextAlign';
  static const _kReaderFirstLineIndent = 'settings.readerFirstLineIndent';
  static const _kReaderShowStatusBar = 'settings.readerShowStatusBar';
  static const _kReaderAutoReadEnabled = 'settings.readerAutoReadEnabled';
  static const _kReaderAutoReadSpeed = 'settings.readerAutoReadSpeed';
  static const _kReaderBrightnessDim = 'settings.readerBrightnessDim';
  static const _kLibraryViewMode = 'settings.libraryViewMode';
  static const _kLibrarySortOrder = 'settings.librarySortOrder';
  static const _kPinnedBookIds = 'settings.pinnedBookIds';
  static const _kAiEnabled = 'settings.aiEnabled';
  static const _kAiBaseUrl = 'settings.aiBaseUrl';
  static const _kAiModel = 'settings.aiModel';
  static const _kAiConsentedHost = 'settings.aiConsentedHost';
  static const _kAiDeepCleaningEnabled = 'settings.aiDeepCleaningEnabled';
  static const _kWebSearchProvider = 'settings.webSearchProvider';
  static const _kAudioTtsEngine = 'settings.audioTtsEngine';
  static const _kAudioNarrationMode = 'settings.audioNarrationMode';
  static const _kAudioSpeechLanguage = 'settings.audioSpeechLanguage';
  static const _kAudioDramaMode = 'settings.audioDramaMode';
  static const _kAudioPlaybackRate = 'settings.audioPlaybackRate';
  static const _kAudioDefaultNarratorPresetId =
      'settings.audioDefaultNarratorPresetId';
  static const _kAudioDefaultDialoguePresetId =
      'settings.audioDefaultDialoguePresetId';
  static const _kAudioSystemVoiceId = 'settings.audioSystemVoiceId';
  static const _kAudioCloudBaseUrl = 'settings.audioCloudBaseUrl';
  static const _kAudioCloudModel = 'settings.audioCloudModel';
  static const _kAudioCloudConsentedHost = 'settings.audioCloudConsentedHost';
  static const _kOnboardingDone = 'settings.onboardingDone';

  SharedPreferences? _preferences;
  final AiKeyStore _keyStore;
  final AiStructurer? _aiStructurer;
  final CustomFontStore? _customFontStore;
  final FontRegistrar _fontRegistrar;

  AppSettings _settings = AppSettings.defaults;
  List<CustomReaderFont> _customFonts = const [];
  final Set<String> _registeredFamilies = <String>{};
  bool _hasApiKey = false;
  bool _hasSearchApiKey = false;
  bool _hasTtsApiKey = false;
  bool _initialized = false;
  bool _isTestingAi = false;
  bool? _aiTestSucceeded;
  String? _aiTestMessage;
  String? _error;

  AppSettings get settings => _settings;
  List<CustomReaderFont> get customFonts => List.unmodifiable(_customFonts);
  bool get hasApiKey => _hasApiKey;
  bool get hasSearchApiKey => _hasSearchApiKey;
  bool get hasTtsApiKey => _hasTtsApiKey;
  bool get hasEffectiveTtsApiKey => _hasTtsApiKey || _hasApiKey;
  bool get aiReady => _settings.aiEnabled && _hasApiKey;
  bool get hasApiKeyButDisabled => !_settings.aiEnabled && _hasApiKey;
  bool get isInitialized => _initialized;
  bool get isTestingAi => _isTestingAi;
  bool? get aiTestSucceeded => _aiTestSucceeded;
  String? get aiTestMessage => _aiTestMessage;
  String? get error => _error;

  static Future<void> _defaultRegisterFont(
    String familyName,
    Uint8List bytes,
  ) async {
    final loader = FontLoader(familyName);
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  Future<void> initialize() async {
    _preferences ??= await SharedPreferences.getInstance();
    final prefs = _preferences!;
    var savedCustomFamily = _emptyToNull(prefs.getString(_kCustomFontFamily));

    if (_customFontStore != null) {
      final loadedFonts = await _customFontStore.listFonts();
      final validFonts = <CustomReaderFont>[];
      for (final font in loadedFonts) {
        final bytes = await _customFontStore.readFontBytes(font);
        if (bytes != null && bytes.isNotEmpty) {
          try {
            if (_registeredFamilies.add(font.familyName)) {
              await _fontRegistrar(font.familyName, bytes);
            }
            validFonts.add(font);
          } catch (_) {
            _registeredFamilies.remove(font.familyName);
          }
        }
      }
      _customFonts = validFonts;
      if (savedCustomFamily != null &&
          !_customFonts.any((f) => f.familyName == savedCustomFamily)) {
        savedCustomFamily = null;
        await prefs.remove(_kCustomFontFamily);
      }
    }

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
      readerLetterSpacing: (prefs.getDouble(_kReaderLetterSpacing) ?? 0.4)
          .clamp(0.0, 3.0),
      readerParagraphSpacing: (prefs.getDouble(_kReaderParagraphSpacing) ?? 8.0)
          .clamp(0.0, 24.0),
      readerFont: ReaderFont.fromName(prefs.getString(_kReaderFont)),
      customFontFamily: savedCustomFamily,
      readerFlowMode: ReaderFlowMode.fromName(
        prefs.getString(_kReaderFlowMode),
      ),
      readerPageTurnEffect: ReaderPageTurnEffect.fromName(
        prefs.getString(_kReaderPageTurnEffect),
      ),
      readerTapTurnMode: ReaderTapTurnMode.fromName(
        prefs.getString(_kReaderTapTurnMode),
      ),
      readerMarginPreset: ReaderMarginPreset.fromName(
        prefs.getString(_kReaderMarginPreset),
      ),
      readerScriptMode: ReaderScriptMode.fromName(
        prefs.getString(_kReaderScriptMode),
      ),
      readerTextAlign: ReaderTextAlign.fromName(
        prefs.getString(_kReaderTextAlign),
      ),
      readerFirstLineIndent: prefs.getBool(_kReaderFirstLineIndent) ?? false,
      readerShowStatusBar: prefs.getBool(_kReaderShowStatusBar) ?? true,
      readerAutoReadEnabled: prefs.getBool(_kReaderAutoReadEnabled) ?? false,
      readerAutoReadSpeed: (prefs.getDouble(_kReaderAutoReadSpeed) ?? 1.0)
          .clamp(0.5, 3.0),
      readerBrightnessDim: (prefs.getDouble(_kReaderBrightnessDim) ?? 0.0)
          .clamp(0.0, 0.6),
      libraryViewMode: LibraryViewMode.fromName(
        prefs.getString(_kLibraryViewMode),
      ),
      librarySortOrder: LibrarySortOrder.fromName(
        prefs.getString(_kLibrarySortOrder),
      ),
      pinnedBookIds: List<String>.unmodifiable(
        prefs.getStringList(_kPinnedBookIds) ?? const <String>[],
      ),
      aiEnabled: prefs.getBool(_kAiEnabled) ?? false,
      aiBaseUrl: prefs.getString(_kAiBaseUrl) ?? AppSettings.defaultAiBaseUrl,
      aiModel: prefs.getString(_kAiModel) ?? AppSettings.defaultAiModel,
      aiConsentedHost: _emptyToNull(prefs.getString(_kAiConsentedHost)),
      aiDeepCleaningEnabled: prefs.getBool(_kAiDeepCleaningEnabled) ?? false,
      webSearchProvider: WebSearchProvider.fromName(
        prefs.getString(_kWebSearchProvider),
      ),
      audioTtsEngine: TtsEngineType.fromName(prefs.getString(_kAudioTtsEngine)),
      audioNarrationMode: AudioNarrationMode.fromName(
        prefs.getString(_kAudioNarrationMode),
      ),
      audioSpeechLanguage: AudioSpeechLanguage.fromName(
        prefs.getString(_kAudioSpeechLanguage),
      ),
      audioDramaMode: prefs.getBool(_kAudioDramaMode) ?? true,
      audioPlaybackRate: (prefs.getDouble(_kAudioPlaybackRate) ?? 1.0).clamp(
        0.5,
        2.0,
      ),
      audioDefaultNarratorPresetId:
          prefs.getString(_kAudioDefaultNarratorPresetId) ?? 'narrator_warm_m',
      audioDefaultDialoguePresetId:
          prefs.getString(_kAudioDefaultDialoguePresetId) ?? 'char_heroine_f',
      audioSystemVoiceId: _emptyToNull(prefs.getString(_kAudioSystemVoiceId)),
      audioCloudBaseUrl:
          prefs.getString(_kAudioCloudBaseUrl) ??
          AppSettings.defaultAudioCloudBaseUrl,
      audioCloudModel:
          prefs.getString(_kAudioCloudModel) ??
          AppSettings.defaultAudioCloudModel,
      audioCloudConsentedHost: _emptyToNull(
        prefs.getString(_kAudioCloudConsentedHost),
      ),
      onboardingDone: prefs.getBool(_kOnboardingDone) ?? false,
    );
    try {
      _hasApiKey = await _keyStore.hasApiKey();
    } catch (_) {
      _hasApiKey = false;
    }
    try {
      _hasSearchApiKey = await _keyStore.hasSearchApiKey();
    } catch (_) {
      _hasSearchApiKey = false;
    }
    try {
      _hasTtsApiKey = await _keyStore.hasTtsApiKey();
    } catch (_) {
      _hasTtsApiKey = false;
    }
    _initialized = true;
    notifyListeners();
  }

  /// Imports a user-provided `.ttf` / `.otf` / `.ttc` font file, registers it
  /// dynamically with Flutter's font engine, and activates it immediately.
  Future<CustomReaderFont?> importCustomFont({
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (_customFontStore == null) {
      _error = '目前環境不支援自訂字體儲存。';
      notifyListeners();
      return null;
    }
    try {
      final created = await _customFontStore.saveFont(
        originalFileName: fileName,
        bytes: bytes,
      );
      await _fontRegistrar(created.familyName, bytes);
      _registeredFamilies.add(created.familyName);
      _customFonts = [..._customFonts, created];
      _error = null;
      await updateReaderSettings(customFontFamily: created.familyName);
      return created;
    } on FormatException catch (e) {
      _error = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      _error = '無法匯入此字體檔案，請確認格式為有效的 TTF 或 OTF 字體。';
      notifyListeners();
      return null;
    }
  }

  /// Removes a previously imported custom font and falls back to the active
  /// built-in [ReaderFont] if it was selected.
  Future<void> deleteCustomFont(String fontId) async {
    if (_customFontStore == null) return;
    final idx = _customFonts.indexWhere((f) => f.id == fontId);
    if (idx == -1) return;
    final removed = _customFonts[idx];
    await _customFontStore.deleteFont(fontId);
    _customFonts = [
      for (final f in _customFonts)
        if (f.id != fontId) f,
    ];
    if (_settings.customFontFamily == removed.familyName) {
      await updateReaderSettings(clearCustomFontFamily: true);
    } else {
      notifyListeners();
    }
  }

  void clearError() {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }

  void clearAiTestResult() {
    if (_aiTestMessage != null || _aiTestSucceeded != null) {
      _aiTestMessage = null;
      _aiTestSucceeded = null;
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
    double? readerLetterSpacing,
    double? readerParagraphSpacing,
    ReaderFont? readerFont,
    String? customFontFamily,
    bool clearCustomFontFamily = false,
    ReaderFlowMode? readerFlowMode,
    ReaderPageTurnEffect? readerPageTurnEffect,
    ReaderTapTurnMode? readerTapTurnMode,
    ReaderMarginPreset? readerMarginPreset,
    ReaderScriptMode? readerScriptMode,
    ReaderTextAlign? readerTextAlign,
    bool? readerFirstLineIndent,
    bool? readerShowStatusBar,
    bool? readerAutoReadEnabled,
    double? readerAutoReadSpeed,
    double? readerBrightnessDim,
  }) async {
    // Selecting any built-in font automatically clears any active custom font
    // unless `customFontFamily` was explicitly passed in the same call.
    final shouldClearCustom =
        clearCustomFontFamily ||
        (readerFont != null && customFontFamily == null);
    _settings = _settings.copyWith(
      readerTheme: readerTheme,
      readerFontSize: readerFontSize,
      readerLineHeight: readerLineHeight,
      readerLetterSpacing: readerLetterSpacing,
      readerParagraphSpacing: readerParagraphSpacing,
      readerFont: readerFont,
      customFontFamily: customFontFamily,
      clearCustomFontFamily: shouldClearCustom,
      readerFlowMode: readerFlowMode,
      readerPageTurnEffect: readerPageTurnEffect,
      readerTapTurnMode: readerTapTurnMode,
      readerMarginPreset: readerMarginPreset,
      readerScriptMode: readerScriptMode,
      readerTextAlign: readerTextAlign,
      readerFirstLineIndent: readerFirstLineIndent,
      readerShowStatusBar: readerShowStatusBar,
      readerAutoReadEnabled: readerAutoReadEnabled,
      readerAutoReadSpeed: readerAutoReadSpeed,
      readerBrightnessDim: readerBrightnessDim,
    );
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setString(_kReaderTheme, _settings.readerTheme.name);
    await prefs.setDouble(_kReaderFontSize, _settings.readerFontSize);
    await prefs.setDouble(_kReaderLineHeight, _settings.readerLineHeight);
    await prefs.setDouble(_kReaderLetterSpacing, _settings.readerLetterSpacing);
    await prefs.setDouble(
      _kReaderParagraphSpacing,
      _settings.readerParagraphSpacing,
    );
    await prefs.setString(_kReaderFont, _settings.readerFont.name);
    if (_settings.customFontFamily == null) {
      await prefs.remove(_kCustomFontFamily);
    } else {
      await prefs.setString(_kCustomFontFamily, _settings.customFontFamily!);
    }
    await prefs.setString(_kReaderFlowMode, _settings.readerFlowMode.name);
    await prefs.setString(
      _kReaderPageTurnEffect,
      _settings.readerPageTurnEffect.name,
    );
    await prefs.setString(
      _kReaderTapTurnMode,
      _settings.readerTapTurnMode.name,
    );
    await prefs.setString(
      _kReaderMarginPreset,
      _settings.readerMarginPreset.name,
    );
    await prefs.setString(_kReaderScriptMode, _settings.readerScriptMode.name);
    await prefs.setString(_kReaderTextAlign, _settings.readerTextAlign.name);
    await prefs.setBool(
      _kReaderFirstLineIndent,
      _settings.readerFirstLineIndent,
    );
    await prefs.setBool(_kReaderShowStatusBar, _settings.readerShowStatusBar);
    await prefs.setBool(
      _kReaderAutoReadEnabled,
      _settings.readerAutoReadEnabled,
    );
    await prefs.setDouble(_kReaderAutoReadSpeed, _settings.readerAutoReadSpeed);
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

  /// Toggles whether [bookId] is pinned to the top of the bookshelf.
  /// Returns `true` if now pinned, `false` if unpinned.
  Future<bool> togglePinBook(String bookId) async {
    final trimmed = bookId.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final next = List<String>.from(_settings.pinnedBookIds);
    final isNowPinned = !next.remove(trimmed);
    if (isNowPinned) {
      next.insert(0, trimmed);
    }
    _settings = _settings.copyWith(pinnedBookIds: next);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setStringList(_kPinnedBookIds, _settings.pinnedBookIds);
    return isNowPinned;
  }

  /// Removes [bookId] from pinned books (e.g., when the book is deleted).
  Future<void> unpinBook(String bookId) async {
    if (!_settings.pinnedBookIds.contains(bookId)) {
      return;
    }
    final next = _settings.pinnedBookIds.where((id) => id != bookId).toList();
    _settings = _settings.copyWith(pinnedBookIds: next);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setStringList(_kPinnedBookIds, _settings.pinnedBookIds);
  }

  /// Persists the BYOK AI master switch immediately so toggling it in Settings
  /// takes effect even if the user navigates away without pressing Save again.
  Future<void> updateAiEnabled(bool enabled) async {
    _settings = _settings.copyWith(aiEnabled: enabled);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setBool(_kAiEnabled, enabled);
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
    _aiTestMessage = null;
    _aiTestSucceeded = null;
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
      _error = '請輸入模型名稱（例如 deepseek-chat 或 gpt-4o-mini）。';
      notifyListeners();
      return false;
    }

    final trimmedUrl = effectiveUrl;
    final trimmedModel = effectiveModel;

    if (newApiKey != null && newApiKey.trim().isNotEmpty) {
      try {
        await _keyStore.saveApiKey(newApiKey.trim());
        _hasApiKey = await _keyStore.hasApiKey();
        if (!_hasApiKey) {
          _error = '無法驗證系統鑰匙圈中的 API Key，請重試一次。';
          notifyListeners();
          return false;
        }
      } catch (_) {
        _error = '無法將 API Key 寫入安全鑰匙圈，請重試或重新安裝應用程式。';
        notifyListeners();
        return false;
      }
    }
    if (newSearchApiKey != null && newSearchApiKey.trim().isNotEmpty) {
      try {
        await _keyStore.saveSearchApiKey(newSearchApiKey.trim());
        _hasSearchApiKey = await _keyStore.hasSearchApiKey();
        if (!_hasSearchApiKey) {
          _error = '無法驗證系統鑰匙圈中的搜尋 API Key，請重試一次。';
          notifyListeners();
          return false;
        }
      } catch (_) {
        _error = '無法將搜尋 API Key 寫入安全鑰匙圈，請重試。';
        notifyListeners();
        return false;
      }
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

  /// Tests the currently persisted BYOK AI endpoint & key, respecting Apple
  /// Guideline 5.1.2(i) explicit host consent before sending any request.
  Future<({bool ok, String? consentRequiredHost})> testAiConnection({
    bool preferTraditional = true,
    AiStructurer? structurerOverride,
  }) async {
    if (_isTestingAi) {
      return (ok: false, consentRequiredHost: null);
    }
    _error = null;
    _aiTestMessage = null;
    _aiTestSucceeded = null;
    _isTestingAi = true;
    notifyListeners();

    try {
      final apiKey = await readApiKey();
      if (apiKey == null || apiKey.trim().isEmpty) {
        _aiTestSucceeded = false;
        _aiTestMessage = preferTraditional
            ? '尚未儲存 API Key，請先輸入並點擊「儲存 AI 設定」。'
            : '尚未保存 API Key，请先输入并点击“保存 AI 设置”。';
        return (ok: false, consentRequiredHost: null);
      }

      final client = structurerOverride ?? _aiStructurer;
      final ownsTemporary = client == null;
      final effectiveClient = client ?? AiStructurer();
      try {
        final result = await effectiveClient.testConnection(
          baseUrl: _settings.aiBaseUrl,
          apiKey: apiKey,
          model: _settings.aiModel,
          consentedHost: _settings.aiConsentedHost,
        );
        _aiTestSucceeded = true;
        final webNote = result.supportsNativeWebSearch
            ? (preferTraditional ? ' · 支援原生聯網找書' : ' · 支持原生联网找书')
            : (preferTraditional
                  ? ' · 僅語義展開（可加配搜尋 API）'
                  : ' · 仅语义展开（可加配搜索 API）');
        _aiTestMessage = preferTraditional
            ? '連線成功（${result.host} · ${result.elapsedMs} ms$webNote）'
            : '连接成功（${result.host} · ${result.elapsedMs} ms$webNote）';
        return (ok: true, consentRequiredHost: null);
      } on AiConsentRequiredException catch (e) {
        return (ok: false, consentRequiredHost: e.targetHost);
      } on AiException catch (e) {
        _aiTestSucceeded = false;
        _aiTestMessage = e.message;
        return (ok: false, consentRequiredHost: null);
      } finally {
        if (ownsTemporary) {
          effectiveClient.close();
        }
      }
    } finally {
      _isTestingAi = false;
      notifyListeners();
    }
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

  Future<String?> readApiKey() async {
    try {
      return await _keyStore.readApiKey();
    } catch (_) {
      return null;
    }
  }

  Future<void> clearApiKey() async {
    await _keyStore.clearApiKey();
    _hasApiKey = false;
    _aiTestMessage = null;
    _aiTestSucceeded = null;
    notifyListeners();
  }

  Future<String?> readSearchApiKey() async {
    try {
      return await _keyStore.readSearchApiKey();
    } catch (_) {
      return null;
    }
  }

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

  Future<void> updateAudioSettings({
    TtsEngineType? ttsEngine,
    AudioNarrationMode? narrationMode,
    AudioSpeechLanguage? speechLanguage,
    bool? dramaMode,
    double? playbackRate,
    String? defaultNarratorPresetId,
    String? defaultDialoguePresetId,
    String? systemVoiceId,
    bool clearSystemVoiceId = false,
  }) async {
    _settings = _settings.copyWith(
      audioTtsEngine: ttsEngine,
      audioNarrationMode: narrationMode,
      audioSpeechLanguage: speechLanguage,
      audioDramaMode: dramaMode,
      audioPlaybackRate: playbackRate,
      audioDefaultNarratorPresetId: defaultNarratorPresetId,
      audioDefaultDialoguePresetId: defaultDialoguePresetId,
      audioSystemVoiceId: systemVoiceId,
      clearAudioSystemVoiceId: clearSystemVoiceId,
    );
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setString(_kAudioTtsEngine, _settings.audioTtsEngine.name);
    await prefs.setString(
      _kAudioNarrationMode,
      _settings.audioNarrationMode.name,
    );
    await prefs.setString(
      _kAudioSpeechLanguage,
      _settings.audioSpeechLanguage.name,
    );
    await prefs.setBool(_kAudioDramaMode, _settings.audioDramaMode);
    await prefs.setDouble(_kAudioPlaybackRate, _settings.audioPlaybackRate);
    await prefs.setString(
      _kAudioDefaultNarratorPresetId,
      _settings.audioDefaultNarratorPresetId,
    );
    await prefs.setString(
      _kAudioDefaultDialoguePresetId,
      _settings.audioDefaultDialoguePresetId,
    );
    if (_settings.audioSystemVoiceId == null) {
      await prefs.remove(_kAudioSystemVoiceId);
    } else {
      await prefs.setString(
        _kAudioSystemVoiceId,
        _settings.audioSystemVoiceId!,
      );
    }
  }

  Future<bool> saveAudioCloudConfig({
    required String baseUrl,
    required String model,
    String? newTtsApiKey,
  }) async {
    _error = null;
    final trimmedUrl = baseUrl.trim();
    final trimmedModel = model.trim();

    String? nextConsentedHost = _settings.audioCloudConsentedHost;
    try {
      final parsedUri = validateRemoteAiBaseUrl(trimmedUrl);
      if (nextConsentedHost != null &&
          nextConsentedHost.toLowerCase() != parsedUri.host.toLowerCase()) {
        nextConsentedHost = null;
      }
    } on AiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    }

    if (trimmedModel.isEmpty) {
      _error =
          '請輸入雲端 TTS 模型名稱（例如 gpt-4o-mini-tts 或 FunAudioLLM/CosyVoice2-0.5B）。';
      notifyListeners();
      return false;
    }

    if (newTtsApiKey != null && newTtsApiKey.trim().isNotEmpty) {
      try {
        await _keyStore.saveTtsApiKey(newTtsApiKey.trim());
        _hasTtsApiKey = await _keyStore.hasTtsApiKey();
      } catch (_) {
        _error = '無法將雲端語音 API Key 寫入安全鑰匙圈，請重試。';
        notifyListeners();
        return false;
      }
    }

    _settings = _settings.copyWith(
      audioCloudBaseUrl: trimmedUrl,
      audioCloudModel: trimmedModel,
      audioCloudConsentedHost: nextConsentedHost,
      clearAudioCloudConsentedHost: nextConsentedHost == null,
    );
    notifyListeners();

    final prefs = await _prefs();
    await prefs.setString(_kAudioCloudBaseUrl, _settings.audioCloudBaseUrl);
    await prefs.setString(_kAudioCloudModel, _settings.audioCloudModel);
    if (nextConsentedHost == null) {
      await prefs.remove(_kAudioCloudConsentedHost);
    } else {
      await prefs.setString(_kAudioCloudConsentedHost, nextConsentedHost);
    }
    return true;
  }

  Future<void> grantAudioCloudConsentForHost(String host) async {
    final normalized = host.trim().toLowerCase();
    _settings = _settings.copyWith(audioCloudConsentedHost: normalized);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.setString(_kAudioCloudConsentedHost, normalized);
  }

  Future<void> revokeAudioCloudConsent() async {
    _settings = _settings.copyWith(clearAudioCloudConsentedHost: true);
    notifyListeners();
    final prefs = await _prefs();
    await prefs.remove(_kAudioCloudConsentedHost);
  }

  Future<String?> readTtsApiKey() async {
    try {
      return await _keyStore.readTtsApiKey();
    } catch (_) {
      return null;
    }
  }

  /// Returns dedicated TTS API key when configured, or falls back to the
  /// primary BYOK AI API key when reusing the same provider account.
  Future<String?> readEffectiveTtsApiKey() async {
    final dedicated = await readTtsApiKey();
    if (dedicated != null && dedicated.isNotEmpty) {
      return dedicated;
    }
    return readApiKey();
  }

  Future<void> clearTtsApiKey() async {
    await _keyStore.clearTtsApiKey();
    _hasTtsApiKey = false;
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

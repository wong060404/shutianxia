import 'package:meta/meta.dart';

enum AppThemeMode {
  system,
  light,
  dark;

  static AppThemeMode fromName(String? value) {
    return switch (value) {
      'light' => AppThemeMode.light,
      'dark' => AppThemeMode.dark,
      _ => AppThemeMode.system,
    };
  }
}

enum ReaderTheme {
  paper,
  sepia,
  night;

  static ReaderTheme fromName(String? value) {
    return switch (value) {
      'sepia' => ReaderTheme.sepia,
      'night' => ReaderTheme.night,
      _ => ReaderTheme.paper,
    };
  }
}

enum ReaderFont {
  serif,
  sans;

  static ReaderFont fromName(String? value) {
    return switch (value) {
      'sans' => ReaderFont.sans,
      _ => ReaderFont.serif,
    };
  }
}

/// Optional third-party web search API used alongside standard non-browsing
/// OpenAI-compatible models (such as DeepSeek) for public web book discovery.
enum WebSearchProvider {
  none,
  tavily,
  brave;

  static WebSearchProvider fromName(String? value) {
    return switch (value) {
      'tavily' => WebSearchProvider.tavily,
      'brave' => WebSearchProvider.brave,
      _ => WebSearchProvider.none,
    };
  }
}

/// Non-sensitive user preferences persisted in SharedPreferences.
///
/// Security invariant: BYOK AI and Search API keys are NEVER stored in [AppSettings].
@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.readerTheme = ReaderTheme.paper,
    this.readerFontSize = 18.0,
    this.readerLineHeight = 1.65,
    this.readerFont = ReaderFont.serif,
    this.aiEnabled = false,
    this.aiBaseUrl = defaultAiBaseUrl,
    this.aiModel = defaultAiModel,
    this.aiConsentedHost,
    this.aiDeepCleaningEnabled = false,
    this.webSearchProvider = WebSearchProvider.none,
    this.onboardingDone = false,
  });

  static const String defaultAiBaseUrl = 'https://api.openai.com/v1';
  static const String defaultAiModel = 'gpt-4o-mini';
  static const AppSettings defaults = AppSettings();

  final AppThemeMode themeMode;
  final ReaderTheme readerTheme;
  final double readerFontSize;
  final double readerLineHeight;
  final ReaderFont readerFont;
  final bool aiEnabled;
  final String aiBaseUrl;
  final String aiModel;

  /// Target host for which the user explicitly granted third-party AI data
  /// transmission consent (Apple Guideline 5.1.2(i)). Automatically cleared
  /// whenever [aiBaseUrl] switches to a different host.
  final String? aiConsentedHost;

  /// Optional extractive AI ad-paragraph filtering for web imports.
  /// AI only returns paragraph indices to drop and NEVER rewrites body prose.
  final bool aiDeepCleaningEnabled;

  /// Optional web search API provider for models without native browsing.
  final WebSearchProvider webSearchProvider;
  final bool onboardingDone;

  AppSettings copyWith({
    AppThemeMode? themeMode,
    ReaderTheme? readerTheme,
    double? readerFontSize,
    double? readerLineHeight,
    ReaderFont? readerFont,
    bool? aiEnabled,
    String? aiBaseUrl,
    String? aiModel,
    String? aiConsentedHost,
    bool clearAiConsentedHost = false,
    bool? aiDeepCleaningEnabled,
    WebSearchProvider? webSearchProvider,
    bool? onboardingDone,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      readerTheme: readerTheme ?? this.readerTheme,
      readerFontSize: (readerFontSize ?? this.readerFontSize).clamp(13.0, 30.0),
      readerLineHeight: (readerLineHeight ?? this.readerLineHeight).clamp(
        1.25,
        2.2,
      ),
      readerFont: readerFont ?? this.readerFont,
      aiEnabled: aiEnabled ?? this.aiEnabled,
      aiBaseUrl: aiBaseUrl ?? this.aiBaseUrl,
      aiModel: aiModel ?? this.aiModel,
      aiConsentedHost: clearAiConsentedHost
          ? null
          : (aiConsentedHost ?? this.aiConsentedHost),
      aiDeepCleaningEnabled:
          aiDeepCleaningEnabled ?? this.aiDeepCleaningEnabled,
      webSearchProvider: webSearchProvider ?? this.webSearchProvider,
      onboardingDone: onboardingDone ?? this.onboardingDone,
    );
  }
}

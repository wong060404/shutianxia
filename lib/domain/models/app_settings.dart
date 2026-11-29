import 'package:meta/meta.dart';

import 'audio_models.dart';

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
  sage,
  night;

  static ReaderTheme fromName(String? value) {
    return switch (value) {
      'sepia' => ReaderTheme.sepia,
      'sage' => ReaderTheme.sage,
      'night' => ReaderTheme.night,
      _ => ReaderTheme.paper,
    };
  }
}

enum ReaderFont {
  serif,
  sans,
  kai,
  rounded,
  fangsong,
  heiti,
  system;

  static ReaderFont fromName(String? value) {
    return switch (value) {
      'sans' => ReaderFont.sans,
      'kai' => ReaderFont.kai,
      'rounded' => ReaderFont.rounded,
      'fangsong' => ReaderFont.fangsong,
      'heiti' => ReaderFont.heiti,
      'system' => ReaderFont.system,
      _ => ReaderFont.serif,
    };
  }
}

/// Metadata for a user-imported local TrueType/OpenType reading font
/// (`.ttf` / `.otf` / `.ttc`) stored in app documents and registered at
/// runtime via Flutter's `FontLoader`.
@immutable
class CustomReaderFont {
  const CustomReaderFont({
    required this.id,
    required this.displayName,
    required this.familyName,
    required this.fileName,
  });

  final String id;
  final String displayName;
  final String familyName;
  final String fileName;

  Map<String, dynamic> toJson() => {
    'id': id,
    'displayName': displayName,
    'familyName': familyName,
    'fileName': fileName,
  };

  static CustomReaderFont? fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final displayName = (json['displayName'] as String?)?.trim() ?? '';
    final familyName = (json['familyName'] as String?)?.trim() ?? '';
    final fileName = (json['fileName'] as String?)?.trim() ?? '';
    if (id.isEmpty ||
        displayName.isEmpty ||
        familyName.isEmpty ||
        fileName.isEmpty) {
      return null;
    }
    return CustomReaderFont(
      id: id,
      displayName: displayName,
      familyName: familyName,
      fileName: fileName,
    );
  }
}

/// Reading layout flow: horizontal paginated pages vs continuous vertical scroll
/// (the two signature modes across Apple Books, WeRead, Kindle, and Legado).
enum ReaderFlowMode {
  paginated,
  scrolled;

  static ReaderFlowMode fromName(String? value) {
    return switch (value) {
      'scrolled' => ReaderFlowMode.scrolled,
      _ => ReaderFlowMode.paginated,
    };
  }
}

/// Page-turn visual transition effect for horizontal paginated reading.
enum ReaderPageTurnEffect {
  simulation,
  cover,
  slide,
  fade,
  none;

  static ReaderPageTurnEffect fromName(String? value) {
    return switch (value) {
      'cover' => ReaderPageTurnEffect.cover,
      'slide' => ReaderPageTurnEffect.slide,
      'fade' => ReaderPageTurnEffect.fade,
      'none' => ReaderPageTurnEffect.none,
      _ => ReaderPageTurnEffect.simulation,
    };
  }
}

/// Tap-zone behavior when tapping the left/right edges of a paginated page.
enum ReaderTapTurnMode {
  /// Left zone -> previous page, center -> menu, right zone -> next page.
  standard,

  /// Both left & right zones advance to the next page (comfortable one-handed
  /// reading; swipe right still turns back to the previous page).
  oneHandNext;

  static ReaderTapTurnMode fromName(String? value) {
    return switch (value) {
      'oneHandNext' => ReaderTapTurnMode.oneHandNext,
      _ => ReaderTapTurnMode.standard,
    };
  }
}

/// Horizontal page margin comfort presets.
enum ReaderMarginPreset {
  compact(14.0),
  standard(22.0),
  generous(32.0);

  const ReaderMarginPreset(this.horizontalPadding);

  final double horizontalPadding;

  static ReaderMarginPreset fromName(String? value) {
    return switch (value) {
      'compact' => ReaderMarginPreset.compact,
      'generous' => ReaderMarginPreset.generous,
      _ => ReaderMarginPreset.standard,
    };
  }
}

/// Live, non-destructive Traditional ↔ Simplified Chinese reading conversion.
/// Never mutates stored book files, keeping bookmarks & highlights aligned 1:1.
enum ReaderScriptMode {
  original,
  traditional,
  simplified;

  static ReaderScriptMode fromName(String? value) {
    return switch (value) {
      'traditional' => ReaderScriptMode.traditional,
      'simplified' => ReaderScriptMode.simplified,
      _ => ReaderScriptMode.original,
    };
  }
}

/// Paragraph horizontal alignment in the reader canvas.
enum ReaderTextAlign {
  start,
  justify;

  static ReaderTextAlign fromName(String? value) {
    return switch (value) {
      'justify' => ReaderTextAlign.justify,
      _ => ReaderTextAlign.start,
    };
  }
}

/// Bookshelf layout mode: detailed list cards vs classic hardcover cover grid.
enum LibraryViewMode {
  list,
  grid;

  static LibraryViewMode fromName(String? value) {
    return switch (value) {
      'grid' => LibraryViewMode.grid,
      _ => LibraryViewMode.list,
    };
  }
}

/// Bookshelf sort order options.
enum LibrarySortOrder {
  recent,
  title,
  progress,
  added;

  static LibrarySortOrder fromName(String? value) {
    return switch (value) {
      'title' => LibrarySortOrder.title,
      'progress' => LibrarySortOrder.progress,
      'added' => LibrarySortOrder.added,
      _ => LibrarySortOrder.recent,
    };
  }
}

/// Optional third-party web search API used alongside standard non-browsing
/// OpenAI-compatible models (such as DeepSeek) for public web book discovery.
enum WebSearchProvider {
  none,
  bocha,
  zhipu,
  tavily,
  brave;

  static WebSearchProvider fromName(String? value) {
    return switch (value) {
      'bocha' => WebSearchProvider.bocha,
      'zhipu' => WebSearchProvider.zhipu,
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
    this.readerLetterSpacing = 0.4,
    this.readerParagraphSpacing = 8.0,
    this.readerFont = ReaderFont.serif,
    this.customFontFamily,
    this.readerFlowMode = ReaderFlowMode.paginated,
    this.readerPageTurnEffect = ReaderPageTurnEffect.simulation,
    this.readerTapTurnMode = ReaderTapTurnMode.standard,
    this.readerMarginPreset = ReaderMarginPreset.standard,
    this.readerScriptMode = ReaderScriptMode.original,
    this.readerTextAlign = ReaderTextAlign.start,
    this.readerFirstLineIndent = false,
    this.readerShowStatusBar = true,
    this.readerAutoReadEnabled = false,
    this.readerAutoReadSpeed = 1.0,
    this.readerBrightnessDim = 0.0,
    this.libraryViewMode = LibraryViewMode.list,
    this.librarySortOrder = LibrarySortOrder.recent,
    this.pinnedBookIds = const <String>[],
    this.aiEnabled = false,
    this.aiBaseUrl = defaultAiBaseUrl,
    this.aiModel = defaultAiModel,
    this.aiConsentedHost,
    this.aiDeepCleaningEnabled = false,
    this.webSearchProvider = WebSearchProvider.none,
    this.audioTtsEngine = TtsEngineType.iosSystem,
    this.audioNarrationMode = AudioNarrationMode.multiRoleRule,
    this.audioSpeechLanguage = AudioSpeechLanguage.mandarin,
    this.audioDramaMode = true,
    this.audioPlaybackRate = 1.0,
    this.audioDefaultNarratorPresetId = 'narrator_warm_m',
    this.audioDefaultDialoguePresetId = 'char_heroine_f',
    this.audioSystemVoiceId,
    this.audioCloudBaseUrl = defaultAudioCloudBaseUrl,
    this.audioCloudModel = defaultAudioCloudModel,
    this.audioCloudConsentedHost,
    this.onboardingDone = false,
  });

  static const String defaultAiBaseUrl = 'https://api.openai.com/v1';
  static const String defaultAiModel = 'gpt-4o-mini';
  static const String defaultAudioCloudBaseUrl = 'https://api.openai.com/v1';
  static const String defaultAudioCloudModel = 'gpt-4o-mini-tts';
  static const AppSettings defaults = AppSettings();

  final AppThemeMode themeMode;
  final ReaderTheme readerTheme;
  final double readerFontSize;
  final double readerLineHeight;
  final double readerLetterSpacing;

  /// Vertical breathing space (logical px, `0.0`–`24.0`) inserted between
  /// paragraphs in both paginated and scrolled reading modes.
  final double readerParagraphSpacing;
  final ReaderFont readerFont;

  /// Registered `FontLoader` family name of an active user-imported `.ttf`/`.otf`
  /// font; when non-null, overrides the built-in [readerFont].
  final String? customFontFamily;
  final ReaderFlowMode readerFlowMode;
  final ReaderPageTurnEffect readerPageTurnEffect;
  final ReaderTapTurnMode readerTapTurnMode;
  final ReaderMarginPreset readerMarginPreset;
  final ReaderScriptMode readerScriptMode;
  final ReaderTextAlign readerTextAlign;
  final bool readerFirstLineIndent;
  final bool readerShowStatusBar;

  /// Whether the optional Auto-Read shortcut & speed controls are enabled
  /// (defaults to `false`; even when `true`, opening a book never auto-starts).
  final bool readerAutoReadEnabled;
  final double readerAutoReadSpeed;

  /// Optional eye-care dimming veil (`0.0` = off, up to `0.6` = extra dim for
  /// late-night reading without needing invasive OS screen brightness permissions).
  final double readerBrightnessDim;
  final LibraryViewMode libraryViewMode;
  final LibrarySortOrder librarySortOrder;

  /// Book IDs pinned to the top of the bookshelf by the user.
  final List<String> pinnedBookIds;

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

  // Audiobook / Multi-Role TTS settings
  final TtsEngineType audioTtsEngine;
  final AudioNarrationMode audioNarrationMode;
  final AudioSpeechLanguage audioSpeechLanguage;
  final bool audioDramaMode;
  final double audioPlaybackRate;
  final String audioDefaultNarratorPresetId;
  final String audioDefaultDialoguePresetId;
  final String? audioSystemVoiceId;
  final String audioCloudBaseUrl;
  final String audioCloudModel;
  final String? audioCloudConsentedHost;

  final bool onboardingDone;

  bool isBookPinned(String bookId) => pinnedBookIds.contains(bookId);

  AppSettings copyWith({
    AppThemeMode? themeMode,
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
    LibraryViewMode? libraryViewMode,
    LibrarySortOrder? librarySortOrder,
    List<String>? pinnedBookIds,
    bool? aiEnabled,
    String? aiBaseUrl,
    String? aiModel,
    String? aiConsentedHost,
    bool clearAiConsentedHost = false,
    bool? aiDeepCleaningEnabled,
    WebSearchProvider? webSearchProvider,
    TtsEngineType? audioTtsEngine,
    AudioNarrationMode? audioNarrationMode,
    AudioSpeechLanguage? audioSpeechLanguage,
    bool? audioDramaMode,
    double? audioPlaybackRate,
    String? audioDefaultNarratorPresetId,
    String? audioDefaultDialoguePresetId,
    String? audioSystemVoiceId,
    bool clearAudioSystemVoiceId = false,
    String? audioCloudBaseUrl,
    String? audioCloudModel,
    String? audioCloudConsentedHost,
    bool clearAudioCloudConsentedHost = false,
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
      readerLetterSpacing: (readerLetterSpacing ?? this.readerLetterSpacing)
          .clamp(0.0, 3.0),
      readerParagraphSpacing:
          (readerParagraphSpacing ?? this.readerParagraphSpacing).clamp(
            0.0,
            24.0,
          ),
      readerFont: readerFont ?? this.readerFont,
      customFontFamily: clearCustomFontFamily
          ? null
          : (customFontFamily ?? this.customFontFamily),
      readerFlowMode: readerFlowMode ?? this.readerFlowMode,
      readerPageTurnEffect: readerPageTurnEffect ?? this.readerPageTurnEffect,
      readerTapTurnMode: readerTapTurnMode ?? this.readerTapTurnMode,
      readerMarginPreset: readerMarginPreset ?? this.readerMarginPreset,
      readerScriptMode: readerScriptMode ?? this.readerScriptMode,
      readerTextAlign: readerTextAlign ?? this.readerTextAlign,
      readerFirstLineIndent:
          readerFirstLineIndent ?? this.readerFirstLineIndent,
      readerShowStatusBar: readerShowStatusBar ?? this.readerShowStatusBar,
      readerAutoReadEnabled:
          readerAutoReadEnabled ?? this.readerAutoReadEnabled,
      readerAutoReadSpeed: (readerAutoReadSpeed ?? this.readerAutoReadSpeed)
          .clamp(0.5, 3.0),
      readerBrightnessDim: (readerBrightnessDim ?? this.readerBrightnessDim)
          .clamp(0.0, 0.6),
      libraryViewMode: libraryViewMode ?? this.libraryViewMode,
      librarySortOrder: librarySortOrder ?? this.librarySortOrder,
      pinnedBookIds: pinnedBookIds == null
          ? this.pinnedBookIds
          : List<String>.unmodifiable(pinnedBookIds),
      aiEnabled: aiEnabled ?? this.aiEnabled,
      aiBaseUrl: aiBaseUrl ?? this.aiBaseUrl,
      aiModel: aiModel ?? this.aiModel,
      aiConsentedHost: clearAiConsentedHost
          ? null
          : (aiConsentedHost ?? this.aiConsentedHost),
      aiDeepCleaningEnabled:
          aiDeepCleaningEnabled ?? this.aiDeepCleaningEnabled,
      webSearchProvider: webSearchProvider ?? this.webSearchProvider,
      audioTtsEngine: audioTtsEngine ?? this.audioTtsEngine,
      audioNarrationMode: audioNarrationMode ?? this.audioNarrationMode,
      audioSpeechLanguage: audioSpeechLanguage ?? this.audioSpeechLanguage,
      audioDramaMode: audioDramaMode ?? this.audioDramaMode,
      audioPlaybackRate: (audioPlaybackRate ?? this.audioPlaybackRate).clamp(
        0.5,
        2.0,
      ),
      audioDefaultNarratorPresetId:
          audioDefaultNarratorPresetId ?? this.audioDefaultNarratorPresetId,
      audioDefaultDialoguePresetId:
          audioDefaultDialoguePresetId ?? this.audioDefaultDialoguePresetId,
      audioSystemVoiceId: clearAudioSystemVoiceId
          ? null
          : (audioSystemVoiceId ?? this.audioSystemVoiceId),
      audioCloudBaseUrl: audioCloudBaseUrl ?? this.audioCloudBaseUrl,
      audioCloudModel: audioCloudModel ?? this.audioCloudModel,
      audioCloudConsentedHost: clearAudioCloudConsentedHost
          ? null
          : (audioCloudConsentedHost ?? this.audioCloudConsentedHost),
      onboardingDone: onboardingDone ?? this.onboardingDone,
    );
  }
}

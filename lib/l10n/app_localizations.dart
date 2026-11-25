import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In zh, this message translates to:
  /// **'書天下'**
  String get appTitle;

  /// No description provided for @tabLibrary.
  ///
  /// In zh, this message translates to:
  /// **'書架'**
  String get tabLibrary;

  /// No description provided for @tabDiscover.
  ///
  /// In zh, this message translates to:
  /// **'找書'**
  String get tabDiscover;

  /// No description provided for @tabAudio.
  ///
  /// In zh, this message translates to:
  /// **'聽書'**
  String get tabAudio;

  /// No description provided for @tabSettings.
  ///
  /// In zh, this message translates to:
  /// **'設定'**
  String get tabSettings;

  /// No description provided for @libraryEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'書架還是空的'**
  String get libraryEmptyTitle;

  /// No description provided for @libraryEmptySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'可透過公版書目錄搜尋經典文學，或匯入您擁有閱讀權利的本地 EPUB / TXT 檔案。'**
  String get libraryEmptySubtitle;

  /// No description provided for @discoverPlaceholderTitle.
  ///
  /// In zh, this message translates to:
  /// **'合法公版書目錄（建置中）'**
  String get discoverPlaceholderTitle;

  /// No description provided for @discoverPlaceholderSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'支援可擴充書源架構；公版狀態依來源法域判定，請確認符合您所在地之版權法規。'**
  String get discoverPlaceholderSubtitle;

  /// No description provided for @audioReservedTitle.
  ///
  /// In zh, this message translates to:
  /// **'多角色 AI 聽書（架構已預留）'**
  String get audioReservedTitle;

  /// No description provided for @audioReservedSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'底層已預留多角色音色（VoiceRole）、原文偏移同步（DialogueSpan）與獨立音訊快取，後續版本將支援類似有聲劇的多角色朗讀。'**
  String get audioReservedSubtitle;

  /// No description provided for @settingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'設定'**
  String get settingsTitle;

  /// No description provided for @settingsLanguageSection.
  ///
  /// In zh, this message translates to:
  /// **'語言與字體顯示'**
  String get settingsLanguageSection;

  /// No description provided for @settingsLanguageLabel.
  ///
  /// In zh, this message translates to:
  /// **'介面語言（繁／簡即時切換）'**
  String get settingsLanguageLabel;

  /// No description provided for @languageSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟隨系統'**
  String get languageSystem;

  /// No description provided for @languageZhHant.
  ///
  /// In zh, this message translates to:
  /// **'繁體中文'**
  String get languageZhHant;

  /// No description provided for @languageZhHans.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get languageZhHans;

  /// No description provided for @settingsAiSection.
  ///
  /// In zh, this message translates to:
  /// **'AI 擴充功能（BYOK 遠端 API）'**
  String get settingsAiSection;

  /// No description provided for @settingsAiNotice.
  ///
  /// In zh, this message translates to:
  /// **'僅預留遠端 HTTPS API Key 接入，不連線本地網路模型；傳送任何章節片段前皆須經您明確同意。'**
  String get settingsAiNotice;

  /// No description provided for @settingsLegalSection.
  ///
  /// In zh, this message translates to:
  /// **'隱私與法務資訊'**
  String get settingsLegalSection;

  /// No description provided for @settingsLegalNotice.
  ///
  /// In zh, this message translates to:
  /// **'本應用不內建任何書籍、無自家後端伺服器、無追蹤分析。所有書籍與閱讀進度均儲存在您的裝置上。'**
  String get settingsLegalNotice;

  /// 書庫書籍總數
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 本書'**
  String bookCount(int count);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hans':
            return AppLocalizationsZhHans();
          case 'Hant':
            return AppLocalizationsZhHant();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

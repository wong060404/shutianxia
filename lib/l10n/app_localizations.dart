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

  /// No description provided for @actionCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get actionCancel;

  /// No description provided for @actionClose.
  ///
  /// In zh, this message translates to:
  /// **'關閉'**
  String get actionClose;

  /// No description provided for @actionDismissNotice.
  ///
  /// In zh, this message translates to:
  /// **'關閉提示'**
  String get actionDismissNotice;

  /// No description provided for @actionRetry.
  ///
  /// In zh, this message translates to:
  /// **'重試'**
  String get actionRetry;

  /// No description provided for @actionSkip.
  ///
  /// In zh, this message translates to:
  /// **'略過'**
  String get actionSkip;

  /// No description provided for @actionNext.
  ///
  /// In zh, this message translates to:
  /// **'下一步'**
  String get actionNext;

  /// No description provided for @actionGetStarted.
  ///
  /// In zh, this message translates to:
  /// **'開始使用'**
  String get actionGetStarted;

  /// No description provided for @actionConfirmDelete.
  ///
  /// In zh, this message translates to:
  /// **'確認刪除'**
  String get actionConfirmDelete;

  /// No description provided for @startupInitFailed.
  ///
  /// In zh, this message translates to:
  /// **'初始化本地書庫失敗'**
  String get startupInitFailed;

  /// No description provided for @licensePublicDomain.
  ///
  /// In zh, this message translates to:
  /// **'公版書'**
  String get licensePublicDomain;

  /// No description provided for @licenseUserOwned.
  ///
  /// In zh, this message translates to:
  /// **'自帶書籍'**
  String get licenseUserOwned;

  /// No description provided for @licenseOfficialSample.
  ///
  /// In zh, this message translates to:
  /// **'官方試讀'**
  String get licenseOfficialSample;

  /// No description provided for @licenseMetadataOnly.
  ///
  /// In zh, this message translates to:
  /// **'僅供參考'**
  String get licenseMetadataOnly;

  /// No description provided for @licenseBlocked.
  ///
  /// In zh, this message translates to:
  /// **'已封鎖'**
  String get licenseBlocked;

  /// No description provided for @onboardingTitle1.
  ///
  /// In zh, this message translates to:
  /// **'歡迎使用書天下'**
  String get onboardingTitle1;

  /// No description provided for @onboardingBody1.
  ///
  /// In zh, this message translates to:
  /// **'純本地優先、零追蹤、免登入帳號的中文閱讀器。\n支援繁體中文與简体中文於 App 內即時切換。'**
  String get onboardingBody1;

  /// No description provided for @onboardingTitle2.
  ///
  /// In zh, this message translates to:
  /// **'合法來源與裝置私密儲存'**
  String get onboardingTitle2;

  /// No description provided for @onboardingBody2.
  ///
  /// In zh, this message translates to:
  /// **'本應用不內建任何書籍，僅支援合法公版書目錄與您擁有閱讀權利的本地 EPUB / TXT / BookPack 檔案，且不破解任何 DRM。'**
  String get onboardingBody2;

  /// No description provided for @onboardingTitle3.
  ///
  /// In zh, this message translates to:
  /// **'可選 BYOK AI 與聽書預留'**
  String get onboardingTitle3;

  /// No description provided for @onboardingBody3.
  ///
  /// In zh, this message translates to:
  /// **'可選接入您的遠端 HTTPS AI API Key 整理章節標題（不碰正文、傳送前必經明確同意）；底層亦已預留多角色有聲聽書架構。'**
  String get onboardingBody3;

  /// No description provided for @onboardingSampleBook1.
  ///
  /// In zh, this message translates to:
  /// **'三國演義'**
  String get onboardingSampleBook1;

  /// No description provided for @onboardingSampleBook2.
  ///
  /// In zh, this message translates to:
  /// **'紅樓夢'**
  String get onboardingSampleBook2;

  /// No description provided for @onboardingSampleBook3.
  ///
  /// In zh, this message translates to:
  /// **'詩經'**
  String get onboardingSampleBook3;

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

  /// No description provided for @libraryBookMeta.
  ///
  /// In zh, this message translates to:
  /// **'{author} · {chapters} 章 · 約 {words} 字'**
  String libraryBookMeta(String author, int chapters, int words);

  /// No description provided for @libraryReadPercent.
  ///
  /// In zh, this message translates to:
  /// **'已讀 {percent}%'**
  String libraryReadPercent(int percent);

  /// No description provided for @discoverTabCatalog.
  ///
  /// In zh, this message translates to:
  /// **'公版書目錄'**
  String get discoverTabCatalog;

  /// No description provided for @discoverTabLocal.
  ///
  /// In zh, this message translates to:
  /// **'匯入本地檔案'**
  String get discoverTabLocal;

  /// No description provided for @discoverSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜尋書名或作者（例如：三國、紅樓夢、Austen）'**
  String get discoverSearchHint;

  /// No description provided for @discoverSearchButton.
  ///
  /// In zh, this message translates to:
  /// **'搜尋'**
  String get discoverSearchButton;

  /// No description provided for @discoverFilterChinese.
  ///
  /// In zh, this message translates to:
  /// **'中文優先'**
  String get discoverFilterChinese;

  /// No description provided for @discoverFilterAllLanguages.
  ///
  /// In zh, this message translates to:
  /// **'全部語言'**
  String get discoverFilterAllLanguages;

  /// No description provided for @discoverRegionDisclaimer.
  ///
  /// In zh, this message translates to:
  /// **'法域提示：目前公版目錄依美國版權法（Project Gutenberg）判定；若您位於其他地區，請自行確認當地版權法規。'**
  String get discoverRegionDisclaimer;

  /// No description provided for @discoverEmptyPrompt.
  ///
  /// In zh, this message translates to:
  /// **'輸入關鍵字搜尋合法公版經典，或直接點「搜尋」瀏覽熱門中文公版書。'**
  String get discoverEmptyPrompt;

  /// No description provided for @discoverLoadMore.
  ///
  /// In zh, this message translates to:
  /// **'載入更多結果'**
  String get discoverLoadMore;

  /// No description provided for @discoverLoadingMore.
  ///
  /// In zh, this message translates to:
  /// **'載入中…'**
  String get discoverLoadingMore;

  /// No description provided for @discoverImportAction.
  ///
  /// In zh, this message translates to:
  /// **'匯入'**
  String get discoverImportAction;

  /// No description provided for @discoverRestrictedAction.
  ///
  /// In zh, this message translates to:
  /// **'受限'**
  String get discoverRestrictedAction;

  /// No description provided for @discoverUnverifiedSuffix.
  ///
  /// In zh, this message translates to:
  /// **'（未確認公版，僅供參考）'**
  String get discoverUnverifiedSuffix;

  /// No description provided for @discoverLocalCardTitle.
  ///
  /// In zh, this message translates to:
  /// **'匯入您裝置上的電子書'**
  String get discoverLocalCardTitle;

  /// No description provided for @discoverLocalCardBody.
  ///
  /// In zh, this message translates to:
  /// **'• 支援格式：無 DRM 的 EPUB（.epub）、純文字（.txt，自動辨識 UTF-8 / UTF-16 / 繁體 Big5 / 簡體 GBK）、以及書天下 BookPack（.wbook.zip）。\n• 安全防護：自動於背景執行緒解析，並具備檔案上限、Zip-Slip 與 Zip Bomb 防護。\n• 匯入前須先完成個人合法權利聲明。'**
  String get discoverLocalCardBody;

  /// No description provided for @discoverPickLocalFile.
  ///
  /// In zh, this message translates to:
  /// **'選擇本地檔案'**
  String get discoverPickLocalFile;

  /// No description provided for @discoverImporting.
  ///
  /// In zh, this message translates to:
  /// **'正在解析與匯入…'**
  String get discoverImporting;

  /// No description provided for @discoverFileTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'所選檔案超過 50 MB 安全上限，已中止載入以保護裝置記憶體。'**
  String get discoverFileTooLarge;

  /// No description provided for @attestationTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地匯入權利聲明'**
  String get attestationTitle;

  /// No description provided for @attestationBody.
  ///
  /// In zh, this message translates to:
  /// **'即將匯入「{fileName}」。\n\n請確認您對此檔案擁有合法閱讀與個人使用權利，且檔案不含 DRM 保護。本應用僅將檔案儲存在您的本機裝置上，不會上傳至開發者伺服器。'**
  String attestationBody(String fileName);

  /// No description provided for @attestationConfirm.
  ///
  /// In zh, this message translates to:
  /// **'我確認有權使用並匯入'**
  String get attestationConfirm;

  /// No description provided for @duplicateTitle.
  ///
  /// In zh, this message translates to:
  /// **'書架已有相同書籍'**
  String get duplicateTitle;

  /// No description provided for @duplicateBody.
  ///
  /// In zh, this message translates to:
  /// **'偵測到《{title}》已存在於您的書架中。您要直接開啟既有書籍，還是仍匯入為新副本？'**
  String duplicateBody(String title);

  /// No description provided for @duplicateOpenExisting.
  ///
  /// In zh, this message translates to:
  /// **'開啟既有書籍'**
  String get duplicateOpenExisting;

  /// No description provided for @duplicateImportCopy.
  ///
  /// In zh, this message translates to:
  /// **'匯入新副本'**
  String get duplicateImportCopy;

  /// No description provided for @bookDetailTitle.
  ///
  /// In zh, this message translates to:
  /// **'書籍詳情'**
  String get bookDetailTitle;

  /// No description provided for @bookDetailLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法載入書籍內容。'**
  String get bookDetailLoadFailed;

  /// No description provided for @bookDetailStartReading.
  ///
  /// In zh, this message translates to:
  /// **'開始閱讀'**
  String get bookDetailStartReading;

  /// No description provided for @bookDetailContinueReading.
  ///
  /// In zh, this message translates to:
  /// **'繼續閱讀（{percent}%）'**
  String bookDetailContinueReading(int percent);

  /// No description provided for @bookDetailAiCardTitle.
  ///
  /// In zh, this message translates to:
  /// **'AI 章節標題整理（可選 BYOK）'**
  String get bookDetailAiCardTitle;

  /// No description provided for @bookDetailAiCardDesc.
  ///
  /// In zh, this message translates to:
  /// **'僅傳送前 24 章開頭片段（每章最多 500 字）以建議清晰章節名，絕不修改正文。'**
  String get bookDetailAiCardDesc;

  /// No description provided for @bookDetailAiSuggest.
  ///
  /// In zh, this message translates to:
  /// **'建議章節標題'**
  String get bookDetailAiSuggest;

  /// No description provided for @bookDetailAiBusy.
  ///
  /// In zh, this message translates to:
  /// **'整理中…'**
  String get bookDetailAiBusy;

  /// No description provided for @bookDetailAiRestore.
  ///
  /// In zh, this message translates to:
  /// **'一鍵還原原標題'**
  String get bookDetailAiRestore;

  /// No description provided for @aiConsentTitle.
  ///
  /// In zh, this message translates to:
  /// **'第三方 AI 資料外傳同意'**
  String get aiConsentTitle;

  /// No description provided for @aiConsentBody.
  ///
  /// In zh, this message translates to:
  /// **'您即將使用 BYOK AI 章節標題建議功能。\n\n• 傳送範圍：最多前 24 章、每章開頭 500 字（不傳送整書全文）。\n• 接收對象：{host}（由您自行設定之遠端 API 服務）。\n• 正文保護：AI 只回傳建議標題，絕不改寫正文，且可隨時一鍵還原原標題。\n\n請勿將不願提供給第三方 AI 服務商的私人敏感文件送出。是否同意傳送至 {host}？'**
  String aiConsentBody(String host);

  /// No description provided for @aiConsentApprove.
  ///
  /// In zh, this message translates to:
  /// **'同意並傳送'**
  String get aiConsentApprove;

  /// No description provided for @bookDetailAudioCardTitle.
  ///
  /// In zh, this message translates to:
  /// **'多角色 AI 聽書（預留模組）'**
  String get bookDetailAudioCardTitle;

  /// No description provided for @bookDetailAudioCardDesc.
  ///
  /// In zh, this message translates to:
  /// **'已內建離線中文引號對白拆解引擎，可先預覽第一章旁白與對白區段；後續版本將接入多角色 AI 語音合成。'**
  String get bookDetailAudioCardDesc;

  /// No description provided for @bookDetailAudioPreviewButton.
  ///
  /// In zh, this message translates to:
  /// **'預覽第一章對白拆解'**
  String get bookDetailAudioPreviewButton;

  /// No description provided for @bookDetailAudioPreviewResult.
  ///
  /// In zh, this message translates to:
  /// **'拆解結果：共 {total} 段（對白 {dialogue} 段 / 旁白 {narration} 段）'**
  String bookDetailAudioPreviewResult(int total, int dialogue, int narration);

  /// No description provided for @bookDetailExportPack.
  ///
  /// In zh, this message translates to:
  /// **'匯出 BookPack 書包'**
  String get bookDetailExportPack;

  /// No description provided for @bookDetailExportingPack.
  ///
  /// In zh, this message translates to:
  /// **'正在打包 BookPack…'**
  String get bookDetailExportingPack;

  /// No description provided for @bookDetailExportPackSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'產生可攜式 .wbook.zip 並透過系統分享'**
  String get bookDetailExportPackSubtitle;

  /// No description provided for @bookPackPgDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'匯出 BookPack 合規選項'**
  String get bookPackPgDialogTitle;

  /// No description provided for @bookPackPgDialogBody.
  ///
  /// In zh, this message translates to:
  /// **'此書來自 Project Gutenberg。為符合 Project Gutenberg 商標授權條款，請選擇匯出方式：\n\n• 附帶完整授權頁（預設）：保留來源標註並於書包內附帶完整授權聲明。\n• 去商標純公版匯出：移除所有 Project Gutenberg 商標名稱。'**
  String get bookPackPgDialogBody;

  /// No description provided for @bookPackPgStripTrademark.
  ///
  /// In zh, this message translates to:
  /// **'去商標匯出'**
  String get bookPackPgStripTrademark;

  /// No description provided for @bookPackPgIncludeLicense.
  ///
  /// In zh, this message translates to:
  /// **'附帶授權頁匯出'**
  String get bookPackPgIncludeLicense;

  /// No description provided for @bookDetailDeleteBook.
  ///
  /// In zh, this message translates to:
  /// **'從書架刪除'**
  String get bookDetailDeleteBook;

  /// No description provided for @deleteDialogTitle.
  ///
  /// In zh, this message translates to:
  /// **'刪除書籍'**
  String get deleteDialogTitle;

  /// No description provided for @deleteDialogBody.
  ///
  /// In zh, this message translates to:
  /// **'確定要刪除《{title}》與其本地快取、閱讀進度嗎？此操作無法復原。'**
  String deleteDialogBody(String title);

  /// No description provided for @bookDetailLicenseNoticeTitle.
  ///
  /// In zh, this message translates to:
  /// **'原始授權聲明（License Notice）'**
  String get bookDetailLicenseNoticeTitle;

  /// No description provided for @bookDetailChaptersPreview.
  ///
  /// In zh, this message translates to:
  /// **'章節目錄（前 {count} 章）'**
  String bookDetailChaptersPreview(int count);

  /// No description provided for @bookDetailOriginalTitlePrefix.
  ///
  /// In zh, this message translates to:
  /// **'原標題：{title}'**
  String bookDetailOriginalTitlePrefix(String title);

  /// No description provided for @readerTitleFallback.
  ///
  /// In zh, this message translates to:
  /// **'閱讀器'**
  String get readerTitleFallback;

  /// No description provided for @readerBookNotFound.
  ///
  /// In zh, this message translates to:
  /// **'找不到已開啟的書籍內容。'**
  String get readerBookNotFound;

  /// No description provided for @readerEmptyChapter.
  ///
  /// In zh, this message translates to:
  /// **'本章暫無文字內容'**
  String get readerEmptyChapter;

  /// No description provided for @readerTocTooltip.
  ///
  /// In zh, this message translates to:
  /// **'目錄'**
  String get readerTocTooltip;

  /// No description provided for @readerSettingsTooltip.
  ///
  /// In zh, this message translates to:
  /// **'閱讀設定'**
  String get readerSettingsTooltip;

  /// No description provided for @readerTocHeader.
  ///
  /// In zh, this message translates to:
  /// **'目錄（共 {count} 章）'**
  String readerTocHeader(int count);

  /// No description provided for @readerPrevChapter.
  ///
  /// In zh, this message translates to:
  /// **'上一章'**
  String get readerPrevChapter;

  /// No description provided for @readerNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'下一章'**
  String get readerNextChapter;

  /// No description provided for @readerFooterStatus.
  ///
  /// In zh, this message translates to:
  /// **'第 {chapter}/{totalChapters} 章 · {page}/{totalPages} 頁'**
  String readerFooterStatus(
    int chapter,
    int totalChapters,
    int page,
    int totalPages,
  );

  /// No description provided for @readerSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'閱讀排版設定'**
  String get readerSettingsTitle;

  /// No description provided for @readerThemeLabel.
  ///
  /// In zh, this message translates to:
  /// **'閱讀背景'**
  String get readerThemeLabel;

  /// No description provided for @readerThemePaper.
  ///
  /// In zh, this message translates to:
  /// **'紙張'**
  String get readerThemePaper;

  /// No description provided for @readerThemeSepia.
  ///
  /// In zh, this message translates to:
  /// **'護眼'**
  String get readerThemeSepia;

  /// No description provided for @readerThemeNight.
  ///
  /// In zh, this message translates to:
  /// **'夜間'**
  String get readerThemeNight;

  /// No description provided for @readerFontLabel.
  ///
  /// In zh, this message translates to:
  /// **'字體風格'**
  String get readerFontLabel;

  /// No description provided for @readerFontSerif.
  ///
  /// In zh, this message translates to:
  /// **'明體 / 襯線'**
  String get readerFontSerif;

  /// No description provided for @readerFontSans.
  ///
  /// In zh, this message translates to:
  /// **'黑體 / 無襯線'**
  String get readerFontSans;

  /// No description provided for @readerFontSizeLabel.
  ///
  /// In zh, this message translates to:
  /// **'字級大小'**
  String get readerFontSizeLabel;

  /// No description provided for @readerLineHeightLabel.
  ///
  /// In zh, this message translates to:
  /// **'行距倍數'**
  String get readerLineHeightLabel;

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

  /// No description provided for @audioPickBookHeading.
  ///
  /// In zh, this message translates to:
  /// **'從書架選擇一本書預覽多角色對白拆解'**
  String get audioPickBookHeading;

  /// No description provided for @audioNoBooksNotice.
  ///
  /// In zh, this message translates to:
  /// **'書架目前還沒有書籍，請先從「找書」匯入公版書或本地檔案。'**
  String get audioNoBooksNotice;

  /// No description provided for @audioBookSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'{author} · {chapters} 章'**
  String audioBookSubtitle(String author, int chapters);

  /// No description provided for @audioPreviewAction.
  ///
  /// In zh, this message translates to:
  /// **'拆解預覽'**
  String get audioPreviewAction;

  /// No description provided for @audioLatestPreviewTitle.
  ///
  /// In zh, this message translates to:
  /// **'最近一次章節拆解（{chapterId}）'**
  String audioLatestPreviewTitle(String chapterId);

  /// No description provided for @audioLatestPreviewStats.
  ///
  /// In zh, this message translates to:
  /// **'總區段：{total} · 角色對白：{dialogue} · 旁白：{narration}'**
  String audioLatestPreviewStats(int total, int dialogue, int narration);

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

  /// No description provided for @settingsThemeLabel.
  ///
  /// In zh, this message translates to:
  /// **'外觀主題'**
  String get settingsThemeLabel;

  /// No description provided for @themeSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟隨系統'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In zh, this message translates to:
  /// **'淺色'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get themeDark;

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

  /// No description provided for @settingsAiEnableSwitch.
  ///
  /// In zh, this message translates to:
  /// **'啟用 BYOK AI 章節標題建議'**
  String get settingsAiEnableSwitch;

  /// No description provided for @settingsAiBaseUrlLabel.
  ///
  /// In zh, this message translates to:
  /// **'遠端 HTTPS API Base URL'**
  String get settingsAiBaseUrlLabel;

  /// No description provided for @settingsAiModelLabel.
  ///
  /// In zh, this message translates to:
  /// **'模型名稱'**
  String get settingsAiModelLabel;

  /// No description provided for @settingsAiKeySavedLabel.
  ///
  /// In zh, this message translates to:
  /// **'API Key（已安全儲存，輸入新值可覆蓋）'**
  String get settingsAiKeySavedLabel;

  /// No description provided for @settingsAiKeyInputLabel.
  ///
  /// In zh, this message translates to:
  /// **'輸入您的 API Key'**
  String get settingsAiKeyInputLabel;

  /// No description provided for @settingsAiSaveButton.
  ///
  /// In zh, this message translates to:
  /// **'儲存 AI 設定'**
  String get settingsAiSaveButton;

  /// No description provided for @settingsAiSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已儲存 BYOK AI 設定'**
  String get settingsAiSavedToast;

  /// No description provided for @settingsAiClearKeyButton.
  ///
  /// In zh, this message translates to:
  /// **'清除 API Key'**
  String get settingsAiClearKeyButton;

  /// No description provided for @settingsAiRevokeConsent.
  ///
  /// In zh, this message translates to:
  /// **'撤銷外傳同意（{host}）'**
  String settingsAiRevokeConsent(String host);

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

  /// No description provided for @settingsDataDisclosure.
  ///
  /// In zh, this message translates to:
  /// **'外部請求揭露：\n1. 搜尋公版書時，會將搜尋關鍵字傳送至對應公版書目錄（預設 gutendex.com）。\n2. 僅當您手動啟用並點擊 AI 章節標題功能、且明確同意目標主機後，才會傳送前 24 章開頭片段至您指定的遠端 HTTPS 服務。\n3. 公版書狀態依來源法域（美國法）判定，請依您所在地之版權法規使用。'**
  String get settingsDataDisclosure;

  /// No description provided for @settingsPrivacyPolicyButton.
  ///
  /// In zh, this message translates to:
  /// **'檢視隱私權政策'**
  String get settingsPrivacyPolicyButton;

  /// No description provided for @settingsOpenSourceLicensesButton.
  ///
  /// In zh, this message translates to:
  /// **'檢視開源授權條款'**
  String get settingsOpenSourceLicensesButton;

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

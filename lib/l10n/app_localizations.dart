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
  /// **'可選接入您的遠端 HTTPS AI API Key 進行智慧找書與整理章節標題（不碰正文、傳送前必經明確同意）；底層亦已預留多角色有聲聽書架構。'**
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
  /// **'可透過 AI 找書與公版書庫搜尋經典文學，或匯入您擁有閱讀權利的本地 EPUB / TXT 檔案。'**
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
  /// **'AI 找書'**
  String get discoverTabCatalog;

  /// No description provided for @discoverTabLocal.
  ///
  /// In zh, this message translates to:
  /// **'匯入本地檔案'**
  String get discoverTabLocal;

  /// No description provided for @discoverSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'書名、自然語言描述，或貼上公開 https:// 網址'**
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

  /// No description provided for @discoverSourceAll.
  ///
  /// In zh, this message translates to:
  /// **'全部來源'**
  String get discoverSourceAll;

  /// No description provided for @discoverSourceWikisource.
  ///
  /// In zh, this message translates to:
  /// **'維基文庫'**
  String get discoverSourceWikisource;

  /// No description provided for @discoverSourceArchive.
  ///
  /// In zh, this message translates to:
  /// **'公版典藏'**
  String get discoverSourceArchive;

  /// No description provided for @discoverSourceWeb.
  ///
  /// In zh, this message translates to:
  /// **'網路公開'**
  String get discoverSourceWeb;

  /// No description provided for @discoverQuickPicksTitle.
  ///
  /// In zh, this message translates to:
  /// **'精選公版經典 · 點擊即搜'**
  String get discoverQuickPicksTitle;

  /// No description provided for @discoverQuickPick1.
  ///
  /// In zh, this message translates to:
  /// **'三國演義'**
  String get discoverQuickPick1;

  /// No description provided for @discoverQuickPick2.
  ///
  /// In zh, this message translates to:
  /// **'紅樓夢'**
  String get discoverQuickPick2;

  /// No description provided for @discoverQuickPick3.
  ///
  /// In zh, this message translates to:
  /// **'西遊記'**
  String get discoverQuickPick3;

  /// No description provided for @discoverQuickPick4.
  ///
  /// In zh, this message translates to:
  /// **'史記'**
  String get discoverQuickPick4;

  /// No description provided for @discoverQuickPick5.
  ///
  /// In zh, this message translates to:
  /// **'詩經'**
  String get discoverQuickPick5;

  /// No description provided for @discoverAiBadge.
  ///
  /// In zh, this message translates to:
  /// **'AI 推薦'**
  String get discoverAiBadge;

  /// No description provided for @discoverAiSearchActiveHint.
  ///
  /// In zh, this message translates to:
  /// **'AI 智慧找書已就緒（將並行檢索公版書庫並協助展開搜尋）'**
  String get discoverAiSearchActiveHint;

  /// No description provided for @discoverAiSearchSetupHint.
  ///
  /// In zh, this message translates to:
  /// **'提示：在「設定」接入您的 AI API Key 即可啟用自然語言 AI 找書與深度清洗。'**
  String get discoverAiSearchSetupHint;

  /// No description provided for @discoverRegionDisclaimer.
  ///
  /// In zh, this message translates to:
  /// **'來源說明：預設即時並行檢索維基文庫、Internet Archive 與 Project Gutenberg 公開典藏；匯入任意公開網頁前須經您確認合法閱讀權利。'**
  String get discoverRegionDisclaimer;

  /// No description provided for @discoverEmptyPrompt.
  ///
  /// In zh, this message translates to:
  /// **'輸入書名、自然語言（如「三國謀略經典」），或直接貼上公開 HTTPS 網頁連結；也可直接點「搜尋」瀏覽精選中文經典。'**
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

  /// No description provided for @discoverImportWebAction.
  ///
  /// In zh, this message translates to:
  /// **'純文字匯入'**
  String get discoverImportWebAction;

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

  /// No description provided for @discoverWebAttestationTitle.
  ///
  /// In zh, this message translates to:
  /// **'公開網頁匯入權利聲明'**
  String get discoverWebAttestationTitle;

  /// No description provided for @discoverWebAttestationBody.
  ///
  /// In zh, this message translates to:
  /// **'即將從以下公開網頁提取純文字並儲存至您的本機書架：\n{url}\n\n請確認您對此內容擁有合法閱讀權限（例如公有領域、開放授權或作者公開發布）。本應用僅進行標準純文字排版，不繞過任何付費牆、登入限制或人機驗證。'**
  String discoverWebAttestationBody(String url);

  /// No description provided for @discoverWebAttestationConfirm.
  ///
  /// In zh, this message translates to:
  /// **'確認合法並提取純文字'**
  String get discoverWebAttestationConfirm;

  /// No description provided for @aiSearchConsentTitle.
  ///
  /// In zh, this message translates to:
  /// **'第三方 AI 找書外傳同意'**
  String get aiSearchConsentTitle;

  /// No description provided for @aiSearchConsentBody.
  ///
  /// In zh, this message translates to:
  /// **'您即將使用 BYOK AI 找書功能。\n\n• 傳送範圍：僅傳送您本次輸入的搜尋關鍵字與簡繁偏好。\n• 接收對象：{host}（由您自行設定之遠端 API 服務）。\n• 隱私保護：絕不傳送您的本地書架清單或閱讀紀錄。\n\n是否同意將查詢傳送至 {host}？'**
  String aiSearchConsentBody(String host);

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
  /// **'所選檔案超過 200 MB 安全上限，已中止載入以保護裝置記憶體。'**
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
  /// **'支援任何 OpenAI 相容之遠端 HTTPS API（如 DeepSeek、通義千問、智譜 GLM、Kimi、OpenAI、OpenRouter、Perplexity），用於 AI 找書、章節標題整理與可選去廣告清洗；外傳前必經明確同意。'**
  String get settingsAiNotice;

  /// No description provided for @settingsAiEnableSwitch.
  ///
  /// In zh, this message translates to:
  /// **'啟用 BYOK AI（智慧找書與標題整理）'**
  String get settingsAiEnableSwitch;

  /// No description provided for @settingsAiDeepCleanSwitch.
  ///
  /// In zh, this message translates to:
  /// **'深度 AI 網頁去廣告清洗'**
  String get settingsAiDeepCleanSwitch;

  /// No description provided for @settingsAiDeepCleanSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'僅標記並移除網頁廣告／導覽殘留段落，絕不改寫正文（會略微增加 API 用量）。'**
  String get settingsAiDeepCleanSubtitle;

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

  /// No description provided for @settingsWebSearchSectionLabel.
  ///
  /// In zh, this message translates to:
  /// **'選配聯網搜尋 API（供無內建聯網之模型發現公開網頁）'**
  String get settingsWebSearchSectionLabel;

  /// No description provided for @settingsWebSearchNone.
  ///
  /// In zh, this message translates to:
  /// **'停用'**
  String get settingsWebSearchNone;

  /// No description provided for @settingsWebSearchTavily.
  ///
  /// In zh, this message translates to:
  /// **'Tavily'**
  String get settingsWebSearchTavily;

  /// No description provided for @settingsWebSearchBrave.
  ///
  /// In zh, this message translates to:
  /// **'Brave'**
  String get settingsWebSearchBrave;

  /// No description provided for @settingsWebSearchKeySavedLabel.
  ///
  /// In zh, this message translates to:
  /// **'聯網搜尋 API Key（已安全儲存，輸入新值可覆蓋）'**
  String get settingsWebSearchKeySavedLabel;

  /// No description provided for @settingsWebSearchKeyInputLabel.
  ///
  /// In zh, this message translates to:
  /// **'輸入 {provider} API Key'**
  String settingsWebSearchKeyInputLabel(String provider);

  /// No description provided for @settingsWebSearchClearKeyButton.
  ///
  /// In zh, this message translates to:
  /// **'清除搜尋 Key'**
  String get settingsWebSearchClearKeyButton;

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
  /// **'外部請求揭露：\n1. 搜尋公版書時，會將搜尋關鍵字傳送至公開典藏目錄（維基文庫 zh.wikisource.org、Internet Archive、Project Gutenberg）。\n2. 僅當您手動啟用 BYOK AI 並明確同意目標主機後，才會將找書查詢、章節開頭或待檢段落送至您自行設定之遠端 HTTPS API（以及您選配之博查／智譜／Tavily／Brave 搜尋 API）。\n3. 匯入公開網頁前須經您確認合法閱讀權限；所有公版書狀態請依您所在地之版權法規使用。'**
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

  /// No description provided for @actionSave.
  ///
  /// In zh, this message translates to:
  /// **'儲存'**
  String get actionSave;

  /// No description provided for @libraryContinueReadingTitle.
  ///
  /// In zh, this message translates to:
  /// **'繼續閱讀'**
  String get libraryContinueReadingTitle;

  /// No description provided for @libraryContinueReadingButton.
  ///
  /// In zh, this message translates to:
  /// **'立即續讀'**
  String get libraryContinueReadingButton;

  /// No description provided for @libraryRemainingMinutes.
  ///
  /// In zh, this message translates to:
  /// **'約剩 {minutes} 分鐘'**
  String libraryRemainingMinutes(int minutes);

  /// No description provided for @libraryStatsSummary.
  ///
  /// In zh, this message translates to:
  /// **'今日閱讀 {minutes} 分鐘 · 連續 {days} 天'**
  String libraryStatsSummary(int minutes, int days);

  /// No description provided for @librarySearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜尋書架書名或作者'**
  String get librarySearchHint;

  /// No description provided for @librarySearchNoMatches.
  ///
  /// In zh, this message translates to:
  /// **'書架中找不到符合條件的書籍'**
  String get librarySearchNoMatches;

  /// No description provided for @librarySortRecent.
  ///
  /// In zh, this message translates to:
  /// **'最近閱讀'**
  String get librarySortRecent;

  /// No description provided for @librarySortTitle.
  ///
  /// In zh, this message translates to:
  /// **'書名排序'**
  String get librarySortTitle;

  /// No description provided for @librarySortProgress.
  ///
  /// In zh, this message translates to:
  /// **'閱讀進度'**
  String get librarySortProgress;

  /// No description provided for @librarySortAdded.
  ///
  /// In zh, this message translates to:
  /// **'匯入時間'**
  String get librarySortAdded;

  /// No description provided for @libraryViewListTooltip.
  ///
  /// In zh, this message translates to:
  /// **'清單檢視'**
  String get libraryViewListTooltip;

  /// No description provided for @libraryViewGridTooltip.
  ///
  /// In zh, this message translates to:
  /// **'書櫃封面牆'**
  String get libraryViewGridTooltip;

  /// No description provided for @libraryQuickDetails.
  ///
  /// In zh, this message translates to:
  /// **'查看詳情'**
  String get libraryQuickDetails;

  /// No description provided for @readerThemeSage.
  ///
  /// In zh, this message translates to:
  /// **'竹青'**
  String get readerThemeSage;

  /// No description provided for @readerFlowModeLabel.
  ///
  /// In zh, this message translates to:
  /// **'翻頁方式'**
  String get readerFlowModeLabel;

  /// No description provided for @readerFlowPaginated.
  ///
  /// In zh, this message translates to:
  /// **'左右翻頁'**
  String get readerFlowPaginated;

  /// No description provided for @readerFlowScrolled.
  ///
  /// In zh, this message translates to:
  /// **'上下滾動'**
  String get readerFlowScrolled;

  /// No description provided for @readerMarginLabel.
  ///
  /// In zh, this message translates to:
  /// **'頁面邊距'**
  String get readerMarginLabel;

  /// No description provided for @readerMarginCompact.
  ///
  /// In zh, this message translates to:
  /// **'窄'**
  String get readerMarginCompact;

  /// No description provided for @readerMarginStandard.
  ///
  /// In zh, this message translates to:
  /// **'標準'**
  String get readerMarginStandard;

  /// No description provided for @readerMarginGenerous.
  ///
  /// In zh, this message translates to:
  /// **'寬'**
  String get readerMarginGenerous;

  /// No description provided for @readerDimLabel.
  ///
  /// In zh, this message translates to:
  /// **'夜間護眼降亮度'**
  String get readerDimLabel;

  /// No description provided for @readerSearchTooltip.
  ///
  /// In zh, this message translates to:
  /// **'書內搜尋'**
  String get readerSearchTooltip;

  /// No description provided for @readerBookmarkAddTooltip.
  ///
  /// In zh, this message translates to:
  /// **'加入書籤'**
  String get readerBookmarkAddTooltip;

  /// No description provided for @readerBookmarkRemoveTooltip.
  ///
  /// In zh, this message translates to:
  /// **'移除書籤'**
  String get readerBookmarkRemoveTooltip;

  /// No description provided for @readerBookmarkAddedToast.
  ///
  /// In zh, this message translates to:
  /// **'已加入書籤'**
  String get readerBookmarkAddedToast;

  /// No description provided for @readerBookmarkRemovedToast.
  ///
  /// In zh, this message translates to:
  /// **'已移除書籤'**
  String get readerBookmarkRemovedToast;

  /// No description provided for @readerNoteTooltip.
  ///
  /// In zh, this message translates to:
  /// **'畫線與筆記'**
  String get readerNoteTooltip;

  /// No description provided for @readerNightToggleTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切換日夜閱讀'**
  String get readerNightToggleTooltip;

  /// No description provided for @readerNavTabToc.
  ///
  /// In zh, this message translates to:
  /// **'目錄'**
  String get readerNavTabToc;

  /// No description provided for @readerNavTabBookmarks.
  ///
  /// In zh, this message translates to:
  /// **'書籤'**
  String get readerNavTabBookmarks;

  /// No description provided for @readerNavTabNotes.
  ///
  /// In zh, this message translates to:
  /// **'筆記'**
  String get readerNavTabNotes;

  /// No description provided for @readerTocSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'篩選章節標題'**
  String get readerTocSearchHint;

  /// No description provided for @readerBookmarksEmpty.
  ///
  /// In zh, this message translates to:
  /// **'這本書還沒有書籤。\n閱讀時點擊右上角書籤圖示即可收藏當前頁。'**
  String get readerBookmarksEmpty;

  /// No description provided for @readerNotesEmpty.
  ///
  /// In zh, this message translates to:
  /// **'這本書還沒有畫線摘錄與筆記。\n點擊工具列「筆記」即可摘錄金句並寫下心得。'**
  String get readerNotesEmpty;

  /// No description provided for @readerAddNoteTitle.
  ///
  /// In zh, this message translates to:
  /// **'新增畫線摘錄與筆記'**
  String get readerAddNoteTitle;

  /// No description provided for @readerNoteQuoteLabel.
  ///
  /// In zh, this message translates to:
  /// **'摘錄原文'**
  String get readerNoteQuoteLabel;

  /// No description provided for @readerNoteInputLabel.
  ///
  /// In zh, this message translates to:
  /// **'個人心得筆記（可留空）'**
  String get readerNoteInputLabel;

  /// No description provided for @readerNoteColorLabel.
  ///
  /// In zh, this message translates to:
  /// **'畫線墨色'**
  String get readerNoteColorLabel;

  /// No description provided for @readerNoteColorVermilion.
  ///
  /// In zh, this message translates to:
  /// **'朱砂'**
  String get readerNoteColorVermilion;

  /// No description provided for @readerNoteColorCeladon.
  ///
  /// In zh, this message translates to:
  /// **'青瓷'**
  String get readerNoteColorCeladon;

  /// No description provided for @readerNoteColorAmber.
  ///
  /// In zh, this message translates to:
  /// **'古銅'**
  String get readerNoteColorAmber;

  /// No description provided for @readerNoteSave.
  ///
  /// In zh, this message translates to:
  /// **'儲存摘錄'**
  String get readerNoteSave;

  /// No description provided for @readerNoteSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已儲存畫線與筆記'**
  String get readerNoteSavedToast;

  /// No description provided for @readerNotesExportAction.
  ///
  /// In zh, this message translates to:
  /// **'匯出筆記（Markdown）'**
  String get readerNotesExportAction;

  /// No description provided for @readerInBookSearchTitle.
  ///
  /// In zh, this message translates to:
  /// **'書內全文搜尋'**
  String get readerInBookSearchTitle;

  /// No description provided for @readerInBookSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'輸入人物、地名或句子關鍵字'**
  String get readerInBookSearchHint;

  /// No description provided for @readerInBookSearchPrompt.
  ///
  /// In zh, this message translates to:
  /// **'輸入關鍵字以檢索全書所有章節'**
  String get readerInBookSearchPrompt;

  /// No description provided for @readerInBookSearchNoMatches.
  ///
  /// In zh, this message translates to:
  /// **'全書找不到相符內容'**
  String get readerInBookSearchNoMatches;

  /// No description provided for @readerInBookSearchCount.
  ///
  /// In zh, this message translates to:
  /// **'找到 {count} 處結果'**
  String readerInBookSearchCount(int count);

  /// No description provided for @readerScrolledNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'繼續閱讀下一章：{title}'**
  String readerScrolledNextChapter(String title);

  /// No description provided for @readerScrolledEndOfBook.
  ///
  /// In zh, this message translates to:
  /// **'已讀至本書末尾'**
  String get readerScrolledEndOfBook;

  /// No description provided for @readerScrubberChapterPreview.
  ///
  /// In zh, this message translates to:
  /// **'第 {current}/{total} 章 · {title}'**
  String readerScrubberChapterPreview(int current, int total, String title);

  /// No description provided for @bookDetailEditMetadataTooltip.
  ///
  /// In zh, this message translates to:
  /// **'編輯書名與作者'**
  String get bookDetailEditMetadataTooltip;

  /// No description provided for @bookDetailEditMetadataTitle.
  ///
  /// In zh, this message translates to:
  /// **'編輯書籍資訊'**
  String get bookDetailEditMetadataTitle;

  /// No description provided for @bookDetailEditTitleLabel.
  ///
  /// In zh, this message translates to:
  /// **'書名'**
  String get bookDetailEditTitleLabel;

  /// No description provided for @bookDetailEditAuthorLabel.
  ///
  /// In zh, this message translates to:
  /// **'作者'**
  String get bookDetailEditAuthorLabel;

  /// No description provided for @bookDetailMetadataSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已更新書籍資訊'**
  String get bookDetailMetadataSavedToast;

  /// No description provided for @bookDetailAnnotationsCardTitle.
  ///
  /// In zh, this message translates to:
  /// **'書籤與讀書筆記'**
  String get bookDetailAnnotationsCardTitle;

  /// No description provided for @bookDetailAnnotationsSummary.
  ///
  /// In zh, this message translates to:
  /// **'{bookmarks} 個書籤 · {notes} 則畫線筆記'**
  String bookDetailAnnotationsSummary(int bookmarks, int notes);

  /// No description provided for @bookDetailAnnotationsEmpty.
  ///
  /// In zh, this message translates to:
  /// **'尚未建立書籤或筆記，開始閱讀即可隨時摘錄金句。'**
  String get bookDetailAnnotationsEmpty;

  /// No description provided for @bookDetailViewAllChapters.
  ///
  /// In zh, this message translates to:
  /// **'查看全部 {count} 章'**
  String bookDetailViewAllChapters(int count);

  /// No description provided for @audioRoleNarrator.
  ///
  /// In zh, this message translates to:
  /// **'旁白'**
  String get audioRoleNarrator;

  /// No description provided for @audioRoleDialogue.
  ///
  /// In zh, this message translates to:
  /// **'角色對白'**
  String get audioRoleDialogue;

  /// No description provided for @audioScriptPreviewHeading.
  ///
  /// In zh, this message translates to:
  /// **'對白劇本拆解預覽（前 {count} 段）'**
  String audioScriptPreviewHeading(int count);

  /// No description provided for @settingsAiPresetsLabel.
  ///
  /// In zh, this message translates to:
  /// **'常用服務商快速填入（僅填入網址與建議模型，仍使用您自有 API Key）'**
  String get settingsAiPresetsLabel;

  /// No description provided for @settingsAiStatusReady.
  ///
  /// In zh, this message translates to:
  /// **'AI 已就緒：{model}'**
  String settingsAiStatusReady(String model);

  /// No description provided for @settingsAiStatusReadyNativeWeb.
  ///
  /// In zh, this message translates to:
  /// **'AI 已就緒：{model} · 支援原生聯網找書'**
  String settingsAiStatusReadyNativeWeb(String model);

  /// No description provided for @settingsAiStatusKeyDisabled.
  ///
  /// In zh, this message translates to:
  /// **'已儲存 API Key，但尚未開啟上方「啟用 BYOK AI」開關'**
  String get settingsAiStatusKeyDisabled;

  /// No description provided for @settingsAiStatusMissingKey.
  ///
  /// In zh, this message translates to:
  /// **'已開啟開關，請輸入您的 API Key 並點擊儲存'**
  String get settingsAiStatusMissingKey;

  /// No description provided for @settingsAiStatusNotConfigured.
  ///
  /// In zh, this message translates to:
  /// **'尚未啟用 AI（目前僅檢索公版書庫）'**
  String get settingsAiStatusNotConfigured;

  /// No description provided for @settingsAiTestButton.
  ///
  /// In zh, this message translates to:
  /// **'測試連線'**
  String get settingsAiTestButton;

  /// No description provided for @settingsAiTestingButton.
  ///
  /// In zh, this message translates to:
  /// **'測試中…'**
  String get settingsAiTestingButton;

  /// No description provided for @settingsWebSearchBocha.
  ///
  /// In zh, this message translates to:
  /// **'博查'**
  String get settingsWebSearchBocha;

  /// No description provided for @settingsWebSearchZhipu.
  ///
  /// In zh, this message translates to:
  /// **'智譜'**
  String get settingsWebSearchZhipu;

  /// No description provided for @discoverAiDisabledBanner.
  ///
  /// In zh, this message translates to:
  /// **'偵測到您已儲存 API Key，但尚未開啟「啟用 BYOK AI」開關，搜尋目前尚未調用您的 AI。'**
  String get discoverAiDisabledBanner;

  /// No description provided for @discoverGoSettingsButton.
  ///
  /// In zh, this message translates to:
  /// **'前往設定'**
  String get discoverGoSettingsButton;

  /// No description provided for @discoverUnsupportedFileType.
  ///
  /// In zh, this message translates to:
  /// **'僅支援 .epub、.txt 與 .wbook.zip（BookPack）檔案。'**
  String get discoverUnsupportedFileType;

  /// No description provided for @discoverLocalReadFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法讀取所選檔案（若檔案位於 iCloud 雲碟，請先在「檔案」App 下載至本機後再匯入）。'**
  String get discoverLocalReadFailed;

  /// No description provided for @discoverBookSourcesChip.
  ///
  /// In zh, this message translates to:
  /// **'書源（{enabled}/{total}）'**
  String discoverBookSourcesChip(int enabled, int total);

  /// No description provided for @discoverSourceBookSource.
  ///
  /// In zh, this message translates to:
  /// **'內建書源'**
  String get discoverSourceBookSource;

  /// No description provided for @discoverBookSourceBadge.
  ///
  /// In zh, this message translates to:
  /// **'內建書源'**
  String get discoverBookSourceBadge;

  /// No description provided for @discoverImportBookSourceAction.
  ///
  /// In zh, this message translates to:
  /// **'書源匯入'**
  String get discoverImportBookSourceAction;

  /// No description provided for @discoverFallbackOnlineButton.
  ///
  /// In zh, this message translates to:
  /// **'改用網路搜尋'**
  String get discoverFallbackOnlineButton;

  /// No description provided for @bookSourceScreenTitle.
  ///
  /// In zh, this message translates to:
  /// **'內建書源管理'**
  String get bookSourceScreenTitle;

  /// No description provided for @bookSourceSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'篩選書源名稱、分組或網址'**
  String get bookSourceSearchHint;

  /// No description provided for @bookSourceSummaryBanner.
  ///
  /// In zh, this message translates to:
  /// **'已內建 {total} 條書源，其中 {executable} 條支援直連規則引擎（目前啟用 {enabled} 條）。搜尋時將優先從已啟用書源查找，查無結果再自動轉往網路搜尋。'**
  String bookSourceSummaryBanner(int total, int executable, int enabled);

  /// No description provided for @bookSourceFilterExecutable.
  ///
  /// In zh, this message translates to:
  /// **'可直接檢索'**
  String get bookSourceFilterExecutable;

  /// No description provided for @bookSourceFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部書源'**
  String get bookSourceFilterAll;

  /// No description provided for @bookSourceFilterEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已啟用'**
  String get bookSourceFilterEnabled;

  /// No description provided for @bookSourceEnableAllAction.
  ///
  /// In zh, this message translates to:
  /// **'啟用全部可用'**
  String get bookSourceEnableAllAction;

  /// No description provided for @bookSourceDisableAllAction.
  ///
  /// In zh, this message translates to:
  /// **'全部停用'**
  String get bookSourceDisableAllAction;

  /// No description provided for @bookSourceCompatExecutable.
  ///
  /// In zh, this message translates to:
  /// **'支援直連檢索'**
  String get bookSourceCompatExecutable;

  /// No description provided for @bookSourceCompatJs.
  ///
  /// In zh, this message translates to:
  /// **'需 JS 腳本（自動跳過）'**
  String get bookSourceCompatJs;

  /// No description provided for @bookSourceCompatLogin.
  ///
  /// In zh, this message translates to:
  /// **'需帳號登入（自動跳過）'**
  String get bookSourceCompatLogin;

  /// No description provided for @bookSourceCompatNonText.
  ///
  /// In zh, this message translates to:
  /// **'非文字書源（自動跳過）'**
  String get bookSourceCompatNonText;

  /// No description provided for @bookSourceCompatMissing.
  ///
  /// In zh, this message translates to:
  /// **'規則不完整（自動跳過）'**
  String get bookSourceCompatMissing;

  /// No description provided for @bookSourceEmptyFilter.
  ///
  /// In zh, this message translates to:
  /// **'找不到符合條件的書源。'**
  String get bookSourceEmptyFilter;

  /// No description provided for @organizeCardTitle.
  ///
  /// In zh, this message translates to:
  /// **'書本整理（去廣告與流暢排版）'**
  String get organizeCardTitle;

  /// No description provided for @organizeCardDesc.
  ///
  /// In zh, this message translates to:
  /// **'使用您加入的 API Key 與規則引擎去除廣告、網址浮水印、求票提示並修復異常斷行與標點，不改寫原文情節，並保留原文供隨時一鍵還原。'**
  String get organizeCardDesc;

  /// No description provided for @organizeStatusCount.
  ///
  /// In zh, this message translates to:
  /// **'已整理 {organized} / {total} 章'**
  String organizeStatusCount(int organized, int total);

  /// No description provided for @organizeStartButton.
  ///
  /// In zh, this message translates to:
  /// **'整理書本正文'**
  String get organizeStartButton;

  /// No description provided for @organizeCancelButton.
  ///
  /// In zh, this message translates to:
  /// **'中止整理'**
  String get organizeCancelButton;

  /// No description provided for @organizeRestoreButton.
  ///
  /// In zh, this message translates to:
  /// **'還原原始正文'**
  String get organizeRestoreButton;

  /// No description provided for @organizeProgressLabel.
  ///
  /// In zh, this message translates to:
  /// **'正在整理第 {done}/{total} 章：{title}'**
  String organizeProgressLabel(int done, int total, String title);

  /// No description provided for @organizeSheetTitle.
  ///
  /// In zh, this message translates to:
  /// **'選擇書本整理範圍與方式'**
  String get organizeSheetTitle;

  /// No description provided for @organizeScopeCurrent.
  ///
  /// In zh, this message translates to:
  /// **'僅整理目前閱讀章節'**
  String get organizeScopeCurrent;

  /// No description provided for @organizeScopeUnorganized.
  ///
  /// In zh, this message translates to:
  /// **'整理尚未整理的章節'**
  String get organizeScopeUnorganized;

  /// No description provided for @organizeScopeAll.
  ///
  /// In zh, this message translates to:
  /// **'重新整理全書章節'**
  String get organizeScopeAll;

  /// No description provided for @organizeUseAiToggleTitle.
  ///
  /// In zh, this message translates to:
  /// **'使用已設定的 AI API Key 深度整理'**
  String get organizeUseAiToggleTitle;

  /// No description provided for @organizeUseAiToggleSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'開啟後會將章節片段交由您的遠端 AI 去除隱藏廣告並優化流暢度；關閉則僅使用本地規則快速整理。'**
  String get organizeUseAiToggleSubtitle;

  /// No description provided for @organizeAiNotReadyHint.
  ///
  /// In zh, this message translates to:
  /// **'尚未啟用 AI API Key，目前將改用本地規則為您去除常見廣告與修復異常斷行。'**
  String get organizeAiNotReadyHint;

  /// No description provided for @organizeConsentTitle.
  ///
  /// In zh, this message translates to:
  /// **'確認傳送章節正文進行 AI 整理'**
  String get organizeConsentTitle;

  /// No description provided for @organizeConsentBody.
  ///
  /// In zh, this message translates to:
  /// **'書本整理功能會將所選章節的正文片段傳送至您自行設定的遠端 AI 主機（{host}），僅用於去除廣告雜訊與修復斷行標點，不會改寫劇情，且原始正文會完整保留於本機供您隨時還原。是否同意？'**
  String organizeConsentBody(String host);

  /// No description provided for @organizeConfirmStart.
  ///
  /// In zh, this message translates to:
  /// **'開始整理'**
  String get organizeConfirmStart;

  /// No description provided for @organizeRestoredToast.
  ///
  /// In zh, this message translates to:
  /// **'已還原 {count} 個章節的原始正文。'**
  String organizeRestoredToast(int count);

  /// No description provided for @readerOrganizeChapterTooltip.
  ///
  /// In zh, this message translates to:
  /// **'整理本章正文'**
  String get readerOrganizeChapterTooltip;

  /// No description provided for @discoverImportWaitNotice.
  ///
  /// In zh, this message translates to:
  /// **'正在背景解析並載入完整書籍內容，進度條完成後即可點選閱讀。'**
  String get discoverImportWaitNotice;

  /// No description provided for @libraryImportingWaitToast.
  ///
  /// In zh, this message translates to:
  /// **'書籍正在匯入與載入中，請待進度條完成後再點選閱讀。'**
  String get libraryImportingWaitToast;

  /// No description provided for @discoverPreviewScreenTitle.
  ///
  /// In zh, this message translates to:
  /// **'書籍詳情與目錄'**
  String get discoverPreviewScreenTitle;

  /// No description provided for @discoverPreviewViewDetailAction.
  ///
  /// In zh, this message translates to:
  /// **'詳情與目錄'**
  String get discoverPreviewViewDetailAction;

  /// No description provided for @discoverPreviewLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在載入完整書籍資訊與章節目錄…'**
  String get discoverPreviewLoading;

  /// No description provided for @discoverPreviewRetry.
  ///
  /// In zh, this message translates to:
  /// **'重新載入目錄'**
  String get discoverPreviewRetry;

  /// No description provided for @discoverPreviewSynopsisTitle.
  ///
  /// In zh, this message translates to:
  /// **'作品簡介'**
  String get discoverPreviewSynopsisTitle;

  /// No description provided for @discoverPreviewNoSynopsis.
  ///
  /// In zh, this message translates to:
  /// **'此來源暫未提供簡介，您可以透過下方章節目錄確認是否為所需版本。'**
  String get discoverPreviewNoSynopsis;

  /// No description provided for @discoverPreviewMetaSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'書籍資訊'**
  String get discoverPreviewMetaSectionTitle;

  /// No description provided for @discoverPreviewMetaSource.
  ///
  /// In zh, this message translates to:
  /// **'來源'**
  String get discoverPreviewMetaSource;

  /// No description provided for @discoverPreviewMetaCategory.
  ///
  /// In zh, this message translates to:
  /// **'分類'**
  String get discoverPreviewMetaCategory;

  /// No description provided for @discoverPreviewMetaWordCount.
  ///
  /// In zh, this message translates to:
  /// **'字數'**
  String get discoverPreviewMetaWordCount;

  /// No description provided for @discoverPreviewMetaLatest.
  ///
  /// In zh, this message translates to:
  /// **'最新章節'**
  String get discoverPreviewMetaLatest;

  /// No description provided for @discoverPreviewMetaFormat.
  ///
  /// In zh, this message translates to:
  /// **'格式'**
  String get discoverPreviewMetaFormat;

  /// No description provided for @discoverPreviewMetaLanguage.
  ///
  /// In zh, this message translates to:
  /// **'語言'**
  String get discoverPreviewMetaLanguage;

  /// No description provided for @discoverPreviewMetaUrl.
  ///
  /// In zh, this message translates to:
  /// **'來源網址'**
  String get discoverPreviewMetaUrl;

  /// No description provided for @discoverPreviewChaptersTitle.
  ///
  /// In zh, this message translates to:
  /// **'章節目錄（共 {count} 章）'**
  String discoverPreviewChaptersTitle(int count);

  /// No description provided for @discoverPreviewChapterSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜尋章節名稱或章號'**
  String get discoverPreviewChapterSearchHint;

  /// No description provided for @discoverPreviewChapterSearchNoMatches.
  ///
  /// In zh, this message translates to:
  /// **'找不到符合條件的章節'**
  String get discoverPreviewChapterSearchNoMatches;

  /// No description provided for @discoverPreviewOrderAsc.
  ///
  /// In zh, this message translates to:
  /// **'正序'**
  String get discoverPreviewOrderAsc;

  /// No description provided for @discoverPreviewOrderDesc.
  ///
  /// In zh, this message translates to:
  /// **'倒序'**
  String get discoverPreviewOrderDesc;

  /// No description provided for @discoverPreviewNoChaptersHint.
  ///
  /// In zh, this message translates to:
  /// **'此來源尚未提供線上章節清單。'**
  String get discoverPreviewNoChaptersHint;

  /// No description provided for @discoverPreviewImportButton.
  ///
  /// In zh, this message translates to:
  /// **'匯入並加入書架'**
  String get discoverPreviewImportButton;

  /// No description provided for @discoverPreviewOpenReaderButton.
  ///
  /// In zh, this message translates to:
  /// **'立即開始閱讀'**
  String get discoverPreviewOpenReaderButton;

  /// No description provided for @discoverPreviewAlreadyInLibrary.
  ///
  /// In zh, this message translates to:
  /// **'此書已在您的書架中'**
  String get discoverPreviewAlreadyInLibrary;

  /// No description provided for @discoverPreviewImportCopyButton.
  ///
  /// In zh, this message translates to:
  /// **'重新匯入副本'**
  String get discoverPreviewImportCopyButton;

  /// No description provided for @discoverPreviewOpenDetailButton.
  ///
  /// In zh, this message translates to:
  /// **'前往書庫詳情'**
  String get discoverPreviewOpenDetailButton;

  /// No description provided for @readerPageTurnEffectLabel.
  ///
  /// In zh, this message translates to:
  /// **'翻頁特效'**
  String get readerPageTurnEffectLabel;

  /// No description provided for @readerEffectSimulation.
  ///
  /// In zh, this message translates to:
  /// **'仿真'**
  String get readerEffectSimulation;

  /// No description provided for @readerEffectCover.
  ///
  /// In zh, this message translates to:
  /// **'覆蓋'**
  String get readerEffectCover;

  /// No description provided for @readerEffectSlide.
  ///
  /// In zh, this message translates to:
  /// **'平移'**
  String get readerEffectSlide;

  /// No description provided for @readerEffectFade.
  ///
  /// In zh, this message translates to:
  /// **'淡入'**
  String get readerEffectFade;

  /// No description provided for @readerEffectNone.
  ///
  /// In zh, this message translates to:
  /// **'無動畫'**
  String get readerEffectNone;

  /// No description provided for @readerTapTurnModeLabel.
  ///
  /// In zh, this message translates to:
  /// **'點擊翻頁'**
  String get readerTapTurnModeLabel;

  /// No description provided for @readerTapStandard.
  ///
  /// In zh, this message translates to:
  /// **'左退右進'**
  String get readerTapStandard;

  /// No description provided for @readerTapOneHandNext.
  ///
  /// In zh, this message translates to:
  /// **'單手皆進'**
  String get readerTapOneHandNext;

  /// No description provided for @readerLetterSpacingLabel.
  ///
  /// In zh, this message translates to:
  /// **'字距調整'**
  String get readerLetterSpacingLabel;

  /// No description provided for @readerFirstLineIndentTitle.
  ///
  /// In zh, this message translates to:
  /// **'中文段首縮排（空兩格）'**
  String get readerFirstLineIndentTitle;

  /// No description provided for @readerShowStatusBarTitle.
  ///
  /// In zh, this message translates to:
  /// **'沉浸閱讀顯示頁眉與時間進度'**
  String get readerShowStatusBarTitle;

  /// No description provided for @readerAutoReadTooltip.
  ///
  /// In zh, this message translates to:
  /// **'自動閱讀'**
  String get readerAutoReadTooltip;

  /// No description provided for @readerAutoReadStopTooltip.
  ///
  /// In zh, this message translates to:
  /// **'結束自動閱讀'**
  String get readerAutoReadStopTooltip;

  /// No description provided for @readerAutoReadSpeedLabel.
  ///
  /// In zh, this message translates to:
  /// **'自動閱讀速度'**
  String get readerAutoReadSpeedLabel;

  /// No description provided for @readerAutoReadPause.
  ///
  /// In zh, this message translates to:
  /// **'暫停'**
  String get readerAutoReadPause;

  /// No description provided for @readerAutoReadResume.
  ///
  /// In zh, this message translates to:
  /// **'繼續'**
  String get readerAutoReadResume;

  /// No description provided for @readerAutoReadExit.
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get readerAutoReadExit;

  /// No description provided for @readerAutoReadFinishedToast.
  ///
  /// In zh, this message translates to:
  /// **'已自動閱讀至本書末尾'**
  String get readerAutoReadFinishedToast;

  /// No description provided for @settingsGroupGeneral.
  ///
  /// In zh, this message translates to:
  /// **'一般與閱讀'**
  String get settingsGroupGeneral;

  /// No description provided for @settingsGroupDiscovery.
  ///
  /// In zh, this message translates to:
  /// **'書源、搜尋與 AI'**
  String get settingsGroupDiscovery;

  /// No description provided for @settingsGroupAbout.
  ///
  /// In zh, this message translates to:
  /// **'隱私與關於'**
  String get settingsGroupAbout;

  /// No description provided for @settingsCatAppearanceTitle.
  ///
  /// In zh, this message translates to:
  /// **'外觀與語言'**
  String get settingsCatAppearanceTitle;

  /// No description provided for @settingsCatReadingTitle.
  ///
  /// In zh, this message translates to:
  /// **'閱讀與翻頁設定'**
  String get settingsCatReadingTitle;

  /// No description provided for @settingsCatBookSourcesTitle.
  ///
  /// In zh, this message translates to:
  /// **'內建書源管理'**
  String get settingsCatBookSourcesTitle;

  /// No description provided for @settingsCatAiTitle.
  ///
  /// In zh, this message translates to:
  /// **'AI 模型與書本整理'**
  String get settingsCatAiTitle;

  /// No description provided for @settingsCatWebSearchTitle.
  ///
  /// In zh, this message translates to:
  /// **'聯網搜尋 API'**
  String get settingsCatWebSearchTitle;

  /// No description provided for @settingsCatPrivacyTitle.
  ///
  /// In zh, this message translates to:
  /// **'隱私、法務與關於'**
  String get settingsCatPrivacyTitle;

  /// No description provided for @settingsCatPrivacySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'本地優先儲存 · 零追蹤分析 · v0.1.0'**
  String get settingsCatPrivacySubtitle;

  /// No description provided for @settingsWebSearchSaveButton.
  ///
  /// In zh, this message translates to:
  /// **'儲存聯網搜尋設定'**
  String get settingsWebSearchSaveButton;

  /// No description provided for @settingsWebSearchSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已儲存聯網搜尋設定'**
  String get settingsWebSearchSavedToast;

  /// No description provided for @settingsWebSearchConfiguredBadge.
  ///
  /// In zh, this message translates to:
  /// **'{provider}（已設定 Key）'**
  String settingsWebSearchConfiguredBadge(String provider);

  /// No description provided for @settingsWebSearchNeedsKeyBadge.
  ///
  /// In zh, this message translates to:
  /// **'{provider}（尚未填入 Key）'**
  String settingsWebSearchNeedsKeyBadge(String provider);

  /// No description provided for @settingsBookSourcesSummary.
  ///
  /// In zh, this message translates to:
  /// **'已啟用 {enabled} / {total} 條書源'**
  String settingsBookSourcesSummary(int enabled, int total);

  /// No description provided for @organizeModeSmartTitle.
  ///
  /// In zh, this message translates to:
  /// **'智慧省流（推薦，省 95%+ Token）'**
  String get organizeModeSmartTitle;

  /// No description provided for @organizeModeSmartDesc.
  ///
  /// In zh, this message translates to:
  /// **'優先本地移除重複浮水印與修復斷行，僅將疑似廣告或異常段落合併批次送交 AI 差異修補，乾淨章節 0 消耗。'**
  String get organizeModeSmartDesc;

  /// No description provided for @organizeModeDeepTitle.
  ///
  /// In zh, this message translates to:
  /// **'全文深度精修（高耗 Token）'**
  String get organizeModeDeepTitle;

  /// No description provided for @organizeModeDeepDesc.
  ///
  /// In zh, this message translates to:
  /// **'逐章將全文送交 AI 校對排版，僅建議於嚴重亂碼或 OCR 損毀書籍時使用。'**
  String get organizeModeDeepDesc;

  /// No description provided for @organizeTokenLiveUsage.
  ///
  /// In zh, this message translates to:
  /// **'目前消耗 {tokens} tokens · AI 請求 {requests} 次'**
  String organizeTokenLiveUsage(String tokens, int requests);

  /// No description provided for @readerFontKai.
  ///
  /// In zh, this message translates to:
  /// **'書卷楷體'**
  String get readerFontKai;

  /// No description provided for @readerFontRounded.
  ///
  /// In zh, this message translates to:
  /// **'溫潤圓體'**
  String get readerFontRounded;

  /// No description provided for @readerFontFangsong.
  ///
  /// In zh, this message translates to:
  /// **'雅緻仿宋'**
  String get readerFontFangsong;

  /// No description provided for @readerFontHeiti.
  ///
  /// In zh, this message translates to:
  /// **'渾厚黑體'**
  String get readerFontHeiti;

  /// No description provided for @readerFontSystem.
  ///
  /// In zh, this message translates to:
  /// **'系統預設'**
  String get readerFontSystem;

  /// No description provided for @readerFontImportButton.
  ///
  /// In zh, this message translates to:
  /// **'匯入自訂字體'**
  String get readerFontImportButton;

  /// No description provided for @readerFontImportHint.
  ///
  /// In zh, this message translates to:
  /// **'支援本機 .ttf / .otf 字體檔（如霞鶩文楷、思源宋體）'**
  String get readerFontImportHint;

  /// No description provided for @readerFontImportedToast.
  ///
  /// In zh, this message translates to:
  /// **'已匯入並套用字體：{name}'**
  String readerFontImportedToast(String name);

  /// No description provided for @readerFontDeletedToast.
  ///
  /// In zh, this message translates to:
  /// **'已移除自訂字體：{name}'**
  String readerFontDeletedToast(String name);

  /// No description provided for @readerAutoReadEnableTitle.
  ///
  /// In zh, this message translates to:
  /// **'啟用自動閱讀功能'**
  String get readerAutoReadEnableTitle;

  /// No description provided for @readerAutoReadEnableSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'預設關閉；主動開啟後才會顯示自動閱讀按鈕與速度設定，進入書籍時不會自動啟動。'**
  String get readerAutoReadEnableSubtitle;

  /// No description provided for @readerScriptModeLabel.
  ///
  /// In zh, this message translates to:
  /// **'正文繁簡轉換（不改動原書檔）'**
  String get readerScriptModeLabel;

  /// No description provided for @readerScriptOriginal.
  ///
  /// In zh, this message translates to:
  /// **'原文'**
  String get readerScriptOriginal;

  /// No description provided for @readerScriptTraditional.
  ///
  /// In zh, this message translates to:
  /// **'轉繁體'**
  String get readerScriptTraditional;

  /// No description provided for @readerScriptSimplified.
  ///
  /// In zh, this message translates to:
  /// **'轉簡體'**
  String get readerScriptSimplified;

  /// No description provided for @readerTextAlignLabel.
  ///
  /// In zh, this message translates to:
  /// **'文字對齊'**
  String get readerTextAlignLabel;

  /// No description provided for @readerTextAlignStart.
  ///
  /// In zh, this message translates to:
  /// **'靠左對齊'**
  String get readerTextAlignStart;

  /// No description provided for @readerTextAlignJustify.
  ///
  /// In zh, this message translates to:
  /// **'兩端對齊'**
  String get readerTextAlignJustify;

  /// No description provided for @readerParagraphSpacingLabel.
  ///
  /// In zh, this message translates to:
  /// **'段落間距'**
  String get readerParagraphSpacingLabel;

  /// No description provided for @readerChapterRemainingMinutes.
  ///
  /// In zh, this message translates to:
  /// **'本章約 {minutes} 分鐘'**
  String readerChapterRemainingMinutes(int minutes);

  /// No description provided for @readerChapterRemainingLessThanOne.
  ///
  /// In zh, this message translates to:
  /// **'本章 < 1 分鐘'**
  String get readerChapterRemainingLessThanOne;

  /// No description provided for @readerTocSortAscendingTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切換為倒序目錄'**
  String get readerTocSortAscendingTooltip;

  /// No description provided for @readerTocSortDescendingTooltip.
  ///
  /// In zh, this message translates to:
  /// **'切換為正序目錄'**
  String get readerTocSortDescendingTooltip;

  /// No description provided for @libraryPinBookAction.
  ///
  /// In zh, this message translates to:
  /// **'置頂書籍'**
  String get libraryPinBookAction;

  /// No description provided for @libraryUnpinBookAction.
  ///
  /// In zh, this message translates to:
  /// **'取消置頂'**
  String get libraryUnpinBookAction;

  /// No description provided for @libraryPinnedBadge.
  ///
  /// In zh, this message translates to:
  /// **'已置頂'**
  String get libraryPinnedBadge;

  /// No description provided for @libraryBookMoreTooltip.
  ///
  /// In zh, this message translates to:
  /// **'更多操作'**
  String get libraryBookMoreTooltip;

  /// No description provided for @libraryStatsGoalHint.
  ///
  /// In zh, this message translates to:
  /// **'目標 {minutes} 分鐘'**
  String libraryStatsGoalHint(int minutes);

  /// No description provided for @readingStatsSheetTitle.
  ///
  /// In zh, this message translates to:
  /// **'閱讀統計與每日目標'**
  String get readingStatsSheetTitle;

  /// No description provided for @readingStatsTodayLabel.
  ///
  /// In zh, this message translates to:
  /// **'今日閱讀'**
  String get readingStatsTodayLabel;

  /// No description provided for @readingStatsStreakLabel.
  ///
  /// In zh, this message translates to:
  /// **'連續閱讀'**
  String get readingStatsStreakLabel;

  /// No description provided for @readingStatsTotalLabel.
  ///
  /// In zh, this message translates to:
  /// **'累計時長'**
  String get readingStatsTotalLabel;

  /// No description provided for @readingStatsLast7DaysTitle.
  ///
  /// In zh, this message translates to:
  /// **'近 7 日閱讀紀錄'**
  String get readingStatsLast7DaysTitle;

  /// No description provided for @readingStatsDailyGoalTitle.
  ///
  /// In zh, this message translates to:
  /// **'每日閱讀目標'**
  String get readingStatsDailyGoalTitle;

  /// No description provided for @readingStatsGoalMinutesOption.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分鐘'**
  String readingStatsGoalMinutesOption(int minutes);

  /// No description provided for @readingStatsMinutesValue.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分鐘'**
  String readingStatsMinutesValue(int minutes);

  /// No description provided for @readingStatsDaysValue.
  ///
  /// In zh, this message translates to:
  /// **'{days} 天'**
  String readingStatsDaysValue(int days);

  /// No description provided for @readingStatsGoalProgressLabel.
  ///
  /// In zh, this message translates to:
  /// **'今日進度 {today} / {goal} 分鐘'**
  String readingStatsGoalProgressLabel(int today, int goal);

  /// No description provided for @bookDetailStartListeningButton.
  ///
  /// In zh, this message translates to:
  /// **'開始聽書'**
  String get bookDetailStartListeningButton;

  /// No description provided for @bookDetailContinueListeningButton.
  ///
  /// In zh, this message translates to:
  /// **'繼續聽書（{chapter}）'**
  String bookDetailContinueListeningButton(String chapter);

  /// No description provided for @readerListenTooltip.
  ///
  /// In zh, this message translates to:
  /// **'聽書朗讀'**
  String get readerListenTooltip;

  /// No description provided for @readerAudioPlayingBanner.
  ///
  /// In zh, this message translates to:
  /// **'朗讀中 · {speaker}'**
  String readerAudioPlayingBanner(String speaker);

  /// No description provided for @readerAudioPausedBanner.
  ///
  /// In zh, this message translates to:
  /// **'已暫停 · {speaker}'**
  String readerAudioPausedBanner(String speaker);

  /// No description provided for @readerAudioStopTooltip.
  ///
  /// In zh, this message translates to:
  /// **'結束聽書'**
  String get readerAudioStopTooltip;

  /// No description provided for @audioStageSubtitleIdle.
  ///
  /// In zh, this message translates to:
  /// **'隨時從書籍章節開啟沉浸式多角色有聲書'**
  String get audioStageSubtitleIdle;

  /// No description provided for @audioStageCurrentBookLabel.
  ///
  /// In zh, this message translates to:
  /// **'正在聆聽'**
  String get audioStageCurrentBookLabel;

  /// No description provided for @audioStageTranscriptTitle.
  ///
  /// In zh, this message translates to:
  /// **'同步字幕與段落（點擊跳轉）'**
  String get audioStageTranscriptTitle;

  /// No description provided for @audioStageBookshelfQuickStart.
  ///
  /// In zh, this message translates to:
  /// **'選擇書架書籍開始聽書'**
  String get audioStageBookshelfQuickStart;

  /// No description provided for @audioStageEmptyBookshelf.
  ///
  /// In zh, this message translates to:
  /// **'書架目前為空，先匯入或搜尋小說後即可一鍵聽書。'**
  String get audioStageEmptyBookshelf;

  /// No description provided for @audioStagePreviousSegment.
  ///
  /// In zh, this message translates to:
  /// **'上一句'**
  String get audioStagePreviousSegment;

  /// No description provided for @audioStageNextSegment.
  ///
  /// In zh, this message translates to:
  /// **'下一句'**
  String get audioStageNextSegment;

  /// No description provided for @audioStagePreviousChapter.
  ///
  /// In zh, this message translates to:
  /// **'上一章'**
  String get audioStagePreviousChapter;

  /// No description provided for @audioStageNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'下一章'**
  String get audioStageNextChapter;

  /// No description provided for @audioStageSpeedButton.
  ///
  /// In zh, this message translates to:
  /// **'{rate}x'**
  String audioStageSpeedButton(String rate);

  /// No description provided for @audioStageSleepButton.
  ///
  /// In zh, this message translates to:
  /// **'定時'**
  String get audioStageSleepButton;

  /// No description provided for @audioStageSleepRemaining.
  ///
  /// In zh, this message translates to:
  /// **'定時 {time}'**
  String audioStageSleepRemaining(String time);

  /// No description provided for @audioStageCastButton.
  ///
  /// In zh, this message translates to:
  /// **'音色與角色'**
  String get audioStageCastButton;

  /// No description provided for @audioStageEngineSettingsButton.
  ///
  /// In zh, this message translates to:
  /// **'語音引擎'**
  String get audioStageEngineSettingsButton;

  /// No description provided for @audioMiniPlayTooltip.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get audioMiniPlayTooltip;

  /// No description provided for @audioMiniPauseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'暫停'**
  String get audioMiniPauseTooltip;

  /// No description provided for @audioMiniCloseTooltip.
  ///
  /// In zh, this message translates to:
  /// **'關閉聽書'**
  String get audioMiniCloseTooltip;

  /// No description provided for @audioVoiceCastSheetTitle.
  ///
  /// In zh, this message translates to:
  /// **'音色配置與多角色旁白'**
  String get audioVoiceCastSheetTitle;

  /// No description provided for @audioNarrationModeLabel.
  ///
  /// In zh, this message translates to:
  /// **'配音模式'**
  String get audioNarrationModeLabel;

  /// No description provided for @audioNarrationModeSingle.
  ///
  /// In zh, this message translates to:
  /// **'單一旁白'**
  String get audioNarrationModeSingle;

  /// No description provided for @audioNarrationModeMultiRule.
  ///
  /// In zh, this message translates to:
  /// **'雙聲對話（0 消耗）'**
  String get audioNarrationModeMultiRule;

  /// No description provided for @audioNarrationModeMultiAi.
  ///
  /// In zh, this message translates to:
  /// **'AI 角色辨識'**
  String get audioNarrationModeMultiAi;

  /// No description provided for @audioNarrationModeSingleDesc.
  ///
  /// In zh, this message translates to:
  /// **'全章節使用同一位沉穩旁白音色朗讀，流暢穩定。'**
  String get audioNarrationModeSingleDesc;

  /// No description provided for @audioNarrationModeMultiRuleDesc.
  ///
  /// In zh, this message translates to:
  /// **'自動區分正文旁白與引號對白，無須消耗任何 AI Token。'**
  String get audioNarrationModeMultiRuleDesc;

  /// No description provided for @audioNarrationModeMultiAiDesc.
  ///
  /// In zh, this message translates to:
  /// **'搭配已設定的 AI 模型分析本章角色，為不同角色自動分配專屬音色。'**
  String get audioNarrationModeMultiAiDesc;

  /// No description provided for @audioCastNarratorLabel.
  ///
  /// In zh, this message translates to:
  /// **'旁白音色'**
  String get audioCastNarratorLabel;

  /// No description provided for @audioCastDialogueDefaultLabel.
  ///
  /// In zh, this message translates to:
  /// **'預設對白音色'**
  String get audioCastDialogueDefaultLabel;

  /// No description provided for @audioCastCharactersHeader.
  ///
  /// In zh, this message translates to:
  /// **'本書角色聲線（{count}）'**
  String audioCastCharactersHeader(int count);

  /// No description provided for @audioCastAiAnalyzeButton.
  ///
  /// In zh, this message translates to:
  /// **'AI 辨識本章角色'**
  String get audioCastAiAnalyzeButton;

  /// No description provided for @audioCastAiAnalyzing.
  ///
  /// In zh, this message translates to:
  /// **'正在辨識對話角色…'**
  String get audioCastAiAnalyzing;

  /// No description provided for @audioCastPreviewTooltip.
  ///
  /// In zh, this message translates to:
  /// **'試聽音色'**
  String get audioCastPreviewTooltip;

  /// No description provided for @audioCastSelectPresetTitle.
  ///
  /// In zh, this message translates to:
  /// **'為「{roleName}」選擇音色'**
  String audioCastSelectPresetTitle(String roleName);

  /// No description provided for @audioSpeedSheetTitle.
  ///
  /// In zh, this message translates to:
  /// **'朗讀倍速'**
  String get audioSpeedSheetTitle;

  /// No description provided for @audioSleepSheetTitle.
  ///
  /// In zh, this message translates to:
  /// **'睡眠定時關閉'**
  String get audioSleepSheetTitle;

  /// No description provided for @audioSleepOff.
  ///
  /// In zh, this message translates to:
  /// **'不開啟定時'**
  String get audioSleepOff;

  /// No description provided for @audioSleepMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分鐘後停止'**
  String audioSleepMinutes(int minutes);

  /// No description provided for @audioSleepEndOfChapter.
  ///
  /// In zh, this message translates to:
  /// **'播完本章後停止'**
  String get audioSleepEndOfChapter;

  /// No description provided for @audioSleepEndOfTwoChapters.
  ///
  /// In zh, this message translates to:
  /// **'播完兩章後停止'**
  String get audioSleepEndOfTwoChapters;

  /// No description provided for @settingsCatAudioTitle.
  ///
  /// In zh, this message translates to:
  /// **'聽書與語音引擎'**
  String get settingsCatAudioTitle;

  /// No description provided for @settingsCatAudioSubtitleSystem.
  ///
  /// In zh, this message translates to:
  /// **'系統原生 Siri 語音 · {rate}x'**
  String settingsCatAudioSubtitleSystem(String rate);

  /// No description provided for @settingsCatAudioSubtitleKokoro.
  ///
  /// In zh, this message translates to:
  /// **'離線 AI 多音色（Kokoro）· {rate}x'**
  String settingsCatAudioSubtitleKokoro(String rate);

  /// No description provided for @settingsCatAudioSubtitleCloud.
  ///
  /// In zh, this message translates to:
  /// **'雲端 BYOK 語音 · {rate}x'**
  String settingsCatAudioSubtitleCloud(String rate);

  /// No description provided for @audioSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'聽書與語音引擎'**
  String get audioSettingsTitle;

  /// No description provided for @audioEngineSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'選擇語音合成引擎'**
  String get audioEngineSectionTitle;

  /// No description provided for @audioEngineIosSystemTitle.
  ///
  /// In zh, this message translates to:
  /// **'內建雙語離線引擎（普通話／廣東話·免下載）'**
  String get audioEngineIosSystemTitle;

  /// No description provided for @audioEngineIosSystemDesc.
  ///
  /// In zh, this message translates to:
  /// **'普通話採用 App 內置獨立離線神經網路模型，廣東話支援內建語音與離線包，完全不受 iOS 系統語言影響。'**
  String get audioEngineIosSystemDesc;

  /// No description provided for @audioEngineLocalKokoroTitle.
  ///
  /// In zh, this message translates to:
  /// **'進階離線 AI 語音包（普通話多角色／廣東話）'**
  String get audioEngineLocalKokoroTitle;

  /// No description provided for @audioEngineLocalKokoroDesc.
  ///
  /// In zh, this message translates to:
  /// **'可額外下載普通話 Kokoro（8 聲線·約 140 MB）及廣東話 VITS（約 103 MB）語音包，完全離線合成。'**
  String get audioEngineLocalKokoroDesc;

  /// No description provided for @audioEngineCloudByokTitle.
  ///
  /// In zh, this message translates to:
  /// **'雲端自訂 TTS API（BYOK）'**
  String get audioEngineCloudByokTitle;

  /// No description provided for @audioEngineCloudByokDesc.
  ///
  /// In zh, this message translates to:
  /// **'連接您的 OpenAI Audio、SiliconFlow CosyVoice2 或相容 /audio/speech HTTPS 服務。'**
  String get audioEngineCloudByokDesc;

  /// No description provided for @audioKokoroCardTitle.
  ///
  /// In zh, this message translates to:
  /// **'離線雙語 AI 語音包（普通話 Kokoro ／ 廣東話 VITS）'**
  String get audioKokoroCardTitle;

  /// No description provided for @audioKokoroStatusInstalled.
  ///
  /// In zh, this message translates to:
  /// **'已就緒（約 {mb} MB）'**
  String audioKokoroStatusInstalled(String mb);

  /// No description provided for @audioKokoroStatusNotInstalled.
  ///
  /// In zh, this message translates to:
  /// **'普通話包（Kokoro v1.1）尚未下載（約 140 MB）'**
  String get audioKokoroStatusNotInstalled;

  /// No description provided for @audioKokoroStatusDownloading.
  ///
  /// In zh, this message translates to:
  /// **'正在下載語音包… {percent}%'**
  String audioKokoroStatusDownloading(int percent);

  /// No description provided for @audioKokoroStatusExtracting.
  ///
  /// In zh, this message translates to:
  /// **'正在於背景解壓模型檔案…'**
  String get audioKokoroStatusExtracting;

  /// No description provided for @audioKokoroDownloadButton.
  ///
  /// In zh, this message translates to:
  /// **'下載並安裝語音包'**
  String get audioKokoroDownloadButton;

  /// No description provided for @audioKokoroCancelButton.
  ///
  /// In zh, this message translates to:
  /// **'取消下載'**
  String get audioKokoroCancelButton;

  /// No description provided for @audioKokoroDeleteButton.
  ///
  /// In zh, this message translates to:
  /// **'移除離線語音包'**
  String get audioKokoroDeleteButton;

  /// No description provided for @audioSystemVoiceSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'雙語聲線選擇（內建普通話／廣東話）'**
  String get audioSystemVoiceSectionTitle;

  /// No description provided for @audioSystemVoiceAuto.
  ///
  /// In zh, this message translates to:
  /// **'自動依所選語言匹配內建聲線（推薦）'**
  String get audioSystemVoiceAuto;

  /// No description provided for @audioSystemVoiceHint.
  ///
  /// In zh, this message translates to:
  /// **'App 已內置獨立普通話模型及廣東話聲線，不依賴 iOS 系統語言設定，選擇後即時生效。'**
  String get audioSystemVoiceHint;

  /// No description provided for @audioCloudSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'雲端 BYOK 語音設定'**
  String get audioCloudSectionTitle;

  /// No description provided for @audioCloudPresetLabel.
  ///
  /// In zh, this message translates to:
  /// **'快速套用服務商'**
  String get audioCloudPresetLabel;

  /// No description provided for @audioCloudBaseUrlLabel.
  ///
  /// In zh, this message translates to:
  /// **'API Base URL（僅限 HTTPS）'**
  String get audioCloudBaseUrlLabel;

  /// No description provided for @audioCloudModelLabel.
  ///
  /// In zh, this message translates to:
  /// **'TTS 模型名稱'**
  String get audioCloudModelLabel;

  /// No description provided for @audioCloudApiKeyLabel.
  ///
  /// In zh, this message translates to:
  /// **'TTS API Key（加密儲存在系統鑰匙圈）'**
  String get audioCloudApiKeyLabel;

  /// No description provided for @audioCloudSaveAndTestButton.
  ///
  /// In zh, this message translates to:
  /// **'儲存設定並試聽測試'**
  String get audioCloudSaveAndTestButton;

  /// No description provided for @audioCloudSavedToast.
  ///
  /// In zh, this message translates to:
  /// **'已儲存雲端語音設定'**
  String get audioCloudSavedToast;

  /// No description provided for @audioCacheSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'音訊快取管理（上限 300 MB）'**
  String get audioCacheSectionTitle;

  /// No description provided for @audioCacheCurrentUsage.
  ///
  /// In zh, this message translates to:
  /// **'目前已用空間：{mb} MB'**
  String audioCacheCurrentUsage(String mb);

  /// No description provided for @audioCacheClearButton.
  ///
  /// In zh, this message translates to:
  /// **'清除所有音訊快取'**
  String get audioCacheClearButton;

  /// No description provided for @audioCacheClearedToast.
  ///
  /// In zh, this message translates to:
  /// **'已清除離線音訊快取'**
  String get audioCacheClearedToast;

  /// No description provided for @audioLanguageSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'朗讀語言（內置普通話／廣東話）'**
  String get audioLanguageSectionTitle;

  /// No description provided for @audioLanguageMandarin.
  ///
  /// In zh, this message translates to:
  /// **'普通話'**
  String get audioLanguageMandarin;

  /// No description provided for @audioLanguageCantonese.
  ///
  /// In zh, this message translates to:
  /// **'廣東話'**
  String get audioLanguageCantonese;

  /// No description provided for @audioLanguageCantoneseKokoroHint.
  ///
  /// In zh, this message translates to:
  /// **'尚未下載離線廣東話 AI 語音包，目前暫以內建廣東話引擎朗讀；可於下方下載約 103 MB 廣東話離線模型。'**
  String get audioLanguageCantoneseKokoroHint;

  /// No description provided for @audioLanguageHintSystem.
  ///
  /// In zh, this message translates to:
  /// **'普通話使用 App 內置獨立離線 AI 模型，廣東話支援內建語音與離線包，完全獨立於手機 iOS 系統語言。'**
  String get audioLanguageHintSystem;

  /// No description provided for @audioCantonesePackTitle.
  ///
  /// In zh, this message translates to:
  /// **'廣東話 AI 語音包（VITS Xiaomai）'**
  String get audioCantonesePackTitle;

  /// No description provided for @audioCantonesePackNotInstalled.
  ///
  /// In zh, this message translates to:
  /// **'廣東話包（VITS Xiaomai）尚未下載（約 103 MB）'**
  String get audioCantonesePackNotInstalled;

  /// No description provided for @audioMandarinPackTitle.
  ///
  /// In zh, this message translates to:
  /// **'普通話 AI 語音包（Kokoro v1.1）'**
  String get audioMandarinPackTitle;

  /// No description provided for @audioDramaSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'朗讀演繹風格'**
  String get audioDramaSectionTitle;

  /// No description provided for @audioDramaModeTitle.
  ///
  /// In zh, this message translates to:
  /// **'廣播劇風（抑揚頓挫）'**
  String get audioDramaModeTitle;

  /// No description provided for @audioDramaModeSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'依對白情緒與角色自動調整語調起伏、語速與句段停頓；關閉則恢復平穩朗讀。'**
  String get audioDramaModeSubtitle;

  /// No description provided for @audioDramaKokoroHintTitle.
  ///
  /// In zh, this message translates to:
  /// **'想要更自然的角色聲線？'**
  String get audioDramaKokoroHintTitle;

  /// No description provided for @audioDramaKokoroHintDesc.
  ///
  /// In zh, this message translates to:
  /// **'下載 Kokoro 多角色語音包（約 140 MB），即可享有 8 種獨立聲線與更細膩的廣播劇語調。'**
  String get audioDramaKokoroHintDesc;

  /// No description provided for @audioDramaKokoroDownloadAction.
  ///
  /// In zh, this message translates to:
  /// **'立即下載 Kokoro'**
  String get audioDramaKokoroDownloadAction;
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

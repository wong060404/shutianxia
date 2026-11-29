// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => '書天下';

  @override
  String get tabLibrary => '書架';

  @override
  String get tabDiscover => '找書';

  @override
  String get tabAudio => '聽書';

  @override
  String get tabSettings => '設定';

  @override
  String get actionCancel => '取消';

  @override
  String get actionClose => '關閉';

  @override
  String get actionDismissNotice => '關閉提示';

  @override
  String get actionRetry => '重試';

  @override
  String get actionSkip => '略過';

  @override
  String get actionNext => '下一步';

  @override
  String get actionGetStarted => '開始使用';

  @override
  String get actionConfirmDelete => '確認刪除';

  @override
  String get startupInitFailed => '初始化本地書庫失敗';

  @override
  String get licensePublicDomain => '公版書';

  @override
  String get licenseUserOwned => '自帶書籍';

  @override
  String get licenseOfficialSample => '官方試讀';

  @override
  String get licenseMetadataOnly => '僅供參考';

  @override
  String get licenseBlocked => '已封鎖';

  @override
  String get onboardingTitle1 => '歡迎使用書天下';

  @override
  String get onboardingBody1 =>
      '純本地優先、零追蹤、免登入帳號的中文閱讀器。\n支援繁體中文與简体中文於 App 內即時切換。';

  @override
  String get onboardingTitle2 => '合法來源與裝置私密儲存';

  @override
  String get onboardingBody2 =>
      '本應用不內建任何書籍，僅支援合法公版書目錄與您擁有閱讀權利的本地 EPUB / TXT / BookPack 檔案，且不破解任何 DRM。';

  @override
  String get onboardingTitle3 => '可選 BYOK AI 與聽書預留';

  @override
  String get onboardingBody3 =>
      '可選接入您的遠端 HTTPS AI API Key 進行智慧找書與整理章節標題（不碰正文、傳送前必經明確同意）；底層亦已預留多角色有聲聽書架構。';

  @override
  String get onboardingSampleBook1 => '三國演義';

  @override
  String get onboardingSampleBook2 => '紅樓夢';

  @override
  String get onboardingSampleBook3 => '詩經';

  @override
  String get libraryEmptyTitle => '書架還是空的';

  @override
  String get libraryEmptySubtitle =>
      '可透過 AI 找書與公版書庫搜尋經典文學，或匯入您擁有閱讀權利的本地 EPUB / TXT 檔案。';

  @override
  String libraryBookMeta(String author, int chapters, int words) {
    return '$author · $chapters 章 · 約 $words 字';
  }

  @override
  String libraryReadPercent(int percent) {
    return '已讀 $percent%';
  }

  @override
  String get discoverTabCatalog => 'AI 找書';

  @override
  String get discoverTabLocal => '匯入本地檔案';

  @override
  String get discoverSearchHint => '書名、自然語言描述，或貼上公開 https:// 網址';

  @override
  String get discoverSearchButton => '搜尋';

  @override
  String get discoverFilterChinese => '中文優先';

  @override
  String get discoverFilterAllLanguages => '全部語言';

  @override
  String get discoverSourceAll => '全部來源';

  @override
  String get discoverSourceWikisource => '維基文庫';

  @override
  String get discoverSourceArchive => '公版典藏';

  @override
  String get discoverSourceWeb => '網路公開';

  @override
  String get discoverQuickPicksTitle => '精選公版經典 · 點擊即搜';

  @override
  String get discoverQuickPick1 => '三國演義';

  @override
  String get discoverQuickPick2 => '紅樓夢';

  @override
  String get discoverQuickPick3 => '西遊記';

  @override
  String get discoverQuickPick4 => '史記';

  @override
  String get discoverQuickPick5 => '詩經';

  @override
  String get discoverAiBadge => 'AI 推薦';

  @override
  String get discoverAiSearchActiveHint => 'AI 智慧找書已就緒（將並行檢索公版書庫並協助展開搜尋）';

  @override
  String get discoverAiSearchSetupHint =>
      '提示：在「設定」接入您的 AI API Key 即可啟用自然語言 AI 找書與深度清洗。';

  @override
  String get discoverRegionDisclaimer =>
      '來源說明：預設即時並行檢索維基文庫、Internet Archive 與 Project Gutenberg 公開典藏；匯入任意公開網頁前須經您確認合法閱讀權利。';

  @override
  String get discoverEmptyPrompt =>
      '輸入書名、自然語言（如「三國謀略經典」），或直接貼上公開 HTTPS 網頁連結；也可直接點「搜尋」瀏覽精選中文經典。';

  @override
  String get discoverLoadMore => '載入更多結果';

  @override
  String get discoverLoadingMore => '載入中…';

  @override
  String get discoverImportAction => '匯入';

  @override
  String get discoverImportWebAction => '純文字匯入';

  @override
  String get discoverRestrictedAction => '受限';

  @override
  String get discoverUnverifiedSuffix => '（未確認公版，僅供參考）';

  @override
  String get discoverWebAttestationTitle => '公開網頁匯入權利聲明';

  @override
  String discoverWebAttestationBody(String url) {
    return '即將從以下公開網頁提取純文字並儲存至您的本機書架：\n$url\n\n請確認您對此內容擁有合法閱讀權限（例如公有領域、開放授權或作者公開發布）。本應用僅進行標準純文字排版，不繞過任何付費牆、登入限制或人機驗證。';
  }

  @override
  String get discoverWebAttestationConfirm => '確認合法並提取純文字';

  @override
  String get aiSearchConsentTitle => '第三方 AI 找書外傳同意';

  @override
  String aiSearchConsentBody(String host) {
    return '您即將使用 BYOK AI 找書功能。\n\n• 傳送範圍：僅傳送您本次輸入的搜尋關鍵字與簡繁偏好。\n• 接收對象：$host（由您自行設定之遠端 API 服務）。\n• 隱私保護：絕不傳送您的本地書架清單或閱讀紀錄。\n\n是否同意將查詢傳送至 $host？';
  }

  @override
  String get discoverLocalCardTitle => '匯入您裝置上的電子書';

  @override
  String get discoverLocalCardBody =>
      '• 支援格式：無 DRM 的 EPUB（.epub）、純文字（.txt，自動辨識 UTF-8 / UTF-16 / 繁體 Big5 / 簡體 GBK）、以及書天下 BookPack（.wbook.zip）。\n• 安全防護：自動於背景執行緒解析，並具備檔案上限、Zip-Slip 與 Zip Bomb 防護。\n• 匯入前須先完成個人合法權利聲明。';

  @override
  String get discoverPickLocalFile => '選擇本地檔案';

  @override
  String get discoverImporting => '正在解析與匯入…';

  @override
  String get discoverFileTooLarge => '所選檔案超過 200 MB 安全上限，已中止載入以保護裝置記憶體。';

  @override
  String get attestationTitle => '本地匯入權利聲明';

  @override
  String attestationBody(String fileName) {
    return '即將匯入「$fileName」。\n\n請確認您對此檔案擁有合法閱讀與個人使用權利，且檔案不含 DRM 保護。本應用僅將檔案儲存在您的本機裝置上，不會上傳至開發者伺服器。';
  }

  @override
  String get attestationConfirm => '我確認有權使用並匯入';

  @override
  String get duplicateTitle => '書架已有相同書籍';

  @override
  String duplicateBody(String title) {
    return '偵測到《$title》已存在於您的書架中。您要直接開啟既有書籍，還是仍匯入為新副本？';
  }

  @override
  String get duplicateOpenExisting => '開啟既有書籍';

  @override
  String get duplicateImportCopy => '匯入新副本';

  @override
  String get bookDetailTitle => '書籍詳情';

  @override
  String get bookDetailLoadFailed => '無法載入書籍內容。';

  @override
  String get bookDetailStartReading => '開始閱讀';

  @override
  String bookDetailContinueReading(int percent) {
    return '繼續閱讀（$percent%）';
  }

  @override
  String get bookDetailAiCardTitle => 'AI 章節標題整理（可選 BYOK）';

  @override
  String get bookDetailAiCardDesc =>
      '僅傳送前 24 章開頭片段（每章最多 500 字）以建議清晰章節名，絕不修改正文。';

  @override
  String get bookDetailAiSuggest => '建議章節標題';

  @override
  String get bookDetailAiBusy => '整理中…';

  @override
  String get bookDetailAiRestore => '一鍵還原原標題';

  @override
  String get aiConsentTitle => '第三方 AI 資料外傳同意';

  @override
  String aiConsentBody(String host) {
    return '您即將使用 BYOK AI 章節標題建議功能。\n\n• 傳送範圍：最多前 24 章、每章開頭 500 字（不傳送整書全文）。\n• 接收對象：$host（由您自行設定之遠端 API 服務）。\n• 正文保護：AI 只回傳建議標題，絕不改寫正文，且可隨時一鍵還原原標題。\n\n請勿將不願提供給第三方 AI 服務商的私人敏感文件送出。是否同意傳送至 $host？';
  }

  @override
  String get aiConsentApprove => '同意並傳送';

  @override
  String get bookDetailAudioCardTitle => '多角色 AI 聽書（預留模組）';

  @override
  String get bookDetailAudioCardDesc =>
      '已內建離線中文引號對白拆解引擎，可先預覽第一章旁白與對白區段；後續版本將接入多角色 AI 語音合成。';

  @override
  String get bookDetailAudioPreviewButton => '預覽第一章對白拆解';

  @override
  String bookDetailAudioPreviewResult(int total, int dialogue, int narration) {
    return '拆解結果：共 $total 段（對白 $dialogue 段 / 旁白 $narration 段）';
  }

  @override
  String get bookDetailExportPack => '匯出 BookPack 書包';

  @override
  String get bookDetailExportingPack => '正在打包 BookPack…';

  @override
  String get bookDetailExportPackSubtitle => '產生可攜式 .wbook.zip 並透過系統分享';

  @override
  String get bookPackPgDialogTitle => '匯出 BookPack 合規選項';

  @override
  String get bookPackPgDialogBody =>
      '此書來自 Project Gutenberg。為符合 Project Gutenberg 商標授權條款，請選擇匯出方式：\n\n• 附帶完整授權頁（預設）：保留來源標註並於書包內附帶完整授權聲明。\n• 去商標純公版匯出：移除所有 Project Gutenberg 商標名稱。';

  @override
  String get bookPackPgStripTrademark => '去商標匯出';

  @override
  String get bookPackPgIncludeLicense => '附帶授權頁匯出';

  @override
  String get bookDetailDeleteBook => '從書架刪除';

  @override
  String get deleteDialogTitle => '刪除書籍';

  @override
  String deleteDialogBody(String title) {
    return '確定要刪除《$title》與其本地快取、閱讀進度嗎？此操作無法復原。';
  }

  @override
  String get bookDetailLicenseNoticeTitle => '原始授權聲明（License Notice）';

  @override
  String bookDetailChaptersPreview(int count) {
    return '章節目錄（前 $count 章）';
  }

  @override
  String bookDetailOriginalTitlePrefix(String title) {
    return '原標題：$title';
  }

  @override
  String get readerTitleFallback => '閱讀器';

  @override
  String get readerBookNotFound => '找不到已開啟的書籍內容。';

  @override
  String get readerEmptyChapter => '本章暫無文字內容';

  @override
  String get readerTocTooltip => '目錄';

  @override
  String get readerSettingsTooltip => '閱讀設定';

  @override
  String readerTocHeader(int count) {
    return '目錄（共 $count 章）';
  }

  @override
  String get readerPrevChapter => '上一章';

  @override
  String get readerNextChapter => '下一章';

  @override
  String readerFooterStatus(
    int chapter,
    int totalChapters,
    int page,
    int totalPages,
  ) {
    return '第 $chapter/$totalChapters 章 · $page/$totalPages 頁';
  }

  @override
  String get readerSettingsTitle => '閱讀排版設定';

  @override
  String get readerThemeLabel => '閱讀背景';

  @override
  String get readerThemePaper => '紙張';

  @override
  String get readerThemeSepia => '護眼';

  @override
  String get readerThemeNight => '夜間';

  @override
  String get readerFontLabel => '字體風格';

  @override
  String get readerFontSerif => '明體 / 襯線';

  @override
  String get readerFontSans => '黑體 / 無襯線';

  @override
  String get readerFontSizeLabel => '字級大小';

  @override
  String get readerLineHeightLabel => '行距倍數';

  @override
  String get audioReservedTitle => '多角色 AI 聽書（架構已預留）';

  @override
  String get audioReservedSubtitle =>
      '底層已預留多角色音色（VoiceRole）、原文偏移同步（DialogueSpan）與獨立音訊快取，後續版本將支援類似有聲劇的多角色朗讀。';

  @override
  String get audioPickBookHeading => '從書架選擇一本書預覽多角色對白拆解';

  @override
  String get audioNoBooksNotice => '書架目前還沒有書籍，請先從「找書」匯入公版書或本地檔案。';

  @override
  String audioBookSubtitle(String author, int chapters) {
    return '$author · $chapters 章';
  }

  @override
  String get audioPreviewAction => '拆解預覽';

  @override
  String audioLatestPreviewTitle(String chapterId) {
    return '最近一次章節拆解（$chapterId）';
  }

  @override
  String audioLatestPreviewStats(int total, int dialogue, int narration) {
    return '總區段：$total · 角色對白：$dialogue · 旁白：$narration';
  }

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsLanguageSection => '語言與字體顯示';

  @override
  String get settingsLanguageLabel => '介面語言（繁／簡即時切換）';

  @override
  String get languageSystem => '跟隨系統';

  @override
  String get languageZhHant => '繁體中文';

  @override
  String get languageZhHans => '简体中文';

  @override
  String get settingsThemeLabel => '外觀主題';

  @override
  String get themeSystem => '跟隨系統';

  @override
  String get themeLight => '淺色';

  @override
  String get themeDark => '深色';

  @override
  String get settingsAiSection => 'AI 擴充功能（BYOK 遠端 API）';

  @override
  String get settingsAiNotice =>
      '支援任何 OpenAI 相容之遠端 HTTPS API（如 DeepSeek、通義千問、智譜 GLM、Kimi、OpenAI、OpenRouter、Perplexity），用於 AI 找書、章節標題整理與可選去廣告清洗；外傳前必經明確同意。';

  @override
  String get settingsAiEnableSwitch => '啟用 BYOK AI（智慧找書與標題整理）';

  @override
  String get settingsAiDeepCleanSwitch => '深度 AI 網頁去廣告清洗';

  @override
  String get settingsAiDeepCleanSubtitle =>
      '僅標記並移除網頁廣告／導覽殘留段落，絕不改寫正文（會略微增加 API 用量）。';

  @override
  String get settingsAiBaseUrlLabel => '遠端 HTTPS API Base URL';

  @override
  String get settingsAiModelLabel => '模型名稱';

  @override
  String get settingsAiKeySavedLabel => 'API Key（已安全儲存，輸入新值可覆蓋）';

  @override
  String get settingsAiKeyInputLabel => '輸入您的 API Key';

  @override
  String get settingsWebSearchSectionLabel => '選配聯網搜尋 API（供無內建聯網之模型發現公開網頁）';

  @override
  String get settingsWebSearchNone => '停用';

  @override
  String get settingsWebSearchTavily => 'Tavily';

  @override
  String get settingsWebSearchBrave => 'Brave';

  @override
  String get settingsWebSearchKeySavedLabel => '聯網搜尋 API Key（已安全儲存，輸入新值可覆蓋）';

  @override
  String settingsWebSearchKeyInputLabel(String provider) {
    return '輸入 $provider API Key';
  }

  @override
  String get settingsWebSearchClearKeyButton => '清除搜尋 Key';

  @override
  String get settingsAiSaveButton => '儲存 AI 設定';

  @override
  String get settingsAiSavedToast => '已儲存 BYOK AI 設定';

  @override
  String get settingsAiClearKeyButton => '清除 API Key';

  @override
  String settingsAiRevokeConsent(String host) {
    return '撤銷外傳同意（$host）';
  }

  @override
  String get settingsLegalSection => '隱私與法務資訊';

  @override
  String get settingsLegalNotice =>
      '本應用不內建任何書籍、無自家後端伺服器、無追蹤分析。所有書籍與閱讀進度均儲存在您的裝置上。';

  @override
  String get settingsDataDisclosure =>
      '外部請求揭露：\n1. 搜尋公版書時，會將搜尋關鍵字傳送至公開典藏目錄（維基文庫 zh.wikisource.org、Internet Archive、Project Gutenberg）。\n2. 僅當您手動啟用 BYOK AI 並明確同意目標主機後，才會將找書查詢、章節開頭或待檢段落送至您自行設定之遠端 HTTPS API（以及您選配之博查／智譜／Tavily／Brave 搜尋 API）。\n3. 匯入公開網頁前須經您確認合法閱讀權限；所有公版書狀態請依您所在地之版權法規使用。';

  @override
  String get settingsPrivacyPolicyButton => '檢視隱私權政策';

  @override
  String get settingsOpenSourceLicensesButton => '檢視開源授權條款';

  @override
  String bookCount(int count) {
    return '共 $count 本書';
  }

  @override
  String get actionSave => '儲存';

  @override
  String get libraryContinueReadingTitle => '繼續閱讀';

  @override
  String get libraryContinueReadingButton => '立即續讀';

  @override
  String libraryRemainingMinutes(int minutes) {
    return '約剩 $minutes 分鐘';
  }

  @override
  String libraryStatsSummary(int minutes, int days) {
    return '今日閱讀 $minutes 分鐘 · 連續 $days 天';
  }

  @override
  String get librarySearchHint => '搜尋書架書名或作者';

  @override
  String get librarySearchNoMatches => '書架中找不到符合條件的書籍';

  @override
  String get librarySortRecent => '最近閱讀';

  @override
  String get librarySortTitle => '書名排序';

  @override
  String get librarySortProgress => '閱讀進度';

  @override
  String get librarySortAdded => '匯入時間';

  @override
  String get libraryViewListTooltip => '清單檢視';

  @override
  String get libraryViewGridTooltip => '書櫃封面牆';

  @override
  String get libraryQuickDetails => '查看詳情';

  @override
  String get readerThemeSage => '竹青';

  @override
  String get readerFlowModeLabel => '翻頁方式';

  @override
  String get readerFlowPaginated => '左右翻頁';

  @override
  String get readerFlowScrolled => '上下滾動';

  @override
  String get readerMarginLabel => '頁面邊距';

  @override
  String get readerMarginCompact => '窄';

  @override
  String get readerMarginStandard => '標準';

  @override
  String get readerMarginGenerous => '寬';

  @override
  String get readerDimLabel => '夜間護眼降亮度';

  @override
  String get readerSearchTooltip => '書內搜尋';

  @override
  String get readerBookmarkAddTooltip => '加入書籤';

  @override
  String get readerBookmarkRemoveTooltip => '移除書籤';

  @override
  String get readerBookmarkAddedToast => '已加入書籤';

  @override
  String get readerBookmarkRemovedToast => '已移除書籤';

  @override
  String get readerNoteTooltip => '畫線與筆記';

  @override
  String get readerNightToggleTooltip => '切換日夜閱讀';

  @override
  String get readerNavTabToc => '目錄';

  @override
  String get readerNavTabBookmarks => '書籤';

  @override
  String get readerNavTabNotes => '筆記';

  @override
  String get readerTocSearchHint => '篩選章節標題';

  @override
  String get readerBookmarksEmpty => '這本書還沒有書籤。\n閱讀時點擊右上角書籤圖示即可收藏當前頁。';

  @override
  String get readerNotesEmpty => '這本書還沒有畫線摘錄與筆記。\n點擊工具列「筆記」即可摘錄金句並寫下心得。';

  @override
  String get readerAddNoteTitle => '新增畫線摘錄與筆記';

  @override
  String get readerNoteQuoteLabel => '摘錄原文';

  @override
  String get readerNoteInputLabel => '個人心得筆記（可留空）';

  @override
  String get readerNoteColorLabel => '畫線墨色';

  @override
  String get readerNoteColorVermilion => '朱砂';

  @override
  String get readerNoteColorCeladon => '青瓷';

  @override
  String get readerNoteColorAmber => '古銅';

  @override
  String get readerNoteSave => '儲存摘錄';

  @override
  String get readerNoteSavedToast => '已儲存畫線與筆記';

  @override
  String get readerNotesExportAction => '匯出筆記（Markdown）';

  @override
  String get readerInBookSearchTitle => '書內全文搜尋';

  @override
  String get readerInBookSearchHint => '輸入人物、地名或句子關鍵字';

  @override
  String get readerInBookSearchPrompt => '輸入關鍵字以檢索全書所有章節';

  @override
  String get readerInBookSearchNoMatches => '全書找不到相符內容';

  @override
  String readerInBookSearchCount(int count) {
    return '找到 $count 處結果';
  }

  @override
  String readerScrolledNextChapter(String title) {
    return '繼續閱讀下一章：$title';
  }

  @override
  String get readerScrolledEndOfBook => '已讀至本書末尾';

  @override
  String readerScrubberChapterPreview(int current, int total, String title) {
    return '第 $current/$total 章 · $title';
  }

  @override
  String get bookDetailEditMetadataTooltip => '編輯書名與作者';

  @override
  String get bookDetailEditMetadataTitle => '編輯書籍資訊';

  @override
  String get bookDetailEditTitleLabel => '書名';

  @override
  String get bookDetailEditAuthorLabel => '作者';

  @override
  String get bookDetailMetadataSavedToast => '已更新書籍資訊';

  @override
  String get bookDetailAnnotationsCardTitle => '書籤與讀書筆記';

  @override
  String bookDetailAnnotationsSummary(int bookmarks, int notes) {
    return '$bookmarks 個書籤 · $notes 則畫線筆記';
  }

  @override
  String get bookDetailAnnotationsEmpty => '尚未建立書籤或筆記，開始閱讀即可隨時摘錄金句。';

  @override
  String bookDetailViewAllChapters(int count) {
    return '查看全部 $count 章';
  }

  @override
  String get audioRoleNarrator => '旁白';

  @override
  String get audioRoleDialogue => '角色對白';

  @override
  String audioScriptPreviewHeading(int count) {
    return '對白劇本拆解預覽（前 $count 段）';
  }

  @override
  String get settingsAiPresetsLabel => '常用服務商快速填入（僅填入網址與建議模型，仍使用您自有 API Key）';

  @override
  String settingsAiStatusReady(String model) {
    return 'AI 已就緒：$model';
  }

  @override
  String settingsAiStatusReadyNativeWeb(String model) {
    return 'AI 已就緒：$model · 支援原生聯網找書';
  }

  @override
  String get settingsAiStatusKeyDisabled => '已儲存 API Key，但尚未開啟上方「啟用 BYOK AI」開關';

  @override
  String get settingsAiStatusMissingKey => '已開啟開關，請輸入您的 API Key 並點擊儲存';

  @override
  String get settingsAiStatusNotConfigured => '尚未啟用 AI（目前僅檢索公版書庫）';

  @override
  String get settingsAiTestButton => '測試連線';

  @override
  String get settingsAiTestingButton => '測試中…';

  @override
  String get settingsWebSearchBocha => '博查';

  @override
  String get settingsWebSearchZhipu => '智譜';

  @override
  String get discoverAiDisabledBanner =>
      '偵測到您已儲存 API Key，但尚未開啟「啟用 BYOK AI」開關，搜尋目前尚未調用您的 AI。';

  @override
  String get discoverGoSettingsButton => '前往設定';

  @override
  String get discoverUnsupportedFileType =>
      '僅支援 .epub、.txt 與 .wbook.zip（BookPack）檔案。';

  @override
  String get discoverLocalReadFailed =>
      '無法讀取所選檔案（若檔案位於 iCloud 雲碟，請先在「檔案」App 下載至本機後再匯入）。';

  @override
  String discoverBookSourcesChip(int enabled, int total) {
    return '書源（$enabled/$total）';
  }

  @override
  String get discoverSourceBookSource => '內建書源';

  @override
  String get discoverBookSourceBadge => '內建書源';

  @override
  String get discoverImportBookSourceAction => '書源匯入';

  @override
  String get discoverFallbackOnlineButton => '改用網路搜尋';

  @override
  String get bookSourceScreenTitle => '內建書源管理';

  @override
  String get bookSourceSearchHint => '篩選書源名稱、分組或網址';

  @override
  String bookSourceSummaryBanner(int total, int executable, int enabled) {
    return '已內建 $total 條書源，其中 $executable 條支援直連規則引擎（目前啟用 $enabled 條）。搜尋時將優先從已啟用書源查找，查無結果再自動轉往網路搜尋。';
  }

  @override
  String get bookSourceFilterExecutable => '可直接檢索';

  @override
  String get bookSourceFilterAll => '全部書源';

  @override
  String get bookSourceFilterEnabled => '已啟用';

  @override
  String get bookSourceEnableAllAction => '啟用全部可用';

  @override
  String get bookSourceDisableAllAction => '全部停用';

  @override
  String get bookSourceCompatExecutable => '支援直連檢索';

  @override
  String get bookSourceCompatJs => '需 JS 腳本（自動跳過）';

  @override
  String get bookSourceCompatLogin => '需帳號登入（自動跳過）';

  @override
  String get bookSourceCompatNonText => '非文字書源（自動跳過）';

  @override
  String get bookSourceCompatMissing => '規則不完整（自動跳過）';

  @override
  String get bookSourceEmptyFilter => '找不到符合條件的書源。';

  @override
  String get organizeCardTitle => '書本整理（去廣告與流暢排版）';

  @override
  String get organizeCardDesc =>
      '使用您加入的 API Key 與規則引擎去除廣告、網址浮水印、求票提示並修復異常斷行與標點，不改寫原文情節，並保留原文供隨時一鍵還原。';

  @override
  String organizeStatusCount(int organized, int total) {
    return '已整理 $organized / $total 章';
  }

  @override
  String get organizeStartButton => '整理書本正文';

  @override
  String get organizeCancelButton => '中止整理';

  @override
  String get organizeRestoreButton => '還原原始正文';

  @override
  String organizeProgressLabel(int done, int total, String title) {
    return '正在整理第 $done/$total 章：$title';
  }

  @override
  String get organizeSheetTitle => '選擇書本整理範圍與方式';

  @override
  String get organizeScopeCurrent => '僅整理目前閱讀章節';

  @override
  String get organizeScopeUnorganized => '整理尚未整理的章節';

  @override
  String get organizeScopeAll => '重新整理全書章節';

  @override
  String get organizeUseAiToggleTitle => '使用已設定的 AI API Key 深度整理';

  @override
  String get organizeUseAiToggleSubtitle =>
      '開啟後會將章節片段交由您的遠端 AI 去除隱藏廣告並優化流暢度；關閉則僅使用本地規則快速整理。';

  @override
  String get organizeAiNotReadyHint =>
      '尚未啟用 AI API Key，目前將改用本地規則為您去除常見廣告與修復異常斷行。';

  @override
  String get organizeConsentTitle => '確認傳送章節正文進行 AI 整理';

  @override
  String organizeConsentBody(String host) {
    return '書本整理功能會將所選章節的正文片段傳送至您自行設定的遠端 AI 主機（$host），僅用於去除廣告雜訊與修復斷行標點，不會改寫劇情，且原始正文會完整保留於本機供您隨時還原。是否同意？';
  }

  @override
  String get organizeConfirmStart => '開始整理';

  @override
  String organizeRestoredToast(int count) {
    return '已還原 $count 個章節的原始正文。';
  }

  @override
  String get readerOrganizeChapterTooltip => '整理本章正文';

  @override
  String get discoverImportWaitNotice => '正在背景解析並載入完整書籍內容，進度條完成後即可點選閱讀。';

  @override
  String get libraryImportingWaitToast => '書籍正在匯入與載入中，請待進度條完成後再點選閱讀。';

  @override
  String get discoverPreviewScreenTitle => '書籍詳情與目錄';

  @override
  String get discoverPreviewViewDetailAction => '詳情與目錄';

  @override
  String get discoverPreviewLoading => '正在載入完整書籍資訊與章節目錄…';

  @override
  String get discoverPreviewRetry => '重新載入目錄';

  @override
  String get discoverPreviewSynopsisTitle => '作品簡介';

  @override
  String get discoverPreviewNoSynopsis => '此來源暫未提供簡介，您可以透過下方章節目錄確認是否為所需版本。';

  @override
  String get discoverPreviewMetaSectionTitle => '書籍資訊';

  @override
  String get discoverPreviewMetaSource => '來源';

  @override
  String get discoverPreviewMetaCategory => '分類';

  @override
  String get discoverPreviewMetaWordCount => '字數';

  @override
  String get discoverPreviewMetaLatest => '最新章節';

  @override
  String get discoverPreviewMetaFormat => '格式';

  @override
  String get discoverPreviewMetaLanguage => '語言';

  @override
  String get discoverPreviewMetaUrl => '來源網址';

  @override
  String discoverPreviewChaptersTitle(int count) {
    return '章節目錄（共 $count 章）';
  }

  @override
  String get discoverPreviewChapterSearchHint => '搜尋章節名稱或章號';

  @override
  String get discoverPreviewChapterSearchNoMatches => '找不到符合條件的章節';

  @override
  String get discoverPreviewOrderAsc => '正序';

  @override
  String get discoverPreviewOrderDesc => '倒序';

  @override
  String get discoverPreviewNoChaptersHint => '此來源尚未提供線上章節清單。';

  @override
  String get discoverPreviewImportButton => '匯入並加入書架';

  @override
  String get discoverPreviewOpenReaderButton => '立即開始閱讀';

  @override
  String get discoverPreviewAlreadyInLibrary => '此書已在您的書架中';

  @override
  String get discoverPreviewImportCopyButton => '重新匯入副本';

  @override
  String get discoverPreviewOpenDetailButton => '前往書庫詳情';

  @override
  String get readerPageTurnEffectLabel => '翻頁特效';

  @override
  String get readerEffectSimulation => '仿真';

  @override
  String get readerEffectCover => '覆蓋';

  @override
  String get readerEffectSlide => '平移';

  @override
  String get readerEffectFade => '淡入';

  @override
  String get readerEffectNone => '無動畫';

  @override
  String get readerTapTurnModeLabel => '點擊翻頁';

  @override
  String get readerTapStandard => '左退右進';

  @override
  String get readerTapOneHandNext => '單手皆進';

  @override
  String get readerLetterSpacingLabel => '字距調整';

  @override
  String get readerFirstLineIndentTitle => '中文段首縮排（空兩格）';

  @override
  String get readerShowStatusBarTitle => '沉浸閱讀顯示頁眉與時間進度';

  @override
  String get readerAutoReadTooltip => '自動閱讀';

  @override
  String get readerAutoReadStopTooltip => '結束自動閱讀';

  @override
  String get readerAutoReadSpeedLabel => '自動閱讀速度';

  @override
  String get readerAutoReadPause => '暫停';

  @override
  String get readerAutoReadResume => '繼續';

  @override
  String get readerAutoReadExit => '退出';

  @override
  String get readerAutoReadFinishedToast => '已自動閱讀至本書末尾';

  @override
  String get settingsGroupGeneral => '一般與閱讀';

  @override
  String get settingsGroupDiscovery => '書源、搜尋與 AI';

  @override
  String get settingsGroupAbout => '隱私與關於';

  @override
  String get settingsCatAppearanceTitle => '外觀與語言';

  @override
  String get settingsCatReadingTitle => '閱讀與翻頁設定';

  @override
  String get settingsCatBookSourcesTitle => '內建書源管理';

  @override
  String get settingsCatAiTitle => 'AI 模型與書本整理';

  @override
  String get settingsCatWebSearchTitle => '聯網搜尋 API';

  @override
  String get settingsCatPrivacyTitle => '隱私、法務與關於';

  @override
  String get settingsCatPrivacySubtitle => '本地優先儲存 · 零追蹤分析 · v0.1.0';

  @override
  String get settingsWebSearchSaveButton => '儲存聯網搜尋設定';

  @override
  String get settingsWebSearchSavedToast => '已儲存聯網搜尋設定';

  @override
  String settingsWebSearchConfiguredBadge(String provider) {
    return '$provider（已設定 Key）';
  }

  @override
  String settingsWebSearchNeedsKeyBadge(String provider) {
    return '$provider（尚未填入 Key）';
  }

  @override
  String settingsBookSourcesSummary(int enabled, int total) {
    return '已啟用 $enabled / $total 條書源';
  }

  @override
  String get organizeModeSmartTitle => '智慧省流（推薦，省 95%+ Token）';

  @override
  String get organizeModeSmartDesc =>
      '優先本地移除重複浮水印與修復斷行，僅將疑似廣告或異常段落合併批次送交 AI 差異修補，乾淨章節 0 消耗。';

  @override
  String get organizeModeDeepTitle => '全文深度精修（高耗 Token）';

  @override
  String get organizeModeDeepDesc => '逐章將全文送交 AI 校對排版，僅建議於嚴重亂碼或 OCR 損毀書籍時使用。';

  @override
  String organizeTokenLiveUsage(String tokens, int requests) {
    return '目前消耗 $tokens tokens · AI 請求 $requests 次';
  }

  @override
  String get readerFontKai => '書卷楷體';

  @override
  String get readerFontRounded => '溫潤圓體';

  @override
  String get readerFontFangsong => '雅緻仿宋';

  @override
  String get readerFontHeiti => '渾厚黑體';

  @override
  String get readerFontSystem => '系統預設';

  @override
  String get readerFontImportButton => '匯入自訂字體';

  @override
  String get readerFontImportHint => '支援本機 .ttf / .otf 字體檔（如霞鶩文楷、思源宋體）';

  @override
  String readerFontImportedToast(String name) {
    return '已匯入並套用字體：$name';
  }

  @override
  String readerFontDeletedToast(String name) {
    return '已移除自訂字體：$name';
  }

  @override
  String get readerAutoReadEnableTitle => '啟用自動閱讀功能';

  @override
  String get readerAutoReadEnableSubtitle =>
      '預設關閉；主動開啟後才會顯示自動閱讀按鈕與速度設定，進入書籍時不會自動啟動。';

  @override
  String get readerScriptModeLabel => '正文繁簡轉換（不改動原書檔）';

  @override
  String get readerScriptOriginal => '原文';

  @override
  String get readerScriptTraditional => '轉繁體';

  @override
  String get readerScriptSimplified => '轉簡體';

  @override
  String get readerTextAlignLabel => '文字對齊';

  @override
  String get readerTextAlignStart => '靠左對齊';

  @override
  String get readerTextAlignJustify => '兩端對齊';

  @override
  String get readerParagraphSpacingLabel => '段落間距';

  @override
  String readerChapterRemainingMinutes(int minutes) {
    return '本章約 $minutes 分鐘';
  }

  @override
  String get readerChapterRemainingLessThanOne => '本章 < 1 分鐘';

  @override
  String get readerTocSortAscendingTooltip => '切換為倒序目錄';

  @override
  String get readerTocSortDescendingTooltip => '切換為正序目錄';

  @override
  String get libraryPinBookAction => '置頂書籍';

  @override
  String get libraryUnpinBookAction => '取消置頂';

  @override
  String get libraryPinnedBadge => '已置頂';

  @override
  String get libraryBookMoreTooltip => '更多操作';

  @override
  String libraryStatsGoalHint(int minutes) {
    return '目標 $minutes 分鐘';
  }

  @override
  String get readingStatsSheetTitle => '閱讀統計與每日目標';

  @override
  String get readingStatsTodayLabel => '今日閱讀';

  @override
  String get readingStatsStreakLabel => '連續閱讀';

  @override
  String get readingStatsTotalLabel => '累計時長';

  @override
  String get readingStatsLast7DaysTitle => '近 7 日閱讀紀錄';

  @override
  String get readingStatsDailyGoalTitle => '每日閱讀目標';

  @override
  String readingStatsGoalMinutesOption(int minutes) {
    return '$minutes 分鐘';
  }

  @override
  String readingStatsMinutesValue(int minutes) {
    return '$minutes 分鐘';
  }

  @override
  String readingStatsDaysValue(int days) {
    return '$days 天';
  }

  @override
  String readingStatsGoalProgressLabel(int today, int goal) {
    return '今日進度 $today / $goal 分鐘';
  }

  @override
  String get bookDetailStartListeningButton => '開始聽書';

  @override
  String bookDetailContinueListeningButton(String chapter) {
    return '繼續聽書（$chapter）';
  }

  @override
  String get readerListenTooltip => '聽書朗讀';

  @override
  String readerAudioPlayingBanner(String speaker) {
    return '朗讀中 · $speaker';
  }

  @override
  String readerAudioPausedBanner(String speaker) {
    return '已暫停 · $speaker';
  }

  @override
  String get readerAudioStopTooltip => '結束聽書';

  @override
  String get audioStageSubtitleIdle => '隨時從書籍章節開啟沉浸式多角色有聲書';

  @override
  String get audioStageCurrentBookLabel => '正在聆聽';

  @override
  String get audioStageTranscriptTitle => '同步字幕與段落（點擊跳轉）';

  @override
  String get audioStageBookshelfQuickStart => '選擇書架書籍開始聽書';

  @override
  String get audioStageEmptyBookshelf => '書架目前為空，先匯入或搜尋小說後即可一鍵聽書。';

  @override
  String get audioStagePreviousSegment => '上一句';

  @override
  String get audioStageNextSegment => '下一句';

  @override
  String get audioStagePreviousChapter => '上一章';

  @override
  String get audioStageNextChapter => '下一章';

  @override
  String audioStageSpeedButton(String rate) {
    return '${rate}x';
  }

  @override
  String get audioStageSleepButton => '定時';

  @override
  String audioStageSleepRemaining(String time) {
    return '定時 $time';
  }

  @override
  String get audioStageCastButton => '音色與角色';

  @override
  String get audioStageEngineSettingsButton => '語音引擎';

  @override
  String get audioMiniPlayTooltip => '播放';

  @override
  String get audioMiniPauseTooltip => '暫停';

  @override
  String get audioMiniCloseTooltip => '關閉聽書';

  @override
  String get audioVoiceCastSheetTitle => '音色配置與多角色旁白';

  @override
  String get audioNarrationModeLabel => '配音模式';

  @override
  String get audioNarrationModeSingle => '單一旁白';

  @override
  String get audioNarrationModeMultiRule => '雙聲對話（0 消耗）';

  @override
  String get audioNarrationModeMultiAi => 'AI 角色辨識';

  @override
  String get audioNarrationModeSingleDesc => '全章節使用同一位沉穩旁白音色朗讀，流暢穩定。';

  @override
  String get audioNarrationModeMultiRuleDesc =>
      '自動區分正文旁白與引號對白，無須消耗任何 AI Token。';

  @override
  String get audioNarrationModeMultiAiDesc =>
      '搭配已設定的 AI 模型分析本章角色，為不同角色自動分配專屬音色。';

  @override
  String get audioCastNarratorLabel => '旁白音色';

  @override
  String get audioCastDialogueDefaultLabel => '預設對白音色';

  @override
  String audioCastCharactersHeader(int count) {
    return '本書角色聲線（$count）';
  }

  @override
  String get audioCastAiAnalyzeButton => 'AI 辨識本章角色';

  @override
  String get audioCastAiAnalyzing => '正在辨識對話角色…';

  @override
  String get audioCastPreviewTooltip => '試聽音色';

  @override
  String audioCastSelectPresetTitle(String roleName) {
    return '為「$roleName」選擇音色';
  }

  @override
  String get audioSpeedSheetTitle => '朗讀倍速';

  @override
  String get audioSleepSheetTitle => '睡眠定時關閉';

  @override
  String get audioSleepOff => '不開啟定時';

  @override
  String audioSleepMinutes(int minutes) {
    return '$minutes 分鐘後停止';
  }

  @override
  String get audioSleepEndOfChapter => '播完本章後停止';

  @override
  String get audioSleepEndOfTwoChapters => '播完兩章後停止';

  @override
  String get settingsCatAudioTitle => '聽書與語音引擎';

  @override
  String settingsCatAudioSubtitleSystem(String rate) {
    return '系統原生 Siri 語音 · ${rate}x';
  }

  @override
  String settingsCatAudioSubtitleKokoro(String rate) {
    return '離線 AI 多音色（Kokoro）· ${rate}x';
  }

  @override
  String settingsCatAudioSubtitleCloud(String rate) {
    return '雲端 BYOK 語音 · ${rate}x';
  }

  @override
  String get audioSettingsTitle => '聽書與語音引擎';

  @override
  String get audioEngineSectionTitle => '選擇語音合成引擎';

  @override
  String get audioEngineIosSystemTitle => '內建雙語離線引擎（普通話／廣東話·免下載）';

  @override
  String get audioEngineIosSystemDesc =>
      '普通話採用 App 內置獨立離線神經網路模型，廣東話支援內建語音與離線包，完全不受 iOS 系統語言影響。';

  @override
  String get audioEngineLocalKokoroTitle => '進階離線 AI 語音包（普通話多角色／廣東話）';

  @override
  String get audioEngineLocalKokoroDesc =>
      '可額外下載普通話 Kokoro（8 聲線·約 140 MB）及廣東話 VITS（約 103 MB）語音包，完全離線合成。';

  @override
  String get audioEngineCloudByokTitle => '雲端自訂 TTS API（BYOK）';

  @override
  String get audioEngineCloudByokDesc =>
      '連接您的 OpenAI Audio、SiliconFlow CosyVoice2 或相容 /audio/speech HTTPS 服務。';

  @override
  String get audioKokoroCardTitle => '離線雙語 AI 語音包（普通話 Kokoro ／ 廣東話 VITS）';

  @override
  String audioKokoroStatusInstalled(String mb) {
    return '已就緒（約 $mb MB）';
  }

  @override
  String get audioKokoroStatusNotInstalled => '普通話包（Kokoro v1.1）尚未下載（約 140 MB）';

  @override
  String audioKokoroStatusDownloading(int percent) {
    return '正在下載語音包… $percent%';
  }

  @override
  String get audioKokoroStatusExtracting => '正在於背景解壓模型檔案…';

  @override
  String get audioKokoroDownloadButton => '下載並安裝語音包';

  @override
  String get audioKokoroCancelButton => '取消下載';

  @override
  String get audioKokoroDeleteButton => '移除離線語音包';

  @override
  String get audioSystemVoiceSectionTitle => '雙語聲線選擇（內建普通話／廣東話）';

  @override
  String get audioSystemVoiceAuto => '自動依所選語言匹配內建聲線（推薦）';

  @override
  String get audioSystemVoiceHint =>
      'App 已內置獨立普通話模型及廣東話聲線，不依賴 iOS 系統語言設定，選擇後即時生效。';

  @override
  String get audioCloudSectionTitle => '雲端 BYOK 語音設定';

  @override
  String get audioCloudPresetLabel => '快速套用服務商';

  @override
  String get audioCloudBaseUrlLabel => 'API Base URL（僅限 HTTPS）';

  @override
  String get audioCloudModelLabel => 'TTS 模型名稱';

  @override
  String get audioCloudApiKeyLabel => 'TTS API Key（加密儲存在系統鑰匙圈）';

  @override
  String get audioCloudSaveAndTestButton => '儲存設定並試聽測試';

  @override
  String get audioCloudSavedToast => '已儲存雲端語音設定';

  @override
  String get audioCacheSectionTitle => '音訊快取管理（上限 300 MB）';

  @override
  String audioCacheCurrentUsage(String mb) {
    return '目前已用空間：$mb MB';
  }

  @override
  String get audioCacheClearButton => '清除所有音訊快取';

  @override
  String get audioCacheClearedToast => '已清除離線音訊快取';

  @override
  String get audioLanguageSectionTitle => '朗讀語言（內置普通話／廣東話）';

  @override
  String get audioLanguageMandarin => '普通話';

  @override
  String get audioLanguageCantonese => '廣東話';

  @override
  String get audioLanguageCantoneseKokoroHint =>
      '尚未下載離線廣東話 AI 語音包，目前暫以內建廣東話引擎朗讀；可於下方下載約 103 MB 廣東話離線模型。';

  @override
  String get audioLanguageHintSystem =>
      '普通話使用 App 內置獨立離線 AI 模型，廣東話支援內建語音與離線包，完全獨立於手機 iOS 系統語言。';

  @override
  String get audioCantonesePackTitle => '廣東話 AI 語音包（VITS Xiaomai）';

  @override
  String get audioCantonesePackNotInstalled =>
      '廣東話包（VITS Xiaomai）尚未下載（約 103 MB）';

  @override
  String get audioMandarinPackTitle => '普通話 AI 語音包（Kokoro v1.1）';

  @override
  String get audioDramaSectionTitle => '朗讀演繹風格';

  @override
  String get audioDramaModeTitle => '廣播劇風（抑揚頓挫）';

  @override
  String get audioDramaModeSubtitle => '依對白情緒與角色自動調整語調起伏、語速與句段停頓；關閉則恢復平穩朗讀。';

  @override
  String get audioDramaKokoroHintTitle => '想要更自然的角色聲線？';

  @override
  String get audioDramaKokoroHintDesc =>
      '下載 Kokoro 多角色語音包（約 140 MB），即可享有 8 種獨立聲線與更細膩的廣播劇語調。';

  @override
  String get audioDramaKokoroDownloadAction => '立即下載 Kokoro';
}

/// The translations for Chinese, using the Han script (`zh_Hans`).
class AppLocalizationsZhHans extends AppLocalizationsZh {
  AppLocalizationsZhHans() : super('zh_Hans');

  @override
  String get appTitle => '书天下';

  @override
  String get tabLibrary => '书架';

  @override
  String get tabDiscover => '找书';

  @override
  String get tabAudio => '听书';

  @override
  String get tabSettings => '设置';

  @override
  String get actionCancel => '取消';

  @override
  String get actionClose => '关闭';

  @override
  String get actionDismissNotice => '关闭提示';

  @override
  String get actionRetry => '重试';

  @override
  String get actionSkip => '跳过';

  @override
  String get actionNext => '下一步';

  @override
  String get actionGetStarted => '开始使用';

  @override
  String get actionConfirmDelete => '确认删除';

  @override
  String get startupInitFailed => '初始化本地书库失败';

  @override
  String get licensePublicDomain => '公版书';

  @override
  String get licenseUserOwned => '自带书籍';

  @override
  String get licenseOfficialSample => '官方试读';

  @override
  String get licenseMetadataOnly => '仅供参考';

  @override
  String get licenseBlocked => '已拦截';

  @override
  String get onboardingTitle1 => '欢迎使用书天下';

  @override
  String get onboardingBody1 =>
      '纯本地优先、零追踪、免登录账号的中文阅读器。\n支持繁體中文与简体中文在 App 内即时切换。';

  @override
  String get onboardingTitle2 => '合法来源与设备私密存储';

  @override
  String get onboardingBody2 =>
      '本应用不内置任何书籍，仅支持合法公版书目录与您拥有阅读权利的本地 EPUB / TXT / BookPack 文件，且不破解任何 DRM。';

  @override
  String get onboardingTitle3 => '可选 BYOK AI 与听书预留';

  @override
  String get onboardingBody3 =>
      '可选接入您的远程 HTTPS AI API Key 进行智能找书与整理章节标题（不碰正文、发送前必经明确同意）；底层也已预留多角色有声听书架构。';

  @override
  String get onboardingSampleBook1 => '三国演义';

  @override
  String get onboardingSampleBook2 => '红楼梦';

  @override
  String get onboardingSampleBook3 => '诗经';

  @override
  String get libraryEmptyTitle => '书架还是空的';

  @override
  String get libraryEmptySubtitle =>
      '可通过 AI 找书与公版书库搜索经典文学，或导入您拥有阅读权利的本地 EPUB / TXT 文件。';

  @override
  String libraryBookMeta(String author, int chapters, int words) {
    return '$author · $chapters 章 · 约 $words 字';
  }

  @override
  String libraryReadPercent(int percent) {
    return '已读 $percent%';
  }

  @override
  String get discoverTabCatalog => 'AI 找书';

  @override
  String get discoverTabLocal => '导入本地文件';

  @override
  String get discoverSearchHint => '书名、自然语言描述，或粘贴公开 https:// 网址';

  @override
  String get discoverSearchButton => '搜索';

  @override
  String get discoverFilterChinese => '中文优先';

  @override
  String get discoverFilterAllLanguages => '全部语言';

  @override
  String get discoverSourceAll => '全部来源';

  @override
  String get discoverSourceWikisource => '维基文库';

  @override
  String get discoverSourceArchive => '公版典藏';

  @override
  String get discoverSourceWeb => '网络公开';

  @override
  String get discoverQuickPicksTitle => '精选公版经典 · 点击即搜';

  @override
  String get discoverQuickPick1 => '三国演义';

  @override
  String get discoverQuickPick2 => '红楼梦';

  @override
  String get discoverQuickPick3 => '西游记';

  @override
  String get discoverQuickPick4 => '史记';

  @override
  String get discoverQuickPick5 => '诗经';

  @override
  String get discoverAiBadge => 'AI 推荐';

  @override
  String get discoverAiSearchActiveHint => 'AI 智能找书已就绪（将并行检索公版书库并协助展开搜索）';

  @override
  String get discoverAiSearchSetupHint =>
      '提示：在“设置”接入您的 AI API Key 即可启用自然语言 AI 找书与深度清洗。';

  @override
  String get discoverRegionDisclaimer =>
      '来源说明：默认即时并行检索维基文库、Internet Archive 与 Project Gutenberg 公开典藏；导入任意公开网页前须经您确认合法阅读权利。';

  @override
  String get discoverEmptyPrompt =>
      '输入书名、自然语言（如“三国谋略经典”），或直接粘贴公开 HTTPS 网页链接；也可直接点击“搜索”浏览精选中文经典。';

  @override
  String get discoverLoadMore => '加载更多结果';

  @override
  String get discoverLoadingMore => '加载中…';

  @override
  String get discoverImportAction => '导入';

  @override
  String get discoverImportWebAction => '纯文本导入';

  @override
  String get discoverRestrictedAction => '受限';

  @override
  String get discoverUnverifiedSuffix => '（未确认公版，仅供参考）';

  @override
  String get discoverWebAttestationTitle => '公开网页导入权利声明';

  @override
  String discoverWebAttestationBody(String url) {
    return '即将从以下公开网页提取纯文本并存储至您的本机书架：\n$url\n\n请确认您对此内容拥有合法阅读权限（例如公有领域、开放授权或作者公开发布）。本应用仅进行标准纯文本排版，不绕过任何付费墙、登录限制或人机验证。';
  }

  @override
  String get discoverWebAttestationConfirm => '确认合法并提取纯文本';

  @override
  String get aiSearchConsentTitle => '第三方 AI 找书外传同意';

  @override
  String aiSearchConsentBody(String host) {
    return '您即将使用 BYOK AI 找书功能。\n\n• 发送范围：仅发送您本次输入的搜索关键词与简繁偏好。\n• 接收对象：$host（由您自行设置的远程 API 服务）。\n• 隐私保护：绝不发送您的本地书架清单或阅读记录。\n\n是否同意将查询发送至 $host？';
  }

  @override
  String get discoverLocalCardTitle => '导入您设备上的电子书';

  @override
  String get discoverLocalCardBody =>
      '• 支持格式：无 DRM 的 EPUB（.epub）、纯文本（.txt，自动识别 UTF-8 / UTF-16 / 繁体 Big5 / 简体 GBK）、以及书天下 BookPack（.wbook.zip）。\n• 安全防护：自动在后台线程解析，并具备文件大小上限、Zip-Slip 与 Zip Bomb 防护。\n• 导入前须先完成个人合法权利声明。';

  @override
  String get discoverPickLocalFile => '选择本地文件';

  @override
  String get discoverImporting => '正在解析与导入…';

  @override
  String get discoverFileTooLarge => '所选文件超过 200 MB 安全上限，已中止加载以保护设备内存。';

  @override
  String get attestationTitle => '本地导入权利声明';

  @override
  String attestationBody(String fileName) {
    return '即将导入“$fileName”。\n\n请确认您对此文件拥有合法阅读与个人使用权利，且文件不含 DRM 保护。本应用仅将文件存储在您的本机设备上，不会上传至开发者服务器。';
  }

  @override
  String get attestationConfirm => '我确认有权使用并导入';

  @override
  String get duplicateTitle => '书架已有相同书籍';

  @override
  String duplicateBody(String title) {
    return '检测到《$title》已存在于您的书架中。您要直接打开已有书籍，还是仍导入为新副本？';
  }

  @override
  String get duplicateOpenExisting => '打开已有书籍';

  @override
  String get duplicateImportCopy => '导入新副本';

  @override
  String get bookDetailTitle => '书籍详情';

  @override
  String get bookDetailLoadFailed => '无法加载书籍内容。';

  @override
  String get bookDetailStartReading => '开始阅读';

  @override
  String bookDetailContinueReading(int percent) {
    return '继续阅读（$percent%）';
  }

  @override
  String get bookDetailAiCardTitle => 'AI 章节标题整理（可选 BYOK）';

  @override
  String get bookDetailAiCardDesc =>
      '仅发送前 24 章开头片段（每章最多 500 字）以建议清晰章节名，绝不修改正文。';

  @override
  String get bookDetailAiSuggest => '建议章节标题';

  @override
  String get bookDetailAiBusy => '整理中…';

  @override
  String get bookDetailAiRestore => '一键还原原标题';

  @override
  String get aiConsentTitle => '第三方 AI 数据外传同意';

  @override
  String aiConsentBody(String host) {
    return '您即将使用 BYOK AI 章节标题建议功能。\n\n• 发送范围：最多前 24 章、每章开头 500 字（不发送整书全文）。\n• 接收对象：$host（由您自行设置的远程 API 服务）。\n• 正文保护：AI 只返回建议标题，绝不改写正文，且可随时一键还原原标题。\n\n请勿将不愿提供给第三方 AI 服务商的私人敏感文件送出。是否同意发送至 $host？';
  }

  @override
  String get aiConsentApprove => '同意并发送';

  @override
  String get bookDetailAudioCardTitle => '多角色 AI 听书（预留模块）';

  @override
  String get bookDetailAudioCardDesc =>
      '已内置离线中文引号对白拆解引擎，可先预览第一章旁白与对白区段；后续版本将接入多角色 AI 语音合成。';

  @override
  String get bookDetailAudioPreviewButton => '预览第一章对白拆解';

  @override
  String bookDetailAudioPreviewResult(int total, int dialogue, int narration) {
    return '拆解结果：共 $total 段（对白 $dialogue 段 / 旁白 $narration 段）';
  }

  @override
  String get bookDetailExportPack => '导出 BookPack 书包';

  @override
  String get bookDetailExportingPack => '正在打包 BookPack…';

  @override
  String get bookDetailExportPackSubtitle => '生成便携式 .wbook.zip 并通过系统分享';

  @override
  String get bookPackPgDialogTitle => '导出 BookPack 合规选项';

  @override
  String get bookPackPgDialogBody =>
      '此书来自 Project Gutenberg。为符合 Project Gutenberg 商标授权条款，请选择导出方式：\n\n• 附带完整授权页（默认）：保留来源标注并在书包内附带完整授权声明。\n• 去商标纯公版导出：移除所有 Project Gutenberg 商标名称。';

  @override
  String get bookPackPgStripTrademark => '去商标导出';

  @override
  String get bookPackPgIncludeLicense => '附带授权页导出';

  @override
  String get bookDetailDeleteBook => '从书架删除';

  @override
  String get deleteDialogTitle => '删除书籍';

  @override
  String deleteDialogBody(String title) {
    return '确定要删除《$title》及其本地缓存、阅读进度吗？此操作无法恢复。';
  }

  @override
  String get bookDetailLicenseNoticeTitle => '原始授权声明（License Notice）';

  @override
  String bookDetailChaptersPreview(int count) {
    return '章节目录（前 $count 章）';
  }

  @override
  String bookDetailOriginalTitlePrefix(String title) {
    return '原标题：$title';
  }

  @override
  String get readerTitleFallback => '阅读器';

  @override
  String get readerBookNotFound => '找不到已打开的书籍内容。';

  @override
  String get readerEmptyChapter => '本章暂无文字内容';

  @override
  String get readerTocTooltip => '目录';

  @override
  String get readerSettingsTooltip => '阅读设置';

  @override
  String readerTocHeader(int count) {
    return '目录（共 $count 章）';
  }

  @override
  String get readerPrevChapter => '上一章';

  @override
  String get readerNextChapter => '下一章';

  @override
  String readerFooterStatus(
    int chapter,
    int totalChapters,
    int page,
    int totalPages,
  ) {
    return '第 $chapter/$totalChapters 章 · $page/$totalPages 页';
  }

  @override
  String get readerSettingsTitle => '阅读排版设置';

  @override
  String get readerThemeLabel => '阅读背景';

  @override
  String get readerThemePaper => '纸张';

  @override
  String get readerThemeSepia => '护眼';

  @override
  String get readerThemeNight => '夜间';

  @override
  String get readerFontLabel => '字体风格';

  @override
  String get readerFontSerif => '宋体 / 衬线';

  @override
  String get readerFontSans => '黑体 / 无衬线';

  @override
  String get readerFontSizeLabel => '字号大小';

  @override
  String get readerLineHeightLabel => '行距倍数';

  @override
  String get audioReservedTitle => '多角色 AI 听书（架构已预留）';

  @override
  String get audioReservedSubtitle =>
      '底层已预留多角色音色（VoiceRole）、原文偏移同步（DialogueSpan）与独立音频缓存，后续版本将支持类似有声剧的多角色朗读。';

  @override
  String get audioPickBookHeading => '从书架选择一本书预览多角色对白拆解';

  @override
  String get audioNoBooksNotice => '书架目前还没有书籍，请先从“找书”导入公版书或本地文件。';

  @override
  String audioBookSubtitle(String author, int chapters) {
    return '$author · $chapters 章';
  }

  @override
  String get audioPreviewAction => '拆解预览';

  @override
  String audioLatestPreviewTitle(String chapterId) {
    return '最近一次章节拆解（$chapterId）';
  }

  @override
  String audioLatestPreviewStats(int total, int dialogue, int narration) {
    return '总区段：$total · 角色对白：$dialogue · 旁白：$narration';
  }

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsLanguageSection => '语言与字体显示';

  @override
  String get settingsLanguageLabel => '界面语言（繁／简即时切换）';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageZhHant => '繁體中文';

  @override
  String get languageZhHans => '简体中文';

  @override
  String get settingsThemeLabel => '外观主题';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get settingsAiSection => 'AI 扩展功能（BYOK 远程 API）';

  @override
  String get settingsAiNotice =>
      '支持任何 OpenAI 兼容之远程 HTTPS API（如 DeepSeek、通义千问、智谱 GLM、Kimi、OpenAI、OpenRouter、Perplexity），用于 AI 找书、章节标题整理与可选去广告清洗；外传前必经明确同意。';

  @override
  String get settingsAiEnableSwitch => '启用 BYOK AI（智能找书与标题整理）';

  @override
  String get settingsAiDeepCleanSwitch => '深度 AI 网页去广告清洗';

  @override
  String get settingsAiDeepCleanSubtitle =>
      '仅标记并移除网页广告／导航残留段落，绝不改写正文（会略微增加 API 用量）。';

  @override
  String get settingsAiBaseUrlLabel => '远程 HTTPS API Base URL';

  @override
  String get settingsAiModelLabel => '模型名称';

  @override
  String get settingsAiKeySavedLabel => 'API Key（已安全存储，输入新值可覆盖）';

  @override
  String get settingsAiKeyInputLabel => '输入您的 API Key';

  @override
  String get settingsWebSearchSectionLabel => '选配联网搜索 API（供无内置联网之模型发现公开网页）';

  @override
  String get settingsWebSearchNone => '停用';

  @override
  String get settingsWebSearchTavily => 'Tavily';

  @override
  String get settingsWebSearchBrave => 'Brave';

  @override
  String get settingsWebSearchKeySavedLabel => '联网搜索 API Key（已安全存储，输入新值可覆盖）';

  @override
  String settingsWebSearchKeyInputLabel(String provider) {
    return '输入 $provider API Key';
  }

  @override
  String get settingsWebSearchClearKeyButton => '清除搜索 Key';

  @override
  String get settingsAiSaveButton => '保存 AI 设置';

  @override
  String get settingsAiSavedToast => '已保存 BYOK AI 设置';

  @override
  String get settingsAiClearKeyButton => '清除 API Key';

  @override
  String settingsAiRevokeConsent(String host) {
    return '撤销外传同意（$host）';
  }

  @override
  String get settingsLegalSection => '隐私与法务信息';

  @override
  String get settingsLegalNotice =>
      '本应用不内置任何书籍、无自家后端服务器、无追踪分析。所有书籍与阅读进度均存储在您的设备上。';

  @override
  String get settingsDataDisclosure =>
      '外部请求披露：\n1. 搜索公版书时，会将搜索关键词发送至公开典藏目录（维基文库 zh.wikisource.org、Internet Archive、Project Gutenberg）。\n2. 仅当您手动启用 BYOK AI 并明确同意目标主机后，才会将找书查询、章节开头或待检段落送至您自行设置之远程 HTTPS API（以及您选配之博查／智谱／Tavily／Brave 搜索 API）。\n3. 导入公开网页前须经您确认合法阅读权限；所有公版书状态请依您所在地的版权法规使用。';

  @override
  String get settingsPrivacyPolicyButton => '查看隐私权政策';

  @override
  String get settingsOpenSourceLicensesButton => '查看开源授权条款';

  @override
  String bookCount(int count) {
    return '共 $count 本书';
  }

  @override
  String get actionSave => '保存';

  @override
  String get libraryContinueReadingTitle => '继续阅读';

  @override
  String get libraryContinueReadingButton => '立即续读';

  @override
  String libraryRemainingMinutes(int minutes) {
    return '约剩 $minutes 分钟';
  }

  @override
  String libraryStatsSummary(int minutes, int days) {
    return '今日阅读 $minutes 分钟 · 连续 $days 天';
  }

  @override
  String get librarySearchHint => '搜索书架书名或作者';

  @override
  String get librarySearchNoMatches => '书架中找不到符合条件的书籍';

  @override
  String get librarySortRecent => '最近阅读';

  @override
  String get librarySortTitle => '书名排序';

  @override
  String get librarySortProgress => '阅读进度';

  @override
  String get librarySortAdded => '导入时间';

  @override
  String get libraryViewListTooltip => '列表视图';

  @override
  String get libraryViewGridTooltip => '书柜封面墙';

  @override
  String get libraryQuickDetails => '查看详情';

  @override
  String get readerThemeSage => '竹青';

  @override
  String get readerFlowModeLabel => '翻页方式';

  @override
  String get readerFlowPaginated => '左右翻页';

  @override
  String get readerFlowScrolled => '上下滚动';

  @override
  String get readerMarginLabel => '页面边距';

  @override
  String get readerMarginCompact => '窄';

  @override
  String get readerMarginStandard => '标准';

  @override
  String get readerMarginGenerous => '宽';

  @override
  String get readerDimLabel => '夜间护眼降亮度';

  @override
  String get readerSearchTooltip => '书内搜索';

  @override
  String get readerBookmarkAddTooltip => '加入书签';

  @override
  String get readerBookmarkRemoveTooltip => '移除书签';

  @override
  String get readerBookmarkAddedToast => '已加入书签';

  @override
  String get readerBookmarkRemovedToast => '已移除书签';

  @override
  String get readerNoteTooltip => '划线与笔记';

  @override
  String get readerNightToggleTooltip => '切换日夜阅读';

  @override
  String get readerNavTabToc => '目录';

  @override
  String get readerNavTabBookmarks => '书签';

  @override
  String get readerNavTabNotes => '笔记';

  @override
  String get readerTocSearchHint => '筛选章节标题';

  @override
  String get readerBookmarksEmpty => '这本书还没有书签。\n阅读时点击右上角书签图标即可收藏当前页。';

  @override
  String get readerNotesEmpty => '这本书还没有划线摘录与笔记。\n点击工具栏“笔记”即可摘录金句并写下心得。';

  @override
  String get readerAddNoteTitle => '新增划线摘录与笔记';

  @override
  String get readerNoteQuoteLabel => '摘录原文';

  @override
  String get readerNoteInputLabel => '个人心得笔记（可留空）';

  @override
  String get readerNoteColorLabel => '划线墨色';

  @override
  String get readerNoteColorVermilion => '朱砂';

  @override
  String get readerNoteColorCeladon => '青瓷';

  @override
  String get readerNoteColorAmber => '古铜';

  @override
  String get readerNoteSave => '保存摘录';

  @override
  String get readerNoteSavedToast => '已保存划线与笔记';

  @override
  String get readerNotesExportAction => '导出笔记（Markdown）';

  @override
  String get readerInBookSearchTitle => '书内全文搜索';

  @override
  String get readerInBookSearchHint => '输入人物、地名或句子关键字';

  @override
  String get readerInBookSearchPrompt => '输入关键字以检索全书所有章节';

  @override
  String get readerInBookSearchNoMatches => '全书找不到相符内容';

  @override
  String readerInBookSearchCount(int count) {
    return '找到 $count 处结果';
  }

  @override
  String readerScrolledNextChapter(String title) {
    return '继续阅读下一章：$title';
  }

  @override
  String get readerScrolledEndOfBook => '已读至本书末尾';

  @override
  String readerScrubberChapterPreview(int current, int total, String title) {
    return '第 $current/$total 章 · $title';
  }

  @override
  String get bookDetailEditMetadataTooltip => '编辑书名与作者';

  @override
  String get bookDetailEditMetadataTitle => '编辑书籍信息';

  @override
  String get bookDetailEditTitleLabel => '书名';

  @override
  String get bookDetailEditAuthorLabel => '作者';

  @override
  String get bookDetailMetadataSavedToast => '已更新书籍信息';

  @override
  String get bookDetailAnnotationsCardTitle => '书签与读书笔记';

  @override
  String bookDetailAnnotationsSummary(int bookmarks, int notes) {
    return '$bookmarks 个书签 · $notes 条划线笔记';
  }

  @override
  String get bookDetailAnnotationsEmpty => '尚未建立书签或笔记，开始阅读即可随时摘录金句。';

  @override
  String bookDetailViewAllChapters(int count) {
    return '查看全部 $count 章';
  }

  @override
  String get audioRoleNarrator => '旁白';

  @override
  String get audioRoleDialogue => '角色对白';

  @override
  String audioScriptPreviewHeading(int count) {
    return '对白剧本拆解预览（前 $count 段）';
  }

  @override
  String get settingsAiPresetsLabel => '常用服务商快速填入（仅填入网址与推荐模型，仍使用您自有 API Key）';

  @override
  String settingsAiStatusReady(String model) {
    return 'AI 已就绪：$model';
  }

  @override
  String settingsAiStatusReadyNativeWeb(String model) {
    return 'AI 已就绪：$model · 支持原生联网找书';
  }

  @override
  String get settingsAiStatusKeyDisabled => '已保存 API Key，但尚未开启上方“启用 BYOK AI”开关';

  @override
  String get settingsAiStatusMissingKey => '已开启开关，请输入您的 API Key 并点击保存';

  @override
  String get settingsAiStatusNotConfigured => '尚未启用 AI（目前仅检索公版书库）';

  @override
  String get settingsAiTestButton => '测试连接';

  @override
  String get settingsAiTestingButton => '测试中…';

  @override
  String get settingsWebSearchBocha => '博查';

  @override
  String get settingsWebSearchZhipu => '智谱';

  @override
  String get discoverAiDisabledBanner =>
      '检测到您已保存 API Key，但尚未开启“启用 BYOK AI”开关，搜索目前尚未调用您的 AI。';

  @override
  String get discoverGoSettingsButton => '前往设置';

  @override
  String get discoverUnsupportedFileType =>
      '仅支持 .epub、.txt 与 .wbook.zip（BookPack）文件。';

  @override
  String get discoverLocalReadFailed =>
      '无法读取所选文件（若文件位于 iCloud 云盘，请先在“文件”App 下载至本机后再导入）。';

  @override
  String discoverBookSourcesChip(int enabled, int total) {
    return '书源（$enabled/$total）';
  }

  @override
  String get discoverSourceBookSource => '内置书源';

  @override
  String get discoverBookSourceBadge => '内置书源';

  @override
  String get discoverImportBookSourceAction => '书源导入';

  @override
  String get discoverFallbackOnlineButton => '改用网络搜索';

  @override
  String get bookSourceScreenTitle => '内置书源管理';

  @override
  String get bookSourceSearchHint => '筛选书源名称、分组或网址';

  @override
  String bookSourceSummaryBanner(int total, int executable, int enabled) {
    return '已内置 $total 条书源，其中 $executable 条支持直连规则引擎（当前启用 $enabled 条）。搜索时将优先从已启用书源查找，查无结果再自动转往网络搜索。';
  }

  @override
  String get bookSourceFilterExecutable => '可直接检索';

  @override
  String get bookSourceFilterAll => '全部书源';

  @override
  String get bookSourceFilterEnabled => '已启用';

  @override
  String get bookSourceEnableAllAction => '启用全部可用';

  @override
  String get bookSourceDisableAllAction => '全部停用';

  @override
  String get bookSourceCompatExecutable => '支持直连检索';

  @override
  String get bookSourceCompatJs => '需 JS 脚本（自动跳过）';

  @override
  String get bookSourceCompatLogin => '需账号登录（自动跳过）';

  @override
  String get bookSourceCompatNonText => '非文字书源（自动跳过）';

  @override
  String get bookSourceCompatMissing => '规则不完整（自动跳过）';

  @override
  String get bookSourceEmptyFilter => '找不到符合条件的书源。';

  @override
  String get organizeCardTitle => '书本整理（去广告与流畅排版）';

  @override
  String get organizeCardDesc =>
      '使用您加入的 API Key 与规则引擎去除广告、网址水印、求票提示并修复异常断行与标点，不改写原文情节，并保留原文供随时一键还原。';

  @override
  String organizeStatusCount(int organized, int total) {
    return '已整理 $organized / $total 章';
  }

  @override
  String get organizeStartButton => '整理书本正文';

  @override
  String get organizeCancelButton => '中止整理';

  @override
  String get organizeRestoreButton => '还原原始正文';

  @override
  String organizeProgressLabel(int done, int total, String title) {
    return '正在整理第 $done/$total 章：$title';
  }

  @override
  String get organizeSheetTitle => '选择书本整理范围与方式';

  @override
  String get organizeScopeCurrent => '仅整理当前阅读章节';

  @override
  String get organizeScopeUnorganized => '整理尚未整理的章节';

  @override
  String get organizeScopeAll => '重新整理全书章节';

  @override
  String get organizeUseAiToggleTitle => '使用已设置的 AI API Key 深度整理';

  @override
  String get organizeUseAiToggleSubtitle =>
      '开启后会将章节片段交由您的远程 AI 去除隐藏广告并优化流畅度；关闭则仅使用本地规则快速整理。';

  @override
  String get organizeAiNotReadyHint =>
      '尚未启用 AI API Key，目前将改用本地规则为您去除常见广告与修复异常断行。';

  @override
  String get organizeConsentTitle => '确认发送章节正文进行 AI 整理';

  @override
  String organizeConsentBody(String host) {
    return '书本整理功能会将所选章节的正文片段发送至您自行设置的远程 AI 主机（$host），仅用于去除广告杂讯与修复断行标点，不会改写剧情，且原始正文会完整保留于本机供您随时还原。是否同意？';
  }

  @override
  String get organizeConfirmStart => '开始整理';

  @override
  String organizeRestoredToast(int count) {
    return '已还原 $count 个章节的原始正文。';
  }

  @override
  String get readerOrganizeChapterTooltip => '整理本章正文';

  @override
  String get discoverImportWaitNotice => '正在后台解析并加载完整书籍内容，进度条完成后即可点击阅读。';

  @override
  String get libraryImportingWaitToast => '书籍正在导入与加载中，请待进度条完成后再点击阅读。';

  @override
  String get discoverPreviewScreenTitle => '书籍详情与目录';

  @override
  String get discoverPreviewViewDetailAction => '详情与目录';

  @override
  String get discoverPreviewLoading => '正在加载完整书籍信息与章节目录…';

  @override
  String get discoverPreviewRetry => '重新加载目录';

  @override
  String get discoverPreviewSynopsisTitle => '作品简介';

  @override
  String get discoverPreviewNoSynopsis => '此来源暂未提供简介，您可以通过下方章节目录确认是否为所需版本。';

  @override
  String get discoverPreviewMetaSectionTitle => '书籍信息';

  @override
  String get discoverPreviewMetaSource => '来源';

  @override
  String get discoverPreviewMetaCategory => '分类';

  @override
  String get discoverPreviewMetaWordCount => '字数';

  @override
  String get discoverPreviewMetaLatest => '最新章节';

  @override
  String get discoverPreviewMetaFormat => '格式';

  @override
  String get discoverPreviewMetaLanguage => '语言';

  @override
  String get discoverPreviewMetaUrl => '来源网址';

  @override
  String discoverPreviewChaptersTitle(int count) {
    return '章节目录（共 $count 章）';
  }

  @override
  String get discoverPreviewChapterSearchHint => '搜索章节名称或章号';

  @override
  String get discoverPreviewChapterSearchNoMatches => '找不到符合条件的章节';

  @override
  String get discoverPreviewOrderAsc => '正序';

  @override
  String get discoverPreviewOrderDesc => '倒序';

  @override
  String get discoverPreviewNoChaptersHint => '此来源尚未提供在线章节列表。';

  @override
  String get discoverPreviewImportButton => '导入并加入书架';

  @override
  String get discoverPreviewOpenReaderButton => '立即开始阅读';

  @override
  String get discoverPreviewAlreadyInLibrary => '此书已在您的书架中';

  @override
  String get discoverPreviewImportCopyButton => '重新导入副本';

  @override
  String get discoverPreviewOpenDetailButton => '前往书库详情';

  @override
  String get readerPageTurnEffectLabel => '翻页特效';

  @override
  String get readerEffectSimulation => '仿真';

  @override
  String get readerEffectCover => '覆盖';

  @override
  String get readerEffectSlide => '平移';

  @override
  String get readerEffectFade => '淡入';

  @override
  String get readerEffectNone => '无动画';

  @override
  String get readerTapTurnModeLabel => '点击翻页';

  @override
  String get readerTapStandard => '左退右进';

  @override
  String get readerTapOneHandNext => '单手皆进';

  @override
  String get readerLetterSpacingLabel => '字距调整';

  @override
  String get readerFirstLineIndentTitle => '中文段首缩进（空两格）';

  @override
  String get readerShowStatusBarTitle => '沉浸阅读显示页眉与时间进度';

  @override
  String get readerAutoReadTooltip => '自动阅读';

  @override
  String get readerAutoReadStopTooltip => '结束自动阅读';

  @override
  String get readerAutoReadSpeedLabel => '自动阅读速度';

  @override
  String get readerAutoReadPause => '暂停';

  @override
  String get readerAutoReadResume => '继续';

  @override
  String get readerAutoReadExit => '退出';

  @override
  String get readerAutoReadFinishedToast => '已自动阅读至本书末尾';

  @override
  String get settingsGroupGeneral => '常规与阅读';

  @override
  String get settingsGroupDiscovery => '书源、搜索与 AI';

  @override
  String get settingsGroupAbout => '隐私与关于';

  @override
  String get settingsCatAppearanceTitle => '外观与语言';

  @override
  String get settingsCatReadingTitle => '阅读与翻页设置';

  @override
  String get settingsCatBookSourcesTitle => '内置书源管理';

  @override
  String get settingsCatAiTitle => 'AI 模型与书本整理';

  @override
  String get settingsCatWebSearchTitle => '联网搜索 API';

  @override
  String get settingsCatPrivacyTitle => '隐私、法务与关于';

  @override
  String get settingsCatPrivacySubtitle => '本地优先存储 · 零追踪分析 · v0.1.0';

  @override
  String get settingsWebSearchSaveButton => '保存联网搜索设置';

  @override
  String get settingsWebSearchSavedToast => '已保存联网搜索设置';

  @override
  String settingsWebSearchConfiguredBadge(String provider) {
    return '$provider（已配置 Key）';
  }

  @override
  String settingsWebSearchNeedsKeyBadge(String provider) {
    return '$provider（尚未填入 Key）';
  }

  @override
  String settingsBookSourcesSummary(int enabled, int total) {
    return '已启用 $enabled / $total 条书源';
  }

  @override
  String get organizeModeSmartTitle => '智能省流（推荐，省 95%+ Token）';

  @override
  String get organizeModeSmartDesc =>
      '优先本地移除重复水印与修复断行，仅将疑似广告或异常段落合并批次送交 AI 差异修补，干净章节 0 消耗。';

  @override
  String get organizeModeDeepTitle => '全文深度精修（高耗 Token）';

  @override
  String get organizeModeDeepDesc => '逐章将全文送交 AI 校对排版，仅建议于严重乱码或 OCR 损毁书籍时使用。';

  @override
  String organizeTokenLiveUsage(String tokens, int requests) {
    return '当前消耗 $tokens tokens · AI 请求 $requests 次';
  }

  @override
  String get readerFontKai => '书卷楷体';

  @override
  String get readerFontRounded => '温润圆体';

  @override
  String get readerFontFangsong => '雅致仿宋';

  @override
  String get readerFontHeiti => '浑厚黑体';

  @override
  String get readerFontSystem => '系统默认';

  @override
  String get readerFontImportButton => '导入自定义字体';

  @override
  String get readerFontImportHint => '支持本地 .ttf / .otf 字体文件（如霞鹜文楷、思源宋体）';

  @override
  String readerFontImportedToast(String name) {
    return '已导入并应用字体：$name';
  }

  @override
  String readerFontDeletedToast(String name) {
    return '已移除自定义字体：$name';
  }

  @override
  String get readerAutoReadEnableTitle => '启用自动阅读功能';

  @override
  String get readerAutoReadEnableSubtitle =>
      '默认关闭；主动开启后才会显示自动阅读按钮与速度设置，进入书籍时不会自动启动。';

  @override
  String get readerScriptModeLabel => '正文繁简转换（不改动原书文件）';

  @override
  String get readerScriptOriginal => '原文';

  @override
  String get readerScriptTraditional => '转繁体';

  @override
  String get readerScriptSimplified => '转简体';

  @override
  String get readerTextAlignLabel => '文字对齐';

  @override
  String get readerTextAlignStart => '靠左对齐';

  @override
  String get readerTextAlignJustify => '两端对齐';

  @override
  String get readerParagraphSpacingLabel => '段落间距';

  @override
  String readerChapterRemainingMinutes(int minutes) {
    return '本章约 $minutes 分钟';
  }

  @override
  String get readerChapterRemainingLessThanOne => '本章 < 1 分钟';

  @override
  String get readerTocSortAscendingTooltip => '切换为倒序目录';

  @override
  String get readerTocSortDescendingTooltip => '切换为正序目录';

  @override
  String get libraryPinBookAction => '置顶书籍';

  @override
  String get libraryUnpinBookAction => '取消置顶';

  @override
  String get libraryPinnedBadge => '已置顶';

  @override
  String get libraryBookMoreTooltip => '更多操作';

  @override
  String libraryStatsGoalHint(int minutes) {
    return '目标 $minutes 分钟';
  }

  @override
  String get readingStatsSheetTitle => '阅读统计与每日目标';

  @override
  String get readingStatsTodayLabel => '今日阅读';

  @override
  String get readingStatsStreakLabel => '连续阅读';

  @override
  String get readingStatsTotalLabel => '累计时长';

  @override
  String get readingStatsLast7DaysTitle => '近 7 日阅读记录';

  @override
  String get readingStatsDailyGoalTitle => '每日阅读目标';

  @override
  String readingStatsGoalMinutesOption(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String readingStatsMinutesValue(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String readingStatsDaysValue(int days) {
    return '$days 天';
  }

  @override
  String readingStatsGoalProgressLabel(int today, int goal) {
    return '今日进度 $today / $goal 分钟';
  }

  @override
  String get bookDetailStartListeningButton => '开始听书';

  @override
  String bookDetailContinueListeningButton(String chapter) {
    return '继续听书（$chapter）';
  }

  @override
  String get readerListenTooltip => '听书朗读';

  @override
  String readerAudioPlayingBanner(String speaker) {
    return '朗读中 · $speaker';
  }

  @override
  String readerAudioPausedBanner(String speaker) {
    return '已暂停 · $speaker';
  }

  @override
  String get readerAudioStopTooltip => '结束听书';

  @override
  String get audioStageSubtitleIdle => '随时从书籍章节开启沉浸式多角色有声书';

  @override
  String get audioStageCurrentBookLabel => '正在聆听';

  @override
  String get audioStageTranscriptTitle => '同步字幕与段落（点击跳转）';

  @override
  String get audioStageBookshelfQuickStart => '选择书架书籍开始听书';

  @override
  String get audioStageEmptyBookshelf => '书架目前为空，先导入或搜索小说后即可一键听书。';

  @override
  String get audioStagePreviousSegment => '上一句';

  @override
  String get audioStageNextSegment => '下一句';

  @override
  String get audioStagePreviousChapter => '上一章';

  @override
  String get audioStageNextChapter => '下一章';

  @override
  String audioStageSpeedButton(String rate) {
    return '${rate}x';
  }

  @override
  String get audioStageSleepButton => '定时';

  @override
  String audioStageSleepRemaining(String time) {
    return '定时 $time';
  }

  @override
  String get audioStageCastButton => '音色与角色';

  @override
  String get audioStageEngineSettingsButton => '语音引擎';

  @override
  String get audioMiniPlayTooltip => '播放';

  @override
  String get audioMiniPauseTooltip => '暂停';

  @override
  String get audioMiniCloseTooltip => '关闭听书';

  @override
  String get audioVoiceCastSheetTitle => '音色配置与多角色旁白';

  @override
  String get audioNarrationModeLabel => '配音模式';

  @override
  String get audioNarrationModeSingle => '单一旁白';

  @override
  String get audioNarrationModeMultiRule => '双声对话（0 消耗）';

  @override
  String get audioNarrationModeMultiAi => 'AI 角色识别';

  @override
  String get audioNarrationModeSingleDesc => '全章节使用同一位沉稳旁白音色朗读，流畅稳定。';

  @override
  String get audioNarrationModeMultiRuleDesc =>
      '自动区分正文旁白与引号对话，无需消耗任何 AI Token。';

  @override
  String get audioNarrationModeMultiAiDesc =>
      '搭配已设置的 AI 模型分析本章角色，为不同角色自动分配专属音色。';

  @override
  String get audioCastNarratorLabel => '旁白音色';

  @override
  String get audioCastDialogueDefaultLabel => '默认对话音色';

  @override
  String audioCastCharactersHeader(int count) {
    return '本书角色声线（$count）';
  }

  @override
  String get audioCastAiAnalyzeButton => 'AI 识别本章角色';

  @override
  String get audioCastAiAnalyzing => '正在识别对话角色…';

  @override
  String get audioCastPreviewTooltip => '试听音色';

  @override
  String audioCastSelectPresetTitle(String roleName) {
    return '为“$roleName”选择音色';
  }

  @override
  String get audioSpeedSheetTitle => '朗读倍速';

  @override
  String get audioSleepSheetTitle => '睡眠定时关闭';

  @override
  String get audioSleepOff => '不开启定时';

  @override
  String audioSleepMinutes(int minutes) {
    return '$minutes 分钟后停止';
  }

  @override
  String get audioSleepEndOfChapter => '播完本章后停止';

  @override
  String get audioSleepEndOfTwoChapters => '播完两章后停止';

  @override
  String get settingsCatAudioTitle => '听书与语音引擎';

  @override
  String settingsCatAudioSubtitleSystem(String rate) {
    return '系统原生 Siri 语音 · ${rate}x';
  }

  @override
  String settingsCatAudioSubtitleKokoro(String rate) {
    return '离线 AI 多音色（Kokoro）· ${rate}x';
  }

  @override
  String settingsCatAudioSubtitleCloud(String rate) {
    return '云端 BYOK 语音 · ${rate}x';
  }

  @override
  String get audioSettingsTitle => '听书与语音引擎';

  @override
  String get audioEngineSectionTitle => '选择语音合成引擎';

  @override
  String get audioEngineIosSystemTitle => '内建双语离线引擎（普通话／广东话·免下载）';

  @override
  String get audioEngineIosSystemDesc =>
      '普通话采用 App 内置独立离线神经网络模型，广东话支持内建语音与离线包，完全不受 iOS 系统语言影响。';

  @override
  String get audioEngineLocalKokoroTitle => '进阶离线 AI 语音包（普通话多角色／广东话）';

  @override
  String get audioEngineLocalKokoroDesc =>
      '可额外下载普通话 Kokoro（8 声线·约 140 MB）及广东话 VITS（约 103 MB）语音包，完全离线合成。';

  @override
  String get audioEngineCloudByokTitle => '云端自定义 TTS API（BYOK）';

  @override
  String get audioEngineCloudByokDesc =>
      '连接您的 OpenAI Audio、SiliconFlow CosyVoice2 或兼容 /audio/speech HTTPS 服务。';

  @override
  String get audioKokoroCardTitle => '离线双语 AI 语音包（普通话 Kokoro ／ 广东话 VITS）';

  @override
  String audioKokoroStatusInstalled(String mb) {
    return '已就绪（约 $mb MB）';
  }

  @override
  String get audioKokoroStatusNotInstalled => '普通话包（Kokoro v1.1）尚未下载（约 140 MB）';

  @override
  String audioKokoroStatusDownloading(int percent) {
    return '正在下载语音包… $percent%';
  }

  @override
  String get audioKokoroStatusExtracting => '正在后台解压模型文件…';

  @override
  String get audioKokoroDownloadButton => '下载并安装语音包';

  @override
  String get audioKokoroCancelButton => '取消下载';

  @override
  String get audioKokoroDeleteButton => '移除离线语音包';

  @override
  String get audioSystemVoiceSectionTitle => '双语声线选择（内建普通话／广东话）';

  @override
  String get audioSystemVoiceAuto => '自动依所选语言匹配内建声线（推荐）';

  @override
  String get audioSystemVoiceHint =>
      'App 已内置独立普通话模型及广东话声线，不依赖 iOS 系统语言设置，选择后即时生效。';

  @override
  String get audioCloudSectionTitle => '云端 BYOK 语音设置';

  @override
  String get audioCloudPresetLabel => '快速套用服务商';

  @override
  String get audioCloudBaseUrlLabel => 'API Base URL（仅限 HTTPS）';

  @override
  String get audioCloudModelLabel => 'TTS 模型名称';

  @override
  String get audioCloudApiKeyLabel => 'TTS API Key（加密存储在系统钥匙串）';

  @override
  String get audioCloudSaveAndTestButton => '保存设置并试听测试';

  @override
  String get audioCloudSavedToast => '已保存云端语音设置';

  @override
  String get audioCacheSectionTitle => '音频缓存管理（上限 300 MB）';

  @override
  String audioCacheCurrentUsage(String mb) {
    return '当前已用空间：$mb MB';
  }

  @override
  String get audioCacheClearButton => '清除所有音频缓存';

  @override
  String get audioCacheClearedToast => '已清除离线音频缓存';

  @override
  String get audioLanguageSectionTitle => '朗读语言（内置普通话／广东话）';

  @override
  String get audioLanguageMandarin => '普通话';

  @override
  String get audioLanguageCantonese => '广东话';

  @override
  String get audioLanguageCantoneseKokoroHint =>
      '尚未下载离线广东话 AI 语音包，目前暂以内建广东话引擎朗读；可于下方下载约 103 MB 广东话离线模型。';

  @override
  String get audioLanguageHintSystem =>
      '普通话使用 App 内置独立离线 AI 模型，广东话支持内建语音与离线包，完全独立于手机 iOS 系统语言。';

  @override
  String get audioCantonesePackTitle => '广东话 AI 语音包（VITS Xiaomai）';

  @override
  String get audioCantonesePackNotInstalled =>
      '广东话包（VITS Xiaomai）尚未下载（约 103 MB）';

  @override
  String get audioMandarinPackTitle => '普通话 AI 语音包（Kokoro v1.1）';

  @override
  String get audioDramaSectionTitle => '朗读演绎风格';

  @override
  String get audioDramaModeTitle => '广播剧风（抑扬顿挫）';

  @override
  String get audioDramaModeSubtitle => '依对白情绪与角色自动调整语调起伏、语速与句段停顿；关闭则恢复平稳朗读。';

  @override
  String get audioDramaKokoroHintTitle => '想要更自然的角色声线？';

  @override
  String get audioDramaKokoroHintDesc =>
      '下载 Kokoro 多角色语音包（约 140 MB），即可享有 8 种独立声线与更细腻的广播剧语调。';

  @override
  String get audioDramaKokoroDownloadAction => '立即下载 Kokoro';
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class AppLocalizationsZhHant extends AppLocalizationsZh {
  AppLocalizationsZhHant() : super('zh_Hant');

  @override
  String get appTitle => '書天下';

  @override
  String get tabLibrary => '書架';

  @override
  String get tabDiscover => '找書';

  @override
  String get tabAudio => '聽書';

  @override
  String get tabSettings => '設定';

  @override
  String get actionCancel => '取消';

  @override
  String get actionClose => '關閉';

  @override
  String get actionDismissNotice => '關閉提示';

  @override
  String get actionRetry => '重試';

  @override
  String get actionSkip => '略過';

  @override
  String get actionNext => '下一步';

  @override
  String get actionGetStarted => '開始使用';

  @override
  String get actionConfirmDelete => '確認刪除';

  @override
  String get startupInitFailed => '初始化本地書庫失敗';

  @override
  String get licensePublicDomain => '公版書';

  @override
  String get licenseUserOwned => '自帶書籍';

  @override
  String get licenseOfficialSample => '官方試讀';

  @override
  String get licenseMetadataOnly => '僅供參考';

  @override
  String get licenseBlocked => '已封鎖';

  @override
  String get onboardingTitle1 => '歡迎使用書天下';

  @override
  String get onboardingBody1 =>
      '純本地優先、零追蹤、免登入帳號的中文閱讀器。\n支援繁體中文與简体中文於 App 內即時切換。';

  @override
  String get onboardingTitle2 => '合法來源與裝置私密儲存';

  @override
  String get onboardingBody2 =>
      '本應用不內建任何書籍，僅支援合法公版書目錄與您擁有閱讀權利的本地 EPUB / TXT / BookPack 檔案，且不破解任何 DRM。';

  @override
  String get onboardingTitle3 => '可選 BYOK AI 與聽書預留';

  @override
  String get onboardingBody3 =>
      '可選接入您的遠端 HTTPS AI API Key 進行智慧找書與整理章節標題（不碰正文、傳送前必經明確同意）；底層亦已預留多角色有聲聽書架構。';

  @override
  String get onboardingSampleBook1 => '三國演義';

  @override
  String get onboardingSampleBook2 => '紅樓夢';

  @override
  String get onboardingSampleBook3 => '詩經';

  @override
  String get libraryEmptyTitle => '書架還是空的';

  @override
  String get libraryEmptySubtitle =>
      '可透過 AI 找書與公版書庫搜尋經典文學，或匯入您擁有閱讀權利的本地 EPUB / TXT 檔案。';

  @override
  String libraryBookMeta(String author, int chapters, int words) {
    return '$author · $chapters 章 · 約 $words 字';
  }

  @override
  String libraryReadPercent(int percent) {
    return '已讀 $percent%';
  }

  @override
  String get discoverTabCatalog => 'AI 找書';

  @override
  String get discoverTabLocal => '匯入本地檔案';

  @override
  String get discoverSearchHint => '書名、自然語言描述，或貼上公開 https:// 網址';

  @override
  String get discoverSearchButton => '搜尋';

  @override
  String get discoverFilterChinese => '中文優先';

  @override
  String get discoverFilterAllLanguages => '全部語言';

  @override
  String get discoverSourceAll => '全部來源';

  @override
  String get discoverSourceWikisource => '維基文庫';

  @override
  String get discoverSourceArchive => '公版典藏';

  @override
  String get discoverSourceWeb => '網路公開';

  @override
  String get discoverQuickPicksTitle => '精選公版經典 · 點擊即搜';

  @override
  String get discoverQuickPick1 => '三國演義';

  @override
  String get discoverQuickPick2 => '紅樓夢';

  @override
  String get discoverQuickPick3 => '西遊記';

  @override
  String get discoverQuickPick4 => '史記';

  @override
  String get discoverQuickPick5 => '詩經';

  @override
  String get discoverAiBadge => 'AI 推薦';

  @override
  String get discoverAiSearchActiveHint => 'AI 智慧找書已就緒（將並行檢索公版書庫並協助展開搜尋）';

  @override
  String get discoverAiSearchSetupHint =>
      '提示：在「設定」接入您的 AI API Key 即可啟用自然語言 AI 找書與深度清洗。';

  @override
  String get discoverRegionDisclaimer =>
      '來源說明：預設即時並行檢索維基文庫、Internet Archive 與 Project Gutenberg 公開典藏；匯入任意公開網頁前須經您確認合法閱讀權利。';

  @override
  String get discoverEmptyPrompt =>
      '輸入書名、自然語言（如「三國謀略經典」），或直接貼上公開 HTTPS 網頁連結；也可直接點「搜尋」瀏覽精選中文經典。';

  @override
  String get discoverLoadMore => '載入更多結果';

  @override
  String get discoverLoadingMore => '載入中…';

  @override
  String get discoverImportAction => '匯入';

  @override
  String get discoverImportWebAction => '純文字匯入';

  @override
  String get discoverRestrictedAction => '受限';

  @override
  String get discoverUnverifiedSuffix => '（未確認公版，僅供參考）';

  @override
  String get discoverWebAttestationTitle => '公開網頁匯入權利聲明';

  @override
  String discoverWebAttestationBody(String url) {
    return '即將從以下公開網頁提取純文字並儲存至您的本機書架：\n$url\n\n請確認您對此內容擁有合法閱讀權限（例如公有領域、開放授權或作者公開發布）。本應用僅進行標準純文字排版，不繞過任何付費牆、登入限制或人機驗證。';
  }

  @override
  String get discoverWebAttestationConfirm => '確認合法並提取純文字';

  @override
  String get aiSearchConsentTitle => '第三方 AI 找書外傳同意';

  @override
  String aiSearchConsentBody(String host) {
    return '您即將使用 BYOK AI 找書功能。\n\n• 傳送範圍：僅傳送您本次輸入的搜尋關鍵字與簡繁偏好。\n• 接收對象：$host（由您自行設定之遠端 API 服務）。\n• 隱私保護：絕不傳送您的本地書架清單或閱讀紀錄。\n\n是否同意將查詢傳送至 $host？';
  }

  @override
  String get discoverLocalCardTitle => '匯入您裝置上的電子書';

  @override
  String get discoverLocalCardBody =>
      '• 支援格式：無 DRM 的 EPUB（.epub）、純文字（.txt，自動辨識 UTF-8 / UTF-16 / 繁體 Big5 / 簡體 GBK）、以及書天下 BookPack（.wbook.zip）。\n• 安全防護：自動於背景執行緒解析，並具備檔案上限、Zip-Slip 與 Zip Bomb 防護。\n• 匯入前須先完成個人合法權利聲明。';

  @override
  String get discoverPickLocalFile => '選擇本地檔案';

  @override
  String get discoverImporting => '正在解析與匯入…';

  @override
  String get discoverFileTooLarge => '所選檔案超過 200 MB 安全上限，已中止載入以保護裝置記憶體。';

  @override
  String get attestationTitle => '本地匯入權利聲明';

  @override
  String attestationBody(String fileName) {
    return '即將匯入「$fileName」。\n\n請確認您對此檔案擁有合法閱讀與個人使用權利，且檔案不含 DRM 保護。本應用僅將檔案儲存在您的本機裝置上，不會上傳至開發者伺服器。';
  }

  @override
  String get attestationConfirm => '我確認有權使用並匯入';

  @override
  String get duplicateTitle => '書架已有相同書籍';

  @override
  String duplicateBody(String title) {
    return '偵測到《$title》已存在於您的書架中。您要直接開啟既有書籍，還是仍匯入為新副本？';
  }

  @override
  String get duplicateOpenExisting => '開啟既有書籍';

  @override
  String get duplicateImportCopy => '匯入新副本';

  @override
  String get bookDetailTitle => '書籍詳情';

  @override
  String get bookDetailLoadFailed => '無法載入書籍內容。';

  @override
  String get bookDetailStartReading => '開始閱讀';

  @override
  String bookDetailContinueReading(int percent) {
    return '繼續閱讀（$percent%）';
  }

  @override
  String get bookDetailAiCardTitle => 'AI 章節標題整理（可選 BYOK）';

  @override
  String get bookDetailAiCardDesc =>
      '僅傳送前 24 章開頭片段（每章最多 500 字）以建議清晰章節名，絕不修改正文。';

  @override
  String get bookDetailAiSuggest => '建議章節標題';

  @override
  String get bookDetailAiBusy => '整理中…';

  @override
  String get bookDetailAiRestore => '一鍵還原原標題';

  @override
  String get aiConsentTitle => '第三方 AI 資料外傳同意';

  @override
  String aiConsentBody(String host) {
    return '您即將使用 BYOK AI 章節標題建議功能。\n\n• 傳送範圍：最多前 24 章、每章開頭 500 字（不傳送整書全文）。\n• 接收對象：$host（由您自行設定之遠端 API 服務）。\n• 正文保護：AI 只回傳建議標題，絕不改寫正文，且可隨時一鍵還原原標題。\n\n請勿將不願提供給第三方 AI 服務商的私人敏感文件送出。是否同意傳送至 $host？';
  }

  @override
  String get aiConsentApprove => '同意並傳送';

  @override
  String get bookDetailAudioCardTitle => '多角色 AI 聽書（預留模組）';

  @override
  String get bookDetailAudioCardDesc =>
      '已內建離線中文引號對白拆解引擎，可先預覽第一章旁白與對白區段；後續版本將接入多角色 AI 語音合成。';

  @override
  String get bookDetailAudioPreviewButton => '預覽第一章對白拆解';

  @override
  String bookDetailAudioPreviewResult(int total, int dialogue, int narration) {
    return '拆解結果：共 $total 段（對白 $dialogue 段 / 旁白 $narration 段）';
  }

  @override
  String get bookDetailExportPack => '匯出 BookPack 書包';

  @override
  String get bookDetailExportingPack => '正在打包 BookPack…';

  @override
  String get bookDetailExportPackSubtitle => '產生可攜式 .wbook.zip 並透過系統分享';

  @override
  String get bookPackPgDialogTitle => '匯出 BookPack 合規選項';

  @override
  String get bookPackPgDialogBody =>
      '此書來自 Project Gutenberg。為符合 Project Gutenberg 商標授權條款，請選擇匯出方式：\n\n• 附帶完整授權頁（預設）：保留來源標註並於書包內附帶完整授權聲明。\n• 去商標純公版匯出：移除所有 Project Gutenberg 商標名稱。';

  @override
  String get bookPackPgStripTrademark => '去商標匯出';

  @override
  String get bookPackPgIncludeLicense => '附帶授權頁匯出';

  @override
  String get bookDetailDeleteBook => '從書架刪除';

  @override
  String get deleteDialogTitle => '刪除書籍';

  @override
  String deleteDialogBody(String title) {
    return '確定要刪除《$title》與其本地快取、閱讀進度嗎？此操作無法復原。';
  }

  @override
  String get bookDetailLicenseNoticeTitle => '原始授權聲明（License Notice）';

  @override
  String bookDetailChaptersPreview(int count) {
    return '章節目錄（前 $count 章）';
  }

  @override
  String bookDetailOriginalTitlePrefix(String title) {
    return '原標題：$title';
  }

  @override
  String get readerTitleFallback => '閱讀器';

  @override
  String get readerBookNotFound => '找不到已開啟的書籍內容。';

  @override
  String get readerEmptyChapter => '本章暫無文字內容';

  @override
  String get readerTocTooltip => '目錄';

  @override
  String get readerSettingsTooltip => '閱讀設定';

  @override
  String readerTocHeader(int count) {
    return '目錄（共 $count 章）';
  }

  @override
  String get readerPrevChapter => '上一章';

  @override
  String get readerNextChapter => '下一章';

  @override
  String readerFooterStatus(
    int chapter,
    int totalChapters,
    int page,
    int totalPages,
  ) {
    return '第 $chapter/$totalChapters 章 · $page/$totalPages 頁';
  }

  @override
  String get readerSettingsTitle => '閱讀排版設定';

  @override
  String get readerThemeLabel => '閱讀背景';

  @override
  String get readerThemePaper => '紙張';

  @override
  String get readerThemeSepia => '護眼';

  @override
  String get readerThemeNight => '夜間';

  @override
  String get readerFontLabel => '字體風格';

  @override
  String get readerFontSerif => '明體 / 襯線';

  @override
  String get readerFontSans => '黑體 / 無襯線';

  @override
  String get readerFontSizeLabel => '字級大小';

  @override
  String get readerLineHeightLabel => '行距倍數';

  @override
  String get audioReservedTitle => '多角色 AI 聽書（架構已預留）';

  @override
  String get audioReservedSubtitle =>
      '底層已預留多角色音色（VoiceRole）、原文偏移同步（DialogueSpan）與獨立音訊快取，後續版本將支援類似有聲劇的多角色朗讀。';

  @override
  String get audioPickBookHeading => '從書架選擇一本書預覽多角色對白拆解';

  @override
  String get audioNoBooksNotice => '書架目前還沒有書籍，請先從「找書」匯入公版書或本地檔案。';

  @override
  String audioBookSubtitle(String author, int chapters) {
    return '$author · $chapters 章';
  }

  @override
  String get audioPreviewAction => '拆解預覽';

  @override
  String audioLatestPreviewTitle(String chapterId) {
    return '最近一次章節拆解（$chapterId）';
  }

  @override
  String audioLatestPreviewStats(int total, int dialogue, int narration) {
    return '總區段：$total · 角色對白：$dialogue · 旁白：$narration';
  }

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsLanguageSection => '語言與字體顯示';

  @override
  String get settingsLanguageLabel => '介面語言（繁／簡即時切換）';

  @override
  String get languageSystem => '跟隨系統';

  @override
  String get languageZhHant => '繁體中文';

  @override
  String get languageZhHans => '简体中文';

  @override
  String get settingsThemeLabel => '外觀主題';

  @override
  String get themeSystem => '跟隨系統';

  @override
  String get themeLight => '淺色';

  @override
  String get themeDark => '深色';

  @override
  String get settingsAiSection => 'AI 擴充功能（BYOK 遠端 API）';

  @override
  String get settingsAiNotice =>
      '支援任何 OpenAI 相容之遠端 HTTPS API（如 DeepSeek、通義千問、智譜 GLM、Kimi、OpenAI、OpenRouter、Perplexity），用於 AI 找書、章節標題整理與可選去廣告清洗；外傳前必經明確同意。';

  @override
  String get settingsAiEnableSwitch => '啟用 BYOK AI（智慧找書與標題整理）';

  @override
  String get settingsAiDeepCleanSwitch => '深度 AI 網頁去廣告清洗';

  @override
  String get settingsAiDeepCleanSubtitle =>
      '僅標記並移除網頁廣告／導覽殘留段落，絕不改寫正文（會略微增加 API 用量）。';

  @override
  String get settingsAiBaseUrlLabel => '遠端 HTTPS API Base URL';

  @override
  String get settingsAiModelLabel => '模型名稱';

  @override
  String get settingsAiKeySavedLabel => 'API Key（已安全儲存，輸入新值可覆蓋）';

  @override
  String get settingsAiKeyInputLabel => '輸入您的 API Key';

  @override
  String get settingsWebSearchSectionLabel => '選配聯網搜尋 API（供無內建聯網之模型發現公開網頁）';

  @override
  String get settingsWebSearchNone => '停用';

  @override
  String get settingsWebSearchTavily => 'Tavily';

  @override
  String get settingsWebSearchBrave => 'Brave';

  @override
  String get settingsWebSearchKeySavedLabel => '聯網搜尋 API Key（已安全儲存，輸入新值可覆蓋）';

  @override
  String settingsWebSearchKeyInputLabel(String provider) {
    return '輸入 $provider API Key';
  }

  @override
  String get settingsWebSearchClearKeyButton => '清除搜尋 Key';

  @override
  String get settingsAiSaveButton => '儲存 AI 設定';

  @override
  String get settingsAiSavedToast => '已儲存 BYOK AI 設定';

  @override
  String get settingsAiClearKeyButton => '清除 API Key';

  @override
  String settingsAiRevokeConsent(String host) {
    return '撤銷外傳同意（$host）';
  }

  @override
  String get settingsLegalSection => '隱私與法務資訊';

  @override
  String get settingsLegalNotice =>
      '本應用不內建任何書籍、無自家後端伺服器、無追蹤分析。所有書籍與閱讀進度均儲存在您的裝置上。';

  @override
  String get settingsDataDisclosure =>
      '外部請求揭露：\n1. 搜尋公版書時，會將搜尋關鍵字傳送至公開典藏目錄（維基文庫 zh.wikisource.org、Internet Archive、Project Gutenberg）。\n2. 僅當您手動啟用 BYOK AI 並明確同意目標主機後，才會將找書查詢、章節開頭或待檢段落送至您自行設定之遠端 HTTPS API（以及您選配之博查／智譜／Tavily／Brave 搜尋 API）。\n3. 匯入公開網頁前須經您確認合法閱讀權限；所有公版書狀態請依您所在地之版權法規使用。';

  @override
  String get settingsPrivacyPolicyButton => '檢視隱私權政策';

  @override
  String get settingsOpenSourceLicensesButton => '檢視開源授權條款';

  @override
  String bookCount(int count) {
    return '共 $count 本書';
  }

  @override
  String get actionSave => '儲存';

  @override
  String get libraryContinueReadingTitle => '繼續閱讀';

  @override
  String get libraryContinueReadingButton => '立即續讀';

  @override
  String libraryRemainingMinutes(int minutes) {
    return '約剩 $minutes 分鐘';
  }

  @override
  String libraryStatsSummary(int minutes, int days) {
    return '今日閱讀 $minutes 分鐘 · 連續 $days 天';
  }

  @override
  String get librarySearchHint => '搜尋書架書名或作者';

  @override
  String get librarySearchNoMatches => '書架中找不到符合條件的書籍';

  @override
  String get librarySortRecent => '最近閱讀';

  @override
  String get librarySortTitle => '書名排序';

  @override
  String get librarySortProgress => '閱讀進度';

  @override
  String get librarySortAdded => '匯入時間';

  @override
  String get libraryViewListTooltip => '清單檢視';

  @override
  String get libraryViewGridTooltip => '書櫃封面牆';

  @override
  String get libraryQuickDetails => '查看詳情';

  @override
  String get readerThemeSage => '竹青';

  @override
  String get readerFlowModeLabel => '翻頁方式';

  @override
  String get readerFlowPaginated => '左右翻頁';

  @override
  String get readerFlowScrolled => '上下滾動';

  @override
  String get readerMarginLabel => '頁面邊距';

  @override
  String get readerMarginCompact => '窄';

  @override
  String get readerMarginStandard => '標準';

  @override
  String get readerMarginGenerous => '寬';

  @override
  String get readerDimLabel => '夜間護眼降亮度';

  @override
  String get readerSearchTooltip => '書內搜尋';

  @override
  String get readerBookmarkAddTooltip => '加入書籤';

  @override
  String get readerBookmarkRemoveTooltip => '移除書籤';

  @override
  String get readerBookmarkAddedToast => '已加入書籤';

  @override
  String get readerBookmarkRemovedToast => '已移除書籤';

  @override
  String get readerNoteTooltip => '畫線與筆記';

  @override
  String get readerNightToggleTooltip => '切換日夜閱讀';

  @override
  String get readerNavTabToc => '目錄';

  @override
  String get readerNavTabBookmarks => '書籤';

  @override
  String get readerNavTabNotes => '筆記';

  @override
  String get readerTocSearchHint => '篩選章節標題';

  @override
  String get readerBookmarksEmpty => '這本書還沒有書籤。\n閱讀時點擊右上角書籤圖示即可收藏當前頁。';

  @override
  String get readerNotesEmpty => '這本書還沒有畫線摘錄與筆記。\n點擊工具列「筆記」即可摘錄金句並寫下心得。';

  @override
  String get readerAddNoteTitle => '新增畫線摘錄與筆記';

  @override
  String get readerNoteQuoteLabel => '摘錄原文';

  @override
  String get readerNoteInputLabel => '個人心得筆記（可留空）';

  @override
  String get readerNoteColorLabel => '畫線墨色';

  @override
  String get readerNoteColorVermilion => '朱砂';

  @override
  String get readerNoteColorCeladon => '青瓷';

  @override
  String get readerNoteColorAmber => '古銅';

  @override
  String get readerNoteSave => '儲存摘錄';

  @override
  String get readerNoteSavedToast => '已儲存畫線與筆記';

  @override
  String get readerNotesExportAction => '匯出筆記（Markdown）';

  @override
  String get readerInBookSearchTitle => '書內全文搜尋';

  @override
  String get readerInBookSearchHint => '輸入人物、地名或句子關鍵字';

  @override
  String get readerInBookSearchPrompt => '輸入關鍵字以檢索全書所有章節';

  @override
  String get readerInBookSearchNoMatches => '全書找不到相符內容';

  @override
  String readerInBookSearchCount(int count) {
    return '找到 $count 處結果';
  }

  @override
  String readerScrolledNextChapter(String title) {
    return '繼續閱讀下一章：$title';
  }

  @override
  String get readerScrolledEndOfBook => '已讀至本書末尾';

  @override
  String readerScrubberChapterPreview(int current, int total, String title) {
    return '第 $current/$total 章 · $title';
  }

  @override
  String get bookDetailEditMetadataTooltip => '編輯書名與作者';

  @override
  String get bookDetailEditMetadataTitle => '編輯書籍資訊';

  @override
  String get bookDetailEditTitleLabel => '書名';

  @override
  String get bookDetailEditAuthorLabel => '作者';

  @override
  String get bookDetailMetadataSavedToast => '已更新書籍資訊';

  @override
  String get bookDetailAnnotationsCardTitle => '書籤與讀書筆記';

  @override
  String bookDetailAnnotationsSummary(int bookmarks, int notes) {
    return '$bookmarks 個書籤 · $notes 則畫線筆記';
  }

  @override
  String get bookDetailAnnotationsEmpty => '尚未建立書籤或筆記，開始閱讀即可隨時摘錄金句。';

  @override
  String bookDetailViewAllChapters(int count) {
    return '查看全部 $count 章';
  }

  @override
  String get audioRoleNarrator => '旁白';

  @override
  String get audioRoleDialogue => '角色對白';

  @override
  String audioScriptPreviewHeading(int count) {
    return '對白劇本拆解預覽（前 $count 段）';
  }

  @override
  String get settingsAiPresetsLabel => '常用服務商快速填入（僅填入網址與建議模型，仍使用您自有 API Key）';

  @override
  String settingsAiStatusReady(String model) {
    return 'AI 已就緒：$model';
  }

  @override
  String settingsAiStatusReadyNativeWeb(String model) {
    return 'AI 已就緒：$model · 支援原生聯網找書';
  }

  @override
  String get settingsAiStatusKeyDisabled => '已儲存 API Key，但尚未開啟上方「啟用 BYOK AI」開關';

  @override
  String get settingsAiStatusMissingKey => '已開啟開關，請輸入您的 API Key 並點擊儲存';

  @override
  String get settingsAiStatusNotConfigured => '尚未啟用 AI（目前僅檢索公版書庫）';

  @override
  String get settingsAiTestButton => '測試連線';

  @override
  String get settingsAiTestingButton => '測試中…';

  @override
  String get settingsWebSearchBocha => '博查';

  @override
  String get settingsWebSearchZhipu => '智譜';

  @override
  String get discoverAiDisabledBanner =>
      '偵測到您已儲存 API Key，但尚未開啟「啟用 BYOK AI」開關，搜尋目前尚未調用您的 AI。';

  @override
  String get discoverGoSettingsButton => '前往設定';

  @override
  String get discoverUnsupportedFileType =>
      '僅支援 .epub、.txt 與 .wbook.zip（BookPack）檔案。';

  @override
  String get discoverLocalReadFailed =>
      '無法讀取所選檔案（若檔案位於 iCloud 雲碟，請先在「檔案」App 下載至本機後再匯入）。';

  @override
  String discoverBookSourcesChip(int enabled, int total) {
    return '書源（$enabled/$total）';
  }

  @override
  String get discoverSourceBookSource => '內建書源';

  @override
  String get discoverBookSourceBadge => '內建書源';

  @override
  String get discoverImportBookSourceAction => '書源匯入';

  @override
  String get discoverFallbackOnlineButton => '改用網路搜尋';

  @override
  String get bookSourceScreenTitle => '內建書源管理';

  @override
  String get bookSourceSearchHint => '篩選書源名稱、分組或網址';

  @override
  String bookSourceSummaryBanner(int total, int executable, int enabled) {
    return '已內建 $total 條書源，其中 $executable 條支援直連規則引擎（目前啟用 $enabled 條）。搜尋時將優先從已啟用書源查找，查無結果再自動轉往網路搜尋。';
  }

  @override
  String get bookSourceFilterExecutable => '可直接檢索';

  @override
  String get bookSourceFilterAll => '全部書源';

  @override
  String get bookSourceFilterEnabled => '已啟用';

  @override
  String get bookSourceEnableAllAction => '啟用全部可用';

  @override
  String get bookSourceDisableAllAction => '全部停用';

  @override
  String get bookSourceCompatExecutable => '支援直連檢索';

  @override
  String get bookSourceCompatJs => '需 JS 腳本（自動跳過）';

  @override
  String get bookSourceCompatLogin => '需帳號登入（自動跳過）';

  @override
  String get bookSourceCompatNonText => '非文字書源（自動跳過）';

  @override
  String get bookSourceCompatMissing => '規則不完整（自動跳過）';

  @override
  String get bookSourceEmptyFilter => '找不到符合條件的書源。';

  @override
  String get organizeCardTitle => '書本整理（去廣告與流暢排版）';

  @override
  String get organizeCardDesc =>
      '使用您加入的 API Key 與規則引擎去除廣告、網址浮水印、求票提示並修復異常斷行與標點，不改寫原文情節，並保留原文供隨時一鍵還原。';

  @override
  String organizeStatusCount(int organized, int total) {
    return '已整理 $organized / $total 章';
  }

  @override
  String get organizeStartButton => '整理書本正文';

  @override
  String get organizeCancelButton => '中止整理';

  @override
  String get organizeRestoreButton => '還原原始正文';

  @override
  String organizeProgressLabel(int done, int total, String title) {
    return '正在整理第 $done/$total 章：$title';
  }

  @override
  String get organizeSheetTitle => '選擇書本整理範圍與方式';

  @override
  String get organizeScopeCurrent => '僅整理目前閱讀章節';

  @override
  String get organizeScopeUnorganized => '整理尚未整理的章節';

  @override
  String get organizeScopeAll => '重新整理全書章節';

  @override
  String get organizeUseAiToggleTitle => '使用已設定的 AI API Key 深度整理';

  @override
  String get organizeUseAiToggleSubtitle =>
      '開啟後會將章節片段交由您的遠端 AI 去除隱藏廣告並優化流暢度；關閉則僅使用本地規則快速整理。';

  @override
  String get organizeAiNotReadyHint =>
      '尚未啟用 AI API Key，目前將改用本地規則為您去除常見廣告與修復異常斷行。';

  @override
  String get organizeConsentTitle => '確認傳送章節正文進行 AI 整理';

  @override
  String organizeConsentBody(String host) {
    return '書本整理功能會將所選章節的正文片段傳送至您自行設定的遠端 AI 主機（$host），僅用於去除廣告雜訊與修復斷行標點，不會改寫劇情，且原始正文會完整保留於本機供您隨時還原。是否同意？';
  }

  @override
  String get organizeConfirmStart => '開始整理';

  @override
  String organizeRestoredToast(int count) {
    return '已還原 $count 個章節的原始正文。';
  }

  @override
  String get readerOrganizeChapterTooltip => '整理本章正文';

  @override
  String get discoverImportWaitNotice => '正在背景解析並載入完整書籍內容，進度條完成後即可點選閱讀。';

  @override
  String get libraryImportingWaitToast => '書籍正在匯入與載入中，請待進度條完成後再點選閱讀。';

  @override
  String get discoverPreviewScreenTitle => '書籍詳情與目錄';

  @override
  String get discoverPreviewViewDetailAction => '詳情與目錄';

  @override
  String get discoverPreviewLoading => '正在載入完整書籍資訊與章節目錄…';

  @override
  String get discoverPreviewRetry => '重新載入目錄';

  @override
  String get discoverPreviewSynopsisTitle => '作品簡介';

  @override
  String get discoverPreviewNoSynopsis => '此來源暫未提供簡介，您可以透過下方章節目錄確認是否為所需版本。';

  @override
  String get discoverPreviewMetaSectionTitle => '書籍資訊';

  @override
  String get discoverPreviewMetaSource => '來源';

  @override
  String get discoverPreviewMetaCategory => '分類';

  @override
  String get discoverPreviewMetaWordCount => '字數';

  @override
  String get discoverPreviewMetaLatest => '最新章節';

  @override
  String get discoverPreviewMetaFormat => '格式';

  @override
  String get discoverPreviewMetaLanguage => '語言';

  @override
  String get discoverPreviewMetaUrl => '來源網址';

  @override
  String discoverPreviewChaptersTitle(int count) {
    return '章節目錄（共 $count 章）';
  }

  @override
  String get discoverPreviewChapterSearchHint => '搜尋章節名稱或章號';

  @override
  String get discoverPreviewChapterSearchNoMatches => '找不到符合條件的章節';

  @override
  String get discoverPreviewOrderAsc => '正序';

  @override
  String get discoverPreviewOrderDesc => '倒序';

  @override
  String get discoverPreviewNoChaptersHint => '此來源尚未提供線上章節清單。';

  @override
  String get discoverPreviewImportButton => '匯入並加入書架';

  @override
  String get discoverPreviewOpenReaderButton => '立即開始閱讀';

  @override
  String get discoverPreviewAlreadyInLibrary => '此書已在您的書架中';

  @override
  String get discoverPreviewImportCopyButton => '重新匯入副本';

  @override
  String get discoverPreviewOpenDetailButton => '前往書庫詳情';

  @override
  String get readerPageTurnEffectLabel => '翻頁特效';

  @override
  String get readerEffectSimulation => '仿真';

  @override
  String get readerEffectCover => '覆蓋';

  @override
  String get readerEffectSlide => '平移';

  @override
  String get readerEffectFade => '淡入';

  @override
  String get readerEffectNone => '無動畫';

  @override
  String get readerTapTurnModeLabel => '點擊翻頁';

  @override
  String get readerTapStandard => '左退右進';

  @override
  String get readerTapOneHandNext => '單手皆進';

  @override
  String get readerLetterSpacingLabel => '字距調整';

  @override
  String get readerFirstLineIndentTitle => '中文段首縮排（空兩格）';

  @override
  String get readerShowStatusBarTitle => '沉浸閱讀顯示頁眉與時間進度';

  @override
  String get readerAutoReadTooltip => '自動閱讀';

  @override
  String get readerAutoReadStopTooltip => '結束自動閱讀';

  @override
  String get readerAutoReadSpeedLabel => '自動閱讀速度';

  @override
  String get readerAutoReadPause => '暫停';

  @override
  String get readerAutoReadResume => '繼續';

  @override
  String get readerAutoReadExit => '退出';

  @override
  String get readerAutoReadFinishedToast => '已自動閱讀至本書末尾';

  @override
  String get settingsGroupGeneral => '一般與閱讀';

  @override
  String get settingsGroupDiscovery => '書源、搜尋與 AI';

  @override
  String get settingsGroupAbout => '隱私與關於';

  @override
  String get settingsCatAppearanceTitle => '外觀與語言';

  @override
  String get settingsCatReadingTitle => '閱讀與翻頁設定';

  @override
  String get settingsCatBookSourcesTitle => '內建書源管理';

  @override
  String get settingsCatAiTitle => 'AI 模型與書本整理';

  @override
  String get settingsCatWebSearchTitle => '聯網搜尋 API';

  @override
  String get settingsCatPrivacyTitle => '隱私、法務與關於';

  @override
  String get settingsCatPrivacySubtitle => '本地優先儲存 · 零追蹤分析 · v0.1.0';

  @override
  String get settingsWebSearchSaveButton => '儲存聯網搜尋設定';

  @override
  String get settingsWebSearchSavedToast => '已儲存聯網搜尋設定';

  @override
  String settingsWebSearchConfiguredBadge(String provider) {
    return '$provider（已設定 Key）';
  }

  @override
  String settingsWebSearchNeedsKeyBadge(String provider) {
    return '$provider（尚未填入 Key）';
  }

  @override
  String settingsBookSourcesSummary(int enabled, int total) {
    return '已啟用 $enabled / $total 條書源';
  }

  @override
  String get organizeModeSmartTitle => '智慧省流（推薦，省 95%+ Token）';

  @override
  String get organizeModeSmartDesc =>
      '優先本地移除重複浮水印與修復斷行，僅將疑似廣告或異常段落合併批次送交 AI 差異修補，乾淨章節 0 消耗。';

  @override
  String get organizeModeDeepTitle => '全文深度精修（高耗 Token）';

  @override
  String get organizeModeDeepDesc => '逐章將全文送交 AI 校對排版，僅建議於嚴重亂碼或 OCR 損毀書籍時使用。';

  @override
  String organizeTokenLiveUsage(String tokens, int requests) {
    return '目前消耗 $tokens tokens · AI 請求 $requests 次';
  }

  @override
  String get readerFontKai => '書卷楷體';

  @override
  String get readerFontRounded => '溫潤圓體';

  @override
  String get readerFontFangsong => '雅緻仿宋';

  @override
  String get readerFontHeiti => '渾厚黑體';

  @override
  String get readerFontSystem => '系統預設';

  @override
  String get readerFontImportButton => '匯入自訂字體';

  @override
  String get readerFontImportHint => '支援本機 .ttf / .otf 字體檔（如霞鶩文楷、思源宋體）';

  @override
  String readerFontImportedToast(String name) {
    return '已匯入並套用字體：$name';
  }

  @override
  String readerFontDeletedToast(String name) {
    return '已移除自訂字體：$name';
  }

  @override
  String get readerAutoReadEnableTitle => '啟用自動閱讀功能';

  @override
  String get readerAutoReadEnableSubtitle =>
      '預設關閉；主動開啟後才會顯示自動閱讀按鈕與速度設定，進入書籍時不會自動啟動。';

  @override
  String get readerScriptModeLabel => '正文繁簡轉換（不改動原書檔）';

  @override
  String get readerScriptOriginal => '原文';

  @override
  String get readerScriptTraditional => '轉繁體';

  @override
  String get readerScriptSimplified => '轉簡體';

  @override
  String get readerTextAlignLabel => '文字對齊';

  @override
  String get readerTextAlignStart => '靠左對齊';

  @override
  String get readerTextAlignJustify => '兩端對齊';

  @override
  String get readerParagraphSpacingLabel => '段落間距';

  @override
  String readerChapterRemainingMinutes(int minutes) {
    return '本章約 $minutes 分鐘';
  }

  @override
  String get readerChapterRemainingLessThanOne => '本章 < 1 分鐘';

  @override
  String get readerTocSortAscendingTooltip => '切換為倒序目錄';

  @override
  String get readerTocSortDescendingTooltip => '切換為正序目錄';

  @override
  String get libraryPinBookAction => '置頂書籍';

  @override
  String get libraryUnpinBookAction => '取消置頂';

  @override
  String get libraryPinnedBadge => '已置頂';

  @override
  String get libraryBookMoreTooltip => '更多操作';

  @override
  String libraryStatsGoalHint(int minutes) {
    return '目標 $minutes 分鐘';
  }

  @override
  String get readingStatsSheetTitle => '閱讀統計與每日目標';

  @override
  String get readingStatsTodayLabel => '今日閱讀';

  @override
  String get readingStatsStreakLabel => '連續閱讀';

  @override
  String get readingStatsTotalLabel => '累計時長';

  @override
  String get readingStatsLast7DaysTitle => '近 7 日閱讀紀錄';

  @override
  String get readingStatsDailyGoalTitle => '每日閱讀目標';

  @override
  String readingStatsGoalMinutesOption(int minutes) {
    return '$minutes 分鐘';
  }

  @override
  String readingStatsMinutesValue(int minutes) {
    return '$minutes 分鐘';
  }

  @override
  String readingStatsDaysValue(int days) {
    return '$days 天';
  }

  @override
  String readingStatsGoalProgressLabel(int today, int goal) {
    return '今日進度 $today / $goal 分鐘';
  }

  @override
  String get bookDetailStartListeningButton => '開始聽書';

  @override
  String bookDetailContinueListeningButton(String chapter) {
    return '繼續聽書（$chapter）';
  }

  @override
  String get readerListenTooltip => '聽書朗讀';

  @override
  String readerAudioPlayingBanner(String speaker) {
    return '朗讀中 · $speaker';
  }

  @override
  String readerAudioPausedBanner(String speaker) {
    return '已暫停 · $speaker';
  }

  @override
  String get readerAudioStopTooltip => '結束聽書';

  @override
  String get audioStageSubtitleIdle => '隨時從書籍章節開啟沉浸式多角色有聲書';

  @override
  String get audioStageCurrentBookLabel => '正在聆聽';

  @override
  String get audioStageTranscriptTitle => '同步字幕與段落（點擊跳轉）';

  @override
  String get audioStageBookshelfQuickStart => '選擇書架書籍開始聽書';

  @override
  String get audioStageEmptyBookshelf => '書架目前為空，先匯入或搜尋小說後即可一鍵聽書。';

  @override
  String get audioStagePreviousSegment => '上一句';

  @override
  String get audioStageNextSegment => '下一句';

  @override
  String get audioStagePreviousChapter => '上一章';

  @override
  String get audioStageNextChapter => '下一章';

  @override
  String audioStageSpeedButton(String rate) {
    return '${rate}x';
  }

  @override
  String get audioStageSleepButton => '定時';

  @override
  String audioStageSleepRemaining(String time) {
    return '定時 $time';
  }

  @override
  String get audioStageCastButton => '音色與角色';

  @override
  String get audioStageEngineSettingsButton => '語音引擎';

  @override
  String get audioMiniPlayTooltip => '播放';

  @override
  String get audioMiniPauseTooltip => '暫停';

  @override
  String get audioMiniCloseTooltip => '關閉聽書';

  @override
  String get audioVoiceCastSheetTitle => '音色配置與多角色旁白';

  @override
  String get audioNarrationModeLabel => '配音模式';

  @override
  String get audioNarrationModeSingle => '單一旁白';

  @override
  String get audioNarrationModeMultiRule => '雙聲對話（0 消耗）';

  @override
  String get audioNarrationModeMultiAi => 'AI 角色辨識';

  @override
  String get audioNarrationModeSingleDesc => '全章節使用同一位沉穩旁白音色朗讀，流暢穩定。';

  @override
  String get audioNarrationModeMultiRuleDesc =>
      '自動區分正文旁白與引號對白，無須消耗任何 AI Token。';

  @override
  String get audioNarrationModeMultiAiDesc =>
      '搭配已設定的 AI 模型分析本章角色，為不同角色自動分配專屬音色。';

  @override
  String get audioCastNarratorLabel => '旁白音色';

  @override
  String get audioCastDialogueDefaultLabel => '預設對白音色';

  @override
  String audioCastCharactersHeader(int count) {
    return '本書角色聲線（$count）';
  }

  @override
  String get audioCastAiAnalyzeButton => 'AI 辨識本章角色';

  @override
  String get audioCastAiAnalyzing => '正在辨識對話角色…';

  @override
  String get audioCastPreviewTooltip => '試聽音色';

  @override
  String audioCastSelectPresetTitle(String roleName) {
    return '為「$roleName」選擇音色';
  }

  @override
  String get audioSpeedSheetTitle => '朗讀倍速';

  @override
  String get audioSleepSheetTitle => '睡眠定時關閉';

  @override
  String get audioSleepOff => '不開啟定時';

  @override
  String audioSleepMinutes(int minutes) {
    return '$minutes 分鐘後停止';
  }

  @override
  String get audioSleepEndOfChapter => '播完本章後停止';

  @override
  String get audioSleepEndOfTwoChapters => '播完兩章後停止';

  @override
  String get settingsCatAudioTitle => '聽書與語音引擎';

  @override
  String settingsCatAudioSubtitleSystem(String rate) {
    return '系統原生 Siri 語音 · ${rate}x';
  }

  @override
  String settingsCatAudioSubtitleKokoro(String rate) {
    return '離線 AI 多音色（Kokoro）· ${rate}x';
  }

  @override
  String settingsCatAudioSubtitleCloud(String rate) {
    return '雲端 BYOK 語音 · ${rate}x';
  }

  @override
  String get audioSettingsTitle => '聽書與語音引擎';

  @override
  String get audioEngineSectionTitle => '選擇語音合成引擎';

  @override
  String get audioEngineIosSystemTitle => '內建雙語離線引擎（普通話／廣東話·免下載）';

  @override
  String get audioEngineIosSystemDesc =>
      '普通話採用 App 內置獨立離線神經網路模型，廣東話支援內建語音與離線包，完全不受 iOS 系統語言影響。';

  @override
  String get audioEngineLocalKokoroTitle => '進階離線 AI 語音包（普通話多角色／廣東話）';

  @override
  String get audioEngineLocalKokoroDesc =>
      '可額外下載普通話 Kokoro（8 聲線·約 140 MB）及廣東話 VITS（約 103 MB）語音包，完全離線合成。';

  @override
  String get audioEngineCloudByokTitle => '雲端自訂 TTS API（BYOK）';

  @override
  String get audioEngineCloudByokDesc =>
      '連接您的 OpenAI Audio、SiliconFlow CosyVoice2 或相容 /audio/speech HTTPS 服務。';

  @override
  String get audioKokoroCardTitle => '離線雙語 AI 語音包（普通話 Kokoro ／ 廣東話 VITS）';

  @override
  String audioKokoroStatusInstalled(String mb) {
    return '已就緒（約 $mb MB）';
  }

  @override
  String get audioKokoroStatusNotInstalled => '普通話包（Kokoro v1.1）尚未下載（約 140 MB）';

  @override
  String audioKokoroStatusDownloading(int percent) {
    return '正在下載語音包… $percent%';
  }

  @override
  String get audioKokoroStatusExtracting => '正在於背景解壓模型檔案…';

  @override
  String get audioKokoroDownloadButton => '下載並安裝語音包';

  @override
  String get audioKokoroCancelButton => '取消下載';

  @override
  String get audioKokoroDeleteButton => '移除離線語音包';

  @override
  String get audioSystemVoiceSectionTitle => '雙語聲線選擇（內建普通話／廣東話）';

  @override
  String get audioSystemVoiceAuto => '自動依所選語言匹配內建聲線（推薦）';

  @override
  String get audioSystemVoiceHint =>
      'App 已內置獨立普通話模型及廣東話聲線，不依賴 iOS 系統語言設定，選擇後即時生效。';

  @override
  String get audioCloudSectionTitle => '雲端 BYOK 語音設定';

  @override
  String get audioCloudPresetLabel => '快速套用服務商';

  @override
  String get audioCloudBaseUrlLabel => 'API Base URL（僅限 HTTPS）';

  @override
  String get audioCloudModelLabel => 'TTS 模型名稱';

  @override
  String get audioCloudApiKeyLabel => 'TTS API Key（加密儲存在系統鑰匙圈）';

  @override
  String get audioCloudSaveAndTestButton => '儲存設定並試聽測試';

  @override
  String get audioCloudSavedToast => '已儲存雲端語音設定';

  @override
  String get audioCacheSectionTitle => '音訊快取管理（上限 300 MB）';

  @override
  String audioCacheCurrentUsage(String mb) {
    return '目前已用空間：$mb MB';
  }

  @override
  String get audioCacheClearButton => '清除所有音訊快取';

  @override
  String get audioCacheClearedToast => '已清除離線音訊快取';

  @override
  String get audioLanguageSectionTitle => '朗讀語言（內置普通話／廣東話）';

  @override
  String get audioLanguageMandarin => '普通話';

  @override
  String get audioLanguageCantonese => '廣東話';

  @override
  String get audioLanguageCantoneseKokoroHint =>
      '尚未下載離線廣東話 AI 語音包，目前暫以內建廣東話引擎朗讀；可於下方下載約 103 MB 廣東話離線模型。';

  @override
  String get audioLanguageHintSystem =>
      '普通話使用 App 內置獨立離線 AI 模型，廣東話支援內建語音與離線包，完全獨立於手機 iOS 系統語言。';

  @override
  String get audioCantonesePackTitle => '廣東話 AI 語音包（VITS Xiaomai）';

  @override
  String get audioCantonesePackNotInstalled =>
      '廣東話包（VITS Xiaomai）尚未下載（約 103 MB）';

  @override
  String get audioMandarinPackTitle => '普通話 AI 語音包（Kokoro v1.1）';

  @override
  String get audioDramaSectionTitle => '朗讀演繹風格';

  @override
  String get audioDramaModeTitle => '廣播劇風（抑揚頓挫）';

  @override
  String get audioDramaModeSubtitle => '依對白情緒與角色自動調整語調起伏、語速與句段停頓；關閉則恢復平穩朗讀。';

  @override
  String get audioDramaKokoroHintTitle => '想要更自然的角色聲線？';

  @override
  String get audioDramaKokoroHintDesc =>
      '下載 Kokoro 多角色語音包（約 140 MB），即可享有 8 種獨立聲線與更細膩的廣播劇語調。';

  @override
  String get audioDramaKokoroDownloadAction => '立即下載 Kokoro';
}

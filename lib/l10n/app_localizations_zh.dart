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
      '可選接入您的遠端 HTTPS AI API Key 整理章節標題（不碰正文、傳送前必經明確同意）；底層亦已預留多角色有聲聽書架構。';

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
      '可透過公版書目錄搜尋經典文學，或匯入您擁有閱讀權利的本地 EPUB / TXT 檔案。';

  @override
  String libraryBookMeta(String author, int chapters, int words) {
    return '$author · $chapters 章 · 約 $words 字';
  }

  @override
  String libraryReadPercent(int percent) {
    return '已讀 $percent%';
  }

  @override
  String get discoverTabCatalog => '公版書目錄';

  @override
  String get discoverTabLocal => '匯入本地檔案';

  @override
  String get discoverSearchHint => '搜尋書名或作者（例如：三國、紅樓夢、Austen）';

  @override
  String get discoverSearchButton => '搜尋';

  @override
  String get discoverFilterChinese => '中文優先';

  @override
  String get discoverFilterAllLanguages => '全部語言';

  @override
  String get discoverRegionDisclaimer =>
      '法域提示：目前公版目錄依美國版權法（Project Gutenberg）判定；若您位於其他地區，請自行確認當地版權法規。';

  @override
  String get discoverEmptyPrompt => '輸入關鍵字搜尋合法公版經典，或直接點「搜尋」瀏覽熱門中文公版書。';

  @override
  String get discoverLoadMore => '載入更多結果';

  @override
  String get discoverLoadingMore => '載入中…';

  @override
  String get discoverImportAction => '匯入';

  @override
  String get discoverRestrictedAction => '受限';

  @override
  String get discoverUnverifiedSuffix => '（未確認公版，僅供參考）';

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
  String get discoverFileTooLarge => '所選檔案超過 50 MB 安全上限，已中止載入以保護裝置記憶體。';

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
      '僅預留遠端 HTTPS API Key 接入，不連線本地網路模型；傳送任何章節片段前皆須經您明確同意。';

  @override
  String get settingsAiEnableSwitch => '啟用 BYOK AI 章節標題建議';

  @override
  String get settingsAiBaseUrlLabel => '遠端 HTTPS API Base URL';

  @override
  String get settingsAiModelLabel => '模型名稱';

  @override
  String get settingsAiKeySavedLabel => 'API Key（已安全儲存，輸入新值可覆蓋）';

  @override
  String get settingsAiKeyInputLabel => '輸入您的 API Key';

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
      '外部請求揭露：\n1. 搜尋公版書時，會將搜尋關鍵字傳送至對應公版書目錄（預設 gutendex.com）。\n2. 僅當您手動啟用並點擊 AI 章節標題功能、且明確同意目標主機後，才會傳送前 24 章開頭片段至您指定的遠端 HTTPS 服務。\n3. 公版書狀態依來源法域（美國法）判定，請依您所在地之版權法規使用。';

  @override
  String get settingsPrivacyPolicyButton => '檢視隱私權政策';

  @override
  String get settingsOpenSourceLicensesButton => '檢視開源授權條款';

  @override
  String bookCount(int count) {
    return '共 $count 本書';
  }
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
      '可选接入您的远程 HTTPS AI API Key 整理章节标题（不碰正文、发送前必经明确同意）；底层也已预留多角色有声听书架构。';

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
      '可通过公版书目录搜索经典文学，或导入您拥有阅读权利的本地 EPUB / TXT 文件。';

  @override
  String libraryBookMeta(String author, int chapters, int words) {
    return '$author · $chapters 章 · 约 $words 字';
  }

  @override
  String libraryReadPercent(int percent) {
    return '已读 $percent%';
  }

  @override
  String get discoverTabCatalog => '公版书目录';

  @override
  String get discoverTabLocal => '导入本地文件';

  @override
  String get discoverSearchHint => '搜索书名或作者（例如：三国、红楼梦、Austen）';

  @override
  String get discoverSearchButton => '搜索';

  @override
  String get discoverFilterChinese => '中文优先';

  @override
  String get discoverFilterAllLanguages => '全部语言';

  @override
  String get discoverRegionDisclaimer =>
      '法域提示：当前公版目录依美国版权法（Project Gutenberg）判定；若您位于其他地区，请自行确认当地版权法规。';

  @override
  String get discoverEmptyPrompt => '输入关键词搜索合法公版经典，或直接点击“搜索”浏览热门中文公版书。';

  @override
  String get discoverLoadMore => '加载更多结果';

  @override
  String get discoverLoadingMore => '加载中…';

  @override
  String get discoverImportAction => '导入';

  @override
  String get discoverRestrictedAction => '受限';

  @override
  String get discoverUnverifiedSuffix => '（未确认公版，仅供参考）';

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
  String get discoverFileTooLarge => '所选文件超过 50 MB 安全上限，已中止加载以保护设备内存。';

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
      '仅预留远程 HTTPS API Key 接入，不连接本地网络模型；发送任何章节片段前均须经您明确同意。';

  @override
  String get settingsAiEnableSwitch => '启用 BYOK AI 章节标题建议';

  @override
  String get settingsAiBaseUrlLabel => '远程 HTTPS API Base URL';

  @override
  String get settingsAiModelLabel => '模型名称';

  @override
  String get settingsAiKeySavedLabel => 'API Key（已安全存储，输入新值可覆盖）';

  @override
  String get settingsAiKeyInputLabel => '输入您的 API Key';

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
      '外部请求披露：\n1. 搜索公版书时，会将搜索关键词发送至对应公版书目录（默认 gutendex.com）。\n2. 仅当您手动启用并点击 AI 章节标题功能、且明确同意目标主机后，才会发送前 24 章开头片段至您指定的远程 HTTPS 服务。\n3. 公版书状态依来源法域（美国法）判定，请依您所在地的版权法规使用。';

  @override
  String get settingsPrivacyPolicyButton => '查看隐私权政策';

  @override
  String get settingsOpenSourceLicensesButton => '查看开源授权条款';

  @override
  String bookCount(int count) {
    return '共 $count 本书';
  }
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
      '可選接入您的遠端 HTTPS AI API Key 整理章節標題（不碰正文、傳送前必經明確同意）；底層亦已預留多角色有聲聽書架構。';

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
      '可透過公版書目錄搜尋經典文學，或匯入您擁有閱讀權利的本地 EPUB / TXT 檔案。';

  @override
  String libraryBookMeta(String author, int chapters, int words) {
    return '$author · $chapters 章 · 約 $words 字';
  }

  @override
  String libraryReadPercent(int percent) {
    return '已讀 $percent%';
  }

  @override
  String get discoverTabCatalog => '公版書目錄';

  @override
  String get discoverTabLocal => '匯入本地檔案';

  @override
  String get discoverSearchHint => '搜尋書名或作者（例如：三國、紅樓夢、Austen）';

  @override
  String get discoverSearchButton => '搜尋';

  @override
  String get discoverFilterChinese => '中文優先';

  @override
  String get discoverFilterAllLanguages => '全部語言';

  @override
  String get discoverRegionDisclaimer =>
      '法域提示：目前公版目錄依美國版權法（Project Gutenberg）判定；若您位於其他地區，請自行確認當地版權法規。';

  @override
  String get discoverEmptyPrompt => '輸入關鍵字搜尋合法公版經典，或直接點「搜尋」瀏覽熱門中文公版書。';

  @override
  String get discoverLoadMore => '載入更多結果';

  @override
  String get discoverLoadingMore => '載入中…';

  @override
  String get discoverImportAction => '匯入';

  @override
  String get discoverRestrictedAction => '受限';

  @override
  String get discoverUnverifiedSuffix => '（未確認公版，僅供參考）';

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
  String get discoverFileTooLarge => '所選檔案超過 50 MB 安全上限，已中止載入以保護裝置記憶體。';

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
      '僅預留遠端 HTTPS API Key 接入，不連線本地網路模型；傳送任何章節片段前皆須經您明確同意。';

  @override
  String get settingsAiEnableSwitch => '啟用 BYOK AI 章節標題建議';

  @override
  String get settingsAiBaseUrlLabel => '遠端 HTTPS API Base URL';

  @override
  String get settingsAiModelLabel => '模型名稱';

  @override
  String get settingsAiKeySavedLabel => 'API Key（已安全儲存，輸入新值可覆蓋）';

  @override
  String get settingsAiKeyInputLabel => '輸入您的 API Key';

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
      '外部請求揭露：\n1. 搜尋公版書時，會將搜尋關鍵字傳送至對應公版書目錄（預設 gutendex.com）。\n2. 僅當您手動啟用並點擊 AI 章節標題功能、且明確同意目標主機後，才會傳送前 24 章開頭片段至您指定的遠端 HTTPS 服務。\n3. 公版書狀態依來源法域（美國法）判定，請依您所在地之版權法規使用。';

  @override
  String get settingsPrivacyPolicyButton => '檢視隱私權政策';

  @override
  String get settingsOpenSourceLicensesButton => '檢視開源授權條款';

  @override
  String bookCount(int count) {
    return '共 $count 本書';
  }
}

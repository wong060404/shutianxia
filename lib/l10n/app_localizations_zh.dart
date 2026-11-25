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
  String get libraryEmptyTitle => '書架還是空的';

  @override
  String get libraryEmptySubtitle =>
      '可透過公版書目錄搜尋經典文學，或匯入您擁有閱讀權利的本地 EPUB / TXT 檔案。';

  @override
  String get discoverPlaceholderTitle => '合法公版書目錄（建置中）';

  @override
  String get discoverPlaceholderSubtitle =>
      '支援可擴充書源架構；公版狀態依來源法域判定，請確認符合您所在地之版權法規。';

  @override
  String get audioReservedTitle => '多角色 AI 聽書（架構已預留）';

  @override
  String get audioReservedSubtitle =>
      '底層已預留多角色音色（VoiceRole）、原文偏移同步（DialogueSpan）與獨立音訊快取，後續版本將支援類似有聲劇的多角色朗讀。';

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
  String get settingsAiSection => 'AI 擴充功能（BYOK 遠端 API）';

  @override
  String get settingsAiNotice =>
      '僅預留遠端 HTTPS API Key 接入，不連線本地網路模型；傳送任何章節片段前皆須經您明確同意。';

  @override
  String get settingsLegalSection => '隱私與法務資訊';

  @override
  String get settingsLegalNotice =>
      '本應用不內建任何書籍、無自家後端伺服器、無追蹤分析。所有書籍與閱讀進度均儲存在您的裝置上。';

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
  String get libraryEmptyTitle => '书架还是空的';

  @override
  String get libraryEmptySubtitle =>
      '可通过公版书目录搜索经典文学，或导入您拥有阅读权利的本地 EPUB / TXT 文件。';

  @override
  String get discoverPlaceholderTitle => '合法公版书目录（建设中）';

  @override
  String get discoverPlaceholderSubtitle =>
      '支持可扩展书源架构；公版状态依来源法域判定，请确认符合您所在地的版权法规。';

  @override
  String get audioReservedTitle => '多角色 AI 听书（架构已预留）';

  @override
  String get audioReservedSubtitle =>
      '底层已预留多角色音色（VoiceRole）、原文偏移同步（DialogueSpan）与独立音频缓存，后续版本将支持类似有声剧的多角色朗读。';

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
  String get settingsAiSection => 'AI 扩展功能（BYOK 远程 API）';

  @override
  String get settingsAiNotice =>
      '仅预留远程 HTTPS API Key 接入，不连接本地网络模型；发送任何章节片段前均须经您明确同意。';

  @override
  String get settingsLegalSection => '隐私与法务信息';

  @override
  String get settingsLegalNotice =>
      '本应用不内置任何书籍、无自家后端服务器、无追踪分析。所有书籍与阅读进度均存储在您的设备上。';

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
  String get libraryEmptyTitle => '書架還是空的';

  @override
  String get libraryEmptySubtitle =>
      '可透過公版書目錄搜尋經典文學，或匯入您擁有閱讀權利的本地 EPUB / TXT 檔案。';

  @override
  String get discoverPlaceholderTitle => '合法公版書目錄（建置中）';

  @override
  String get discoverPlaceholderSubtitle =>
      '支援可擴充書源架構；公版狀態依來源法域判定，請確認符合您所在地之版權法規。';

  @override
  String get audioReservedTitle => '多角色 AI 聽書（架構已預留）';

  @override
  String get audioReservedSubtitle =>
      '底層已預留多角色音色（VoiceRole）、原文偏移同步（DialogueSpan）與獨立音訊快取，後續版本將支援類似有聲劇的多角色朗讀。';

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
  String get settingsAiSection => 'AI 擴充功能（BYOK 遠端 API）';

  @override
  String get settingsAiNotice =>
      '僅預留遠端 HTTPS API Key 接入，不連線本地網路模型；傳送任何章節片段前皆須經您明確同意。';

  @override
  String get settingsLegalSection => '隱私與法務資訊';

  @override
  String get settingsLegalNotice =>
      '本應用不內建任何書籍、無自家後端伺服器、無追蹤分析。所有書籍與閱讀進度均儲存在您的裝置上。';

  @override
  String bookCount(int count) {
    return '共 $count 本書';
  }
}

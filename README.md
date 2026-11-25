# 書天下（ShuTianXia）

本地優先（Local-First）、零追蹤、支援繁體／簡體中文即時切換的現代閱讀器（iOS 優先，架構完整預留 Android 與多角色 AI 聽書能力）。

## 核心原則

- **不內建任何書籍**：僅支援合法公版書目錄與使用者自帶並聲明權利之本地 EPUB / TXT / BookPack。
- **純 Dart Domain 層**：`lib/domain/` 零 Flutter / IO / HTTP 依賴，核心授權閘門、章節化、分頁與多角色聽書模型皆可高速純 Dart 測試。
- **iOS 商店合規優先**：內建 `PrivacyInfo.xcprivacy`、iOS `isExcludedFromBackup` MethodChannel、繁簡本地化 App 名稱（書天下 / 书天下），不開啟未使用的本地網路或背景音訊權限。
- **遠端 BYOK AI（不含本地 LLM）**：AI 僅做可選的標題抽取（不碰正文），強制 HTTPS 與首次外傳明確同意。
- **多角色聽書架構預留**：底層資料模型與服務介面已預留 `VoiceRole`、`DialogueSpan`（綁定原文 `charOffset` 實現聽讀同步）、`AudiobookCast`、`VoiceScriptAnalyzer` 與 `MultiRoleTtsEngine`。

## 開發與驗證

```bash
flutter pub get
flutter gen-l10n
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

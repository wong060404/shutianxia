# 書天下（ShuTianXia）開發指南（Development Guideline）

> 版本：`0.2.0`（iOS 優先上架就緒版） · 日期：2026-11-25
>
> 產品範圍：繁體／簡體中文雙語即時切換、港澳台／星馬／海外華語區優先合規、iOS 優先（完整保留 Android 架構）、遠端 BYOK API Key（不含本地 LLM）、預留多角色 AI 聽書架構（詳見 [`AUDIOBOOK_ARCHITECTURE.md`](AUDIOBOOK_ARCHITECTURE.md)）。
>
> 定位：這份文件定義「**這個 App 的產品邊界、合規紅線、技術架構、上架前必做清單，以及如何驗證沒壞**」。

---

## 目錄

1. [一頁摘要與 v0.2 核心升級](#1-一頁摘要與-v02-核心升級)
2. [產品邊界](#2-產品邊界)
3. [不可妥協的架構與合規不變量](#3-不可妥協的架構與合規不變量)
4. [法務、版權與授權模型](#4-法務版權與授權模型)
5. [技術棧](#5-技術棧)
6. [分層架構與目錄](#6-分層架構與目錄)
7. [啟動流程與狀態管理（Multi-Notifier）](#7-啟動流程與狀態管理multi-notifier)
8. [Domain Model 與 Schema 版本控制](#8-domain-model-與-schema-版本控制)
9. [內容獲取八站流水線（Isolate 與安全防禦）](#9-內容獲取八站流水線isolate-與安全防禦)
10. [本地持久化與儲存分區策略](#10-本地持久化與儲存分區策略)
11. [BookPack 格式（匯出與匯入閉環）](#11-bookpack-格式匯出與匯入閉環)
12. [閱讀器、分頁與無障礙](#12-閱讀器分頁與無障礙)
13. [UI 結構與導航](#13-ui-結構與導航)
14. [國際化](#14-國際化)
15. [主題與閱讀排版](#15-主題與閱讀排版)
16. [平台設定：Android / iOS](#16-平台設定android--ios)
17. [開發流程](#17-開發流程)
18. [測試策略](#18-測試策略)
19. [應用商店合規與上架檢查清單（App Store / Google Play）](#19-應用商店合規與上架檢查清單app-store--google-play)
20. [建置與發佈](#20-建置與發佈)
21. [安全與隱私](#21-安全與隱私)
22. [錯誤處理](#22-錯誤處理)
23. [編碼規範](#23-編碼規範)
24. [擴展手冊](#24-擴展手冊)
25. [疑難排解](#25-疑難排解)
26. [里程碑與路線圖](#26-里程碑與路線圖)
27. [Definition of Done](#27-definition-of-done)
28. [附錄 A：檔案與 API 索引](#28-附錄-a檔案與-api-索引)
29. [附錄 B：關鍵架構決策（ADR）](#29-附錄-b關鍵架構決策adr)
30. [附錄 C：名詞表](#30-附錄-c名詞表)

---

## 1. 一頁摘要與 v0.2 核心升級

**WeaveBook 是一個不內建任何書、純本地優先（Local-First）的現代閱讀器。** 它從合法來源取得全文（Project Gutenberg 公版書，或使用者自帶且聲明有權使用的 EPUB/TXT），轉成 App 內部統一的 `Book`，提供分頁閱讀、字元級進度保存、主題/字體設定、可選的 BYOK AI 章節標題建議，以及可攜式 BookPack 匯出與匯入。

它**不是**書城、不是盜版聚合器、不是全網爬蟲、不是 AI 寫書工具。

### Golden path

```text
使用者輸入書名 / 選擇本地檔案
  → CatalogClient（預設 Gutendex）搜尋公版書 / 讀取本地檔案
  → License Gate（A 需驗 copyright == false；B 需先完成 Attestation）
  → 下載 EPUB / TXT（含大小上限、Zip Bomb / Zip-Slip 防護）
  → Isolate 背景解析 + 淨化 + 決定性章節化 + 重複偵測
  → （可選）AI 建議章節標題：先過明確外傳同意（Consent Gate）→ 只寫入標題並保留 originalTitle
  → BookFactory 驗證
  → 原子寫入本地分區儲存（區分 iCloud 備份與排除備份）
  → 閱讀器分頁 + charOffset 進度（Debounce + 生命週期 Flush）
  → 可選匯出 / 匯入 BookPack（遵守 PG 商標與授權條款）
```

### v0.2 相較 v0.1 的關鍵架構與合規強化

| 面向 | v0.1 痛點 / 風險 | v0.2 強化設計 |
|---|---|---|
| **法務：PG 商標與版權** | 移除 PG 宣告卻在匯出包標記 `Project Gutenberg`；未檢 `copyright` 欄位；未提示地域差異 | 匯出強制附帶 `license.xhtml` 或走去商標模式；`LicenseGate` 檢查 `copyright == false`；UI 明確標註美國公版法域提示 |
| **商店合規：AI 與隱私** | 宣稱純本地但有外部請求；缺第三方 AI 資料外傳同意；缺 iOS Privacy Manifest | 新增 §19 上架合規專章；實作 AI 首次外傳 Consent Dialog；補齊 `PrivacyInfo.xcprivacy` 與 Privacy Policy 規範；禁止 BYOK 導外付費連結 |
| **iOS 儲存合規** | 誤認 `Documents/` 不進 iCloud，公版書與暫存包違反 Apple 備份規範 | 明確區分使用者自帶書（`Documents/`）、可重下公版書（標記 `isExcludedFromBackup`）與暫存匯出包（`Caches/packs/`） |
| **純 Dart Domain 邊界** | `pagination.dart` 放 Domain 卻 import Flutter `TextPainter` | 將 `TextPainter` 分頁實作移出 Domain 至 Reader 層，或抽離 `TextMeasurer` 介面 |
| **狀態管理與效能** | 單一 `AppState` 導致翻頁全 App 重繪、`busy/error` 互相覆蓋 | 拆分為 4 個專注 `ChangeNotifier`（Settings / Library / Search / ReaderSession）並搭配 `context.select` |
| **資料持久與安全** | `delete` + `rename` 非真正原子寫入；共用 `.tmp` 有競態；缺 `schemaVersion` | POSIX 直接 `rename` 覆蓋 + 唯一 `.tmp` + 串行寫入鎖 + `progress` debounce + 全檔案加 `schemaVersion: 1` |
| **主執行緒與惡意檔案** | 解析與壓縮在主 Isolate 易卡頓/ANR；無檔案上限與 Zip Bomb 防護；缺 Big5/BOM | 解析、切章、壓縮與大 JSON 改走 `Isolate.run`；補齊大小/壓縮比/路徑防護與 Big5/UTF-16 編碼支援 |
| **功能閉環** | BookPack 只能匯出不能匯入；AI 改標題無法還原且未做輸出清洗 | 補齊 BookPack 匯入規格；`Chapter` 保留 `originalTitle` 支援一鍵還原；強制非本機 AI 走 HTTPS 並清洗輸出 |

---

## 2. 產品邊界

### 2.1 這個 App 解決什麼

| 使用者問題 | WeaveBook 的回答 |
|---|---|
| 我想在手機上讀公版書，但不想被書城綁定 | 透過公版書目錄（預設 Project Gutenberg）匯入本地書庫 |
| 我已經有 EPUB/TXT，但閱讀器很雜、廣告多 | 本地匯入（支援 UTF-8 / UTF-16 / GBK / Big5）+ 乾淨的分頁閱讀器 |
| 我不想把書上傳到開發者的雲端或被追蹤 | 無自家後端、無帳號、無 telemetry，書與進度只存在裝置上 |
| 我想用 AI 整理章節標題，但不想讓 AI 改寫我的書 | BYOK AI 只回傳章節標題，正文逐字保留，且可一鍵還原原標題 |
| 我想把書帶到別的裝置 | 匯出並可在另一台 WeaveBook 匯入 BookPack |

### 2.2 v1 上架版功能清單

| 功能 | 狀態目標 | 入口 |
|---|---|---|
| 三頁 onboarding（含隱私與合法來源說明） | v1 必備 | `OnboardingScreen` |
| 書庫（空狀態、進度、排序、重複偵測） | v1 必備 | `LibraryScreen` |
| Project Gutenberg 搜尋 / 分頁 / 匯入 | v1 必備 | `AddBookScreen` → `SearchController` |
| 本地 EPUB / TXT 匯入（多編碼 + 安全檢查） | v1 必備 | `AddBookScreen` → `LibraryController` |
| 使用者權利聲明（Attestation + 時間戳） | v1 必備 | `AddBookScreen` dialog |
| 決定性章節化（Isolate 執行） | v1 必備 | `Chapterizer` |
| 可選 AI 章節標題（BYOK + Consent Gate + 一鍵還原） | v1 必備（可開關） | `BookDetailScreen` AI card |
| 分頁閱讀器 / TOC / 章節切換 / 無障礙縮放 | v1 必備 | `ReaderScreen` |
| 閱讀進度（`charOffset` + debounce + flush） | v1 必備 | `ProgressStore` |
| 閱讀主題 / 字體 / 字級 / 行高 | v1 必備 | `ReaderSettingsSheet` |
| BookPack 匯出與匯入（含 PG 授權合規與校驗） | v1 必備 | `BookDetailScreen` / `AddBookScreen` |
| 三語（`en` / `zh-Hans` / `zh-Hant`） | v1 必備 | ARB + `AppLocalizations` |
| 法律資訊、隱私權政策連結、開源授權頁 | v1 必備 | `SettingsScreen` |
| 刪除書籍與本地檔案（含快取清理） | v1 必備 | `LibraryController.deleteBook` |

### 2.3 明確不做（v1 前不要加）

- ❌ 任意 URL 抓取、全網爬書、搜尋引擎全文聚合
- ❌ 繞付費牆、破解 DRM、抓取登入後內容
- ❌ 在 App 內托管或分發全書內容
- ❌ 用 AI 生成、改寫、續寫、翻譯全書
- ❌ 在 App 內放置導向外部付費訂閱或購買 AI 額度的連結（避免觸犯商店 IAP 規則）
- ❌ PDF / OCR / 漫畫 / 有聲書
- ❌ 帳號、雲端同步、跨裝置書庫
- ❌ 付費、訂閱、廣告
- ❌ TTS、直排、fixed-layout EPUB

> 這些不是「以後有空再說」的清單，而是**變更與合規範圍控制**。任何一項要進來，先開設計與法務評估，不要直接寫 code。

---

## 3. 不可妥協的架構與合規不變量

以下規則優先於任何功能需求。違反其中一條，code review 直接打回。

| # | 不變量 | 怎麼保證 |
|---|---|---|
| 1 | **App 不內建書** | repo 不提交書籍全文；`assets/` 只有圖示/字型/必要 UI 資源 |
| 2 | **沒有授權決定就不進全文** | 所有全文匯入（含 BookPack）必經 `LicenseGate`；`BookFactory` 二次驗證 `canImportFullText` |
| 3 | **授權閘門是 deterministic code** | `LicenseGate` 不呼叫 AI、不呼叫網路；AI 不能 override；Gutenberg 必驗 `copyright == false` |
| 4 | **AI 不改正文且須先獲同意** | `AiStructurer` 只回標題並清洗輸出；`Chapter.originalTitle` 保留原標題；首次發送前必經 Consent Gate |
| 5 | **無自家後端、無 telemetry** | 沒有自家 API、沒有 analytics / crash reporting；所有外部請求皆由使用者主動觸發並寫入隱私政策 |
| 6 | **BYOK 且強制傳輸安全** | AI key 只存在 secure storage；非本機位址強制 HTTPS；不進 repo、不進 log、不導外付費 |
| 7 | **遵守 PG 商標與授權條款** | 匯出含 PG 來源書籍時，必保留授權宣告頁或徹底移除 `Project Gutenberg` 商標字樣 |
| 8 | **Domain 純 Dart、重運算進 Isolate** | `lib/domain/**` 零 Flutter/IO/HTTP 依賴；解析、切章、壓縮、大 JSON 一律 `Isolate.run` |
| 9 | **真正原子寫入 + Schema 版本** | 唯一 `.tmp` + POSIX 直接 `rename` + 串行寫入鎖；所有 JSON 帶 `schemaVersion` |
| 10 | **單一 codebase、不 commit secrets** | 平台差異只放 platform/config；`.env*`、`*.p12`、`*.jks`、`key.properties`、`*.mobileprovision` 全部 ignore |

### 變更時的自問

1. 這個改動會讓 App 取得它本來不該取得的全文，或違反第三方商標/授權嗎？
2. 這個改動會讓未經同意的使用者資料流出裝置，或讓 AI 碰到正文嗎？
3. 這個改動破壞了 `lib/domain` 的純 Dart 邊界，或把重計算塞進主執行緒了嗎？
4. 這個改動破壞了舊版 `schemaVersion` 的 JSON 或 BookPack 相容性嗎？
5. 這個改動有對應測試、無障礙支援與三語 l10n 嗎？

---

## 4. 法務、版權與授權模型

### 4.1 A / B / C / D / X 分級模型

| Code | 來源 | 可匯入全文 | 可顯示 metadata | 產品行為 | 實作 |
|---|---|:---:|:---:|---|---|
| **A** | Project Gutenberg 公版書（**且 `copyright == false`**） | ✅ | ✅ | 搜尋、下載、閱讀、合規匯出 | `LicenseGate.gutenberg(book)` |
| **B** | 使用者自帶且完成權利聲明（EPUB / TXT / BookPack） | ✅ | ✅ | 匯入、閱讀、匯出 | `LicenseGate.localFile(attested: true)` |
| **C** | 官方試讀 / sample | ❌ | ✅ | 只能顯示 metadata / 試讀；**不可**當全書 | `LicenseGate.officialSample()` |
| **D** | 未知來源 / 未聲明權利 / `copyright != false` | ❌ | ✅ | 只顯示 metadata + 提示；不抓全文 | `LicenseGate.unknownUrl()` / `localFile(attested: false)` |
| **X** | 黑名單 / DRM 加密檔 / 政策封鎖 | ❌ | ❌ | 直接阻擋 | `LicenseGate.blocked()` |

### 4.2 四條法務硬規則

1. **`canImportFullText == false` 時，不得下載或解析全文。**
   - Gutenberg 匯入前必先驗證 `book.copyright == false` 並通過 `LicenseGate.gutenberg(book)`。
   - 本地檔案在使用者確認 Attestation（並記錄 `attestedAt` UTC 時間）之前，**不得讀取/解析正文**。
   - BookPack 匯入不得信任封包內的 `license` 欄位直接跳過閘門；匯入時一律視為使用者自帶檔案（需經 Attestation 成為 B 類，除非可驗證為合法公版且重新過閘）。
2. **AI 不能參與授權判斷。**
   - 嚴禁讓 AI 判斷某本書是否屬於公版或有無版權。
3. **公版地域差異揭露（US Public Domain ≠ 全球公版）。**
   - Project Gutenberg 依美國版權法判定公版狀態。不同國家/地區（如歐盟、英國、加拿大、台灣、日本）的版權保護期不同。
   - 搜尋畫面底部與書籍詳情頁的公版標記須提供說明：「*公版狀態依美國法律（Project Gutenberg）判定；若您位於其他地區，請自行確認當地版權法規。*」
4. **Project Gutenberg 商標與再分發合規。**
   - App 內顯示正文時可使用 `stripGutenbergBoilerplate` 隱藏 PG 頁首頁尾以利閱讀，但**必須保留原始授權聲明文字**（存於 `Book.licenseNotice`）。
   - 當使用者**匯出 BookPack**（可能分享給他人）時，提供兩種合規模式（預設方案 A）：
     - **保留來源與授權（預設）**：在 BookPack 中寫入 `OEBPS/license.xhtml` 包含完整 Project Gutenberg 授權條款，同時可保留 `"sourceName": "Project Gutenberg"`。
     - **去商標精簡版（可選）**：移除所有 `"Project Gutenberg"` 商標名稱與相關引用，`sourceName` 僅記為 `"Public Domain"`。

### 4.3 商店定位與宣傳紅線

- App Store / Google Play 商店標題、副標題、描述、截圖與關鍵字中：
  - ✅ 強調：個人 EPUB/TXT 閱讀器、純本地隱私保護、公版經典文學、結構化章節整理、BookPack 備份。
  - ❌ 禁止出現：「免費看所有小說」、「全網搜書」、「替代付費書城」、「破解」或展示受版權保護的暢銷書封面/標題。
- **Attestation 聲明定位**：使用者勾選「我確認擁有此檔案的合法閱讀權利」是明確的使用者確認機制，而非開發者規避責任的萬靈丹；產品不得提供任何引導盜版的入口或提示。

### 4.4 新增來源的檢查清單

- [ ] 來源條款明確允許全文下載、本地閱讀與（若支援）匯出再分發
- [ ] 不需要登入、繞付費牆、破解 DRM
- [ ] 有穩定的 API / 目錄索引與合規 `User-Agent` 策略，無單點斷線即癱瘓風險
- [ ] 明確檢查該來源的版權狀態欄位（不得假設整個目錄 100% 公版）
- [ ] 在 `LicenseGate` 新增 decision 並補齊 unit test
- [ ] 更新 UI license pill、地域免責提示與本文件

---

## 5. 技術棧

| 層 | 選擇 | 版本 / 備註 |
|---|---|---|
| Framework | Flutter stable | `3.50.1` |
| Language | Dart | `3.14.0`；`environment: sdk: ^3.14.0` |
| UI | Material 3 | `buildAppTheme` 自訂暖棕 seed |
| State | `provider` + `MultiProvider` | 4 個專注 `ChangeNotifier`（見 §7） |
| 背景運算 | Dart `Isolate.run` | EPUB/TXT 解析、切章、BookPack 壓縮/解壓、大 JSON |
| 本地資料 | JSON 檔案（含 `schemaVersion`）+ SharedPreferences | 無 SQLite；MVP 書量小 |
| HTTP | `http` | 抽象 `CatalogClient`（預設 Gutendex）+ OpenAI-compatible AI |
| 壓縮 | `archive` | BookPack / EPUB zip（含安全校驗包裝） |
| XML / HTML | `xml` / `html` | EPUB container/OPF、HTML→text |
| 路徑與備份控制 | `path_provider` / `path` + 輕量 MethodChannel（iOS `isExcludedFromBackup`） | 嚴格區分 `Documents` / `Application Support` / `Caches` |
| 設定 | `shared_preferences` | 非敏感偏好與 AI consent 記錄 |
| Secrets | `flutter_secure_storage` | iOS Keychain / Android EncryptedSharedPreferences |
| 檔案選擇 | `file_picker` | 13.4.1（支援 `.epub` / `.txt` / `.wbook.zip`） |
| 分享 | `share_plus` | 13.3.1 `SharePlus.instance.share` |
| 開啟連結 | `url_launcher` | 隱私權政策、開源授權、來源連結 |
| Hash / ID | `crypto` / `uuid` | SHA-256（`canonicalHash` / `contentHash`）、UUID v4 |
| 編碼 | `dart:convert` + `gbk_codec` + `big5`（或統一編碼偵測模組） | UTF-8（含 BOM）/ UTF-16 / GBK / Big5 |
| l10n | `flutter_localizations` + ARB | `en` / `zh-Hans` / `zh-Hant` |

### 5.1 為什麼不用 SQLite（以及何時切換）

- v1 預估單裝置書量在數十至數百本，`library.json` + 每本 `books/<id>.json` 足夠快且易於備份/除錯。
- 透過 Repository / Store 介面隔離持久化細節；當書庫超過 500 本或需要全文檢索（FTS）時，再以 `schemaVersion` 遷移至 SQLite（`drift` / `sqflite`），不需要現在提前引入複雜度。

### 5.2 版本升級規則

- 升級 `flutter_secure_storage` / `file_picker` / `share_plus` 的 major 版本前必讀 changelog，並檢查 iOS `PrivacyInfo.xcprivacy` 是否隨之更新。
- 升級 Flutter 後必跑：`flutter gen-l10n`、`flutter analyze`、`flutter test`、Android AAB/APK build、iOS CI build。
- 關於 Flutter 3.50 的 `package:flutter/material.dart` deprecation：暫時保留 `deprecated_member_use: ignore`（僅針對此 SDK 過渡期），每次升級 Flutter minor/major 時重新評估遷移至 `material_ui`。

---

## 6. 分層架構與目錄

### 6.1 五層架構

```text
┌─────────────────────────────────────────────────────┐
│ Presentation                                        │
│ lib/features/**, lib/app/**                         │
│ Widgets, screens, navigation, TextPainter 分頁器     │
└──────────────────────┬──────────────────────────────┘
                       │ context.select / context.read
┌──────────────────────▼──────────────────────────────┐
│ Application State (MultiProvider)                   │
│ lib/state/                                          │
│ SettingsController, LibraryController,              │
│ SearchController, ReaderSessionController           │
└──────────────────────┬──────────────────────────────┘
                       │ pure calls / interfaces
┌──────────────────────▼──────────────────────────────┐
│ Domain (100% 純 Dart)                               │
│ lib/domain/models/**, lib/domain/services/**        │
│ Book, LicenseGate, Chapterizer, BookFactory,        │
│ TextMeasurer(介面), CatalogClient(介面)              │
│ 嚴禁 import flutter / dart:io / http                │
└──────────────────────┬──────────────────────────────┘
                       │ implementations / Isolate.run
┌──────────────────────▼──────────────────────────────┐
│ Data                                                │
│ lib/data/local/**, parsers/**, remote/**, bookpack/ │
│ Atomic JSON stores, EPUB/TXT parsers, Gutendex, AI  │
└──────────────────────┬──────────────────────────────┘
                       │ plugins / platform channels
┌──────────────────────▼──────────────────────────────┐
│ Platform / External                                 │
│ path_provider, secure_storage, iOS backup channel,  │
│ file_picker, share_plus, Gutendex, AI provider      │
└─────────────────────────────────────────────────────┘
```

### 6.2 依賴方向（強制邊界）

- Presentation **只能**透過 State Controllers 取得資料與觸發動作，並持有與 Flutter 繪圖綁定的 `TextPainterPaginator`。
- Presentation **不得**直接呼叫 `http`、`File`、`GutendexClient`、`AiStructurer`。
- **Domain 必須 100% 純 Dart**：**不得** import `package:flutter/*`、`dart:io`、`http`。（`pagination` 的純資料結構 `PaginatedPage` 與演算法介面留 Domain，依賴 `TextPainter` 的實作放 `lib/features/reader/pagination/`）。
- Data 實作 Domain 定義的介面（如 `CatalogClient`）；Domain 不知道 Data 的存在。

### 6.3 目錄地圖

| 路徑 | 責任 |
|---|---|
| `lib/main.dart` | bootstrap、建立並注入 4 個 Controllers、`runApp` |
| `lib/app/app.dart` | `MaterialApp`、theme/locale、startup → onboarding → home |
| `lib/app/theme.dart` | Material 3 theme、reader palette、reader text style |
| `lib/app/widgets/` | 跨 feature 的 `BookCover` / `BookListTile` / `StateBanner` / `LicenseBadge` |
| `lib/core/` | 純工具：text normalization、HTML→text、encoding detection、URL safety、locale codes |
| `lib/domain/models/` | `Book` / `Chapter` / `BookSummary` / `ReadingProgress` / `AppSettings` / `CatalogBook` / `PaginatedPage` |
| `lib/domain/services/` | `LicenseGate` / `BookFactory` / `Chapterizer` / `CatalogClient`(介面) / `PaginationPlanner` |
| `lib/data/local/` | `StoragePaths` / `AtomicJsonFile` / `WriteQueue` / `SchemaMigrator` / `LibraryStore` / `ProgressStore` / `SettingsStore` / `IosBackupControl` |
| `lib/data/parsers/` | `SafeZipReader` / `EpubParser` / `TextFileParser`（皆支援 `Isolate.run`） |
| `lib/data/remote/` | `GutendexClient` / `AiStructurer` |
| `lib/data/bookpack/` | `BookPackExporter` / `BookPackImporter` |
| `lib/state/` | `SettingsController` / `LibraryController` / `SearchController` / `ReaderSessionController` |
| `lib/features/` | `onboarding` / `home` / `library` / `add` / `book` / `reader`（含 `text_painter_paginator.dart`）/ `settings` |
| `lib/l10n/` | ARB + generated localizations |
| `test/` | unit + store + parser security + widget + integration tests |
| `android/`, `ios/` | 平台配置、`PrivacyInfo.xcprivacy`、iOS backup exclude channel |

---

## 7. 啟動流程與狀態管理（Multi-Notifier）

### 7.1 為什麼拆分單一 `AppState`

v0.1 將所有狀態集中在單一 `AppState` (`ChangeNotifier`)，會造成兩個問題：
1. 閱讀器每次翻頁呼叫 `saveProgress` → `notifyListeners()`，會觸發書庫、詳情頁、導覽列等無關畫面全部 rebuild。
2. 單一 `_busy` / `_lastError` 容易在不同 tab（例如搜尋失敗與匯入狀態）之間互相覆蓋。

### 7.2 四個專注的 Controller（使用 `MultiProvider`）

| Controller | 持有狀態與責任 | 獨立錯誤 / 忙碌旗標 |
|---|---|---|
| `SettingsController` | `AppSettings`、語言、主題、閱讀排版、AI 設定、AI Consent 狀態、SecureStorage API Key 存取、Onboarding 狀態 | `isSaving`、`error` |
| `LibraryController` | `List<BookSummary>`、各書進度快取、`importCatalogBook`、`importLocalFile`、`importBookPack`、`exportBookPack`、`deleteBook`、重複書偵測 | `isImporting`、`isExporting`、`error`、`statusMessage` |
| `SearchController` | `List<CatalogBook>`、`query`、`hasMore`、`search()`、`loadMore()`、`clear()` | `isSearching`、`isLoadingMore`、`error` |
| `ReaderSessionController` | 當前開啟的 `Book`、`ReadingProgress`、進度 500ms debounce 與 flush、`applyAiChapterTitles()`、`restoreOriginalTitles()` | `isLoadingBook`、`isAiBusy`、`aiStatus`、`error` |

### 7.3 啟動流程（`main.dart`）

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = AppContainer.production();
  await container.initialize(); // 建目錄、跑 schema migration、載入 settings/library/progress
  runApp(
    MultiProvider(
      providers: container.providers,
      child: const WeaveBookApp(),
    ),
  );
}
```

**啟動時嚴格不做的事：**
- 不連網、不呼叫 AI、不自動下載書、不要求登入、不讀取所有書籍正文。
- 啟動失敗時，`_StartupScreen` 顯示明確錯誤與 Retry；不得卡在空白畫面。

### 7.4 狀態更新與 Widget 訂閱規則

- UI 層**優先使用 `context.select<Controller, T>(...)`**，僅訂閱該 widget 真正需要的欄位，禁止在頂層畫面無差別 `context.watch`。
- 每個 async 動作在 `finally` 確保忙碌旗標歸零；不要把 `BuildContext` 傳進任何 Controller。
- `AppContainer` 支援全依賴注入（`storageRoot`、`CatalogClient`、`FlutterSecureStorage`、`AiClient`），讓 unit / widget test 可在毫秒級完成且完全離線。

---

## 8. Domain Model 與 Schema 版本控制

### 8.1 枚舉

```dart
enum BookSource { gutenberg, localEpub, localTxt, bookPack }

enum LicenseClass {
  publicDomain,
  userOwned,
  officialSample,
  metadataOnly,
  blocked,
}
```

### 8.2 核心 Model 欄位（v0.2 補強）

| Model | 關鍵欄位 | v0.2 新增 / 說明 |
|---|---|---|
| `Chapter` | `id`、`title`、`originalTitle`、`content`、`characterCount`、`wordCount` | **新增 `originalTitle`**（可為 null；AI 改標題前自動備份，支援一鍵還原） |
| `Book` | `schemaVersion`、`id`、`title`、`author`、`language`、`description`、`source`、`sourceUrl`、`sourceKey`、`sourceName`、`license`、`licenseNotice`、`attestedAt`、`contentHash`、`importedAt`、`lastOpenedAt`、`chapters` | **新增 `schemaVersion`、`sourceKey`（去重用）、`licenseNotice`（PG 授權保留）、`attestedAt`（本地聲明時間）、`contentHash`（全文 SHA-256 去重）**；移除持久化 `packPath`（改由快取按需產生） |
| `BookSummary` | `id`、`title`、`author`、`language`、`source`、`sourceKey`、`contentHash`、`license`、`importedAt`、`lastOpenedAt`、`chapterCount`、`wordCount`、`progress` | 書庫輕量投影；**不含正文與 `licenseNotice`** |
| `ReadingProgress` | `bookId`、`chapterIndex`、`charOffset`、`percent`、`updatedAt` | 以字元 offset 記錄，不依賴頁碼 |
| `CatalogBook` | `externalId`、`title`、`authors`、`languages`、`copyright`、`epubUrl`、`textUrl`、`sourceUrl` | **強制保留 `bool? copyright`** 供 `LicenseGate` 檢查 |

### 8.3 不變量

- `Book.id` 由 `uuid.v4()` 產生；重複偵測使用 `sourceKey`（如 `gutenberg:1342`）或 `contentHash`，**不用 id 覆蓋既有書**，而是提示使用者選擇「開啟既有書」或「匯入為新副本」。
- `Book.fromJson` 拒絕 `chapters` 為空。
- 所有時間欄位皆以 UTC ISO-8601 儲存，顯示時再轉 local。
- `Book.sourceUrl` 只存公開來源頁面（如 `https://www.gutenberg.org/ebooks/1342`），不存暫時性下載 URL。

### 8.4 Schema 版本化 JSON 範例

所有本地持久化 JSON 檔案從 v1 起**強制包裹頂層 `schemaVersion`**（目前為 `1`）：

```json
{
  "schemaVersion": 1,
  "updatedAt": "2026-11-25T12:00:00.000Z",
  "books": [
    {
      "id": "0f4c2f6e-6a1f-4b6a-9d0e-5c3b2a1f9e77",
      "title": "Pride and Prejudice",
      "author": "Jane Austen",
      "source": "gutenberg",
      "sourceKey": "gutenberg:1342",
      "contentHash": "e3b0c442...",
      "license": "publicDomain",
      "chapterCount": 61,
      "wordCount": 122189,
      "progress": 0.15
    }
  ]
}
```

`SchemaMigrator` 規則：
- 若讀到舊版無 `schemaVersion`（來自 v0.1 測試檔），自動視為 `v0` 並無痛升級至 `v1`。
- 若讀到高於 App 支援版本的 `schemaVersion`，顯示明確提示（「資料由較新版本建立，請更新 App」），絕不靜默覆寫導致資料遺失。

---

## 9. 內容獲取八站流水線（Isolate 與安全防禦）

### 9.1 總表

| # | 站點 | 執行環境 | 輸入 → 輸出 | 主要元件 | 失敗與安全處理 |
|---|---|---|---|---|---|
| 1 | 輸入 | Main | 書名 / 檔案路徑 | UI | 空輸入不送出；檢查副檔名 |
| 2 | 搜尋 | Async IO | query → `List<CatalogBook>` | `CatalogClient` (`GutendexClient`) | 附合規 `User-Agent`；20s timeout + 可重試 |
| 3 | 授權閘門 | Main（純 Dart） | `CatalogBook` / `attested` → `LicenseDecision` | `LicenseGate` | 驗 `copyright == false` / `attested == true`；未過直接阻擋 |
| 4 | 抓取 / 讀檔 | Async IO | URL / File → bytes | `GutendexClient` / File | 60s timeout；**單檔上限 50MB**；串流累計大小超限即中止 |
| 5 | 淨化與切章 | **`Isolate.run`** | bytes → `ParsedBook` | `SafeZipReader` + Parsers + `Chapterizer` | Zip Bomb/Zip-Slip 防護；多編碼偵測；DRM 偵測；保留 PG 宣告文字 |
| 6 | 重複檢查 + 驗證 | Main（純 Dart） | `ParsedBook` + decision → `Book` | `LibraryController` + `BookFactory` | `sourceKey` / `contentHash` 提示去重；驗 license 與非空章節 |
| 7 | 持久化 | Async IO + Lock | `Book` → 磁碟分區儲存 | `LibraryStore` | 真正原子寫入 + iOS 備份旗標設定；失敗回滾記憶體狀態 |
| 8 | AI 標題（可選） | Async IO | 章節開頭 → 清洗後標題 | Consent Gate + `AiStructurer` | 先確認外傳同意；強制 HTTPS；保留 `originalTitle`；失敗不影響閱讀 |

### 9.2 公版書目錄 client（`CatalogClient` 與 `GutendexClient`）

- 將目錄查詢抽為 Domain 介面 `CatalogClient`，預設實作為 `GutendexClient`（`https://gutendex.com`）。
- **合規 Header**：所有請求帶上 `User-Agent: WeaveBook/<version> (Flutter; +https://weavebook.app)`。
- **版權安全閥**：解析 Gutendex 回傳時，保留 `copyright` 欄位；若 `copyright != false`，UI 顯示為「受限 / 僅供參考（D 類）」，不提供全文下載按鈕。
- **格式下載優先級**：`epubUrl` → `textUrl`；若 EPUB 解析失敗且 `textUrl` 存在，自動 fallback 抓 TXT。
- **容錯**：若 Gutendex 回傳 429 / 5xx / timeout，顯示友善錯誤與重試，且不阻塞本地匯入功能。

### 9.3 本地檔案匯入與惡意檔案防禦

- 支援副檔名：`.epub`、`.txt`、`.wbook.zip`（BookPack）。
- **先過 Attestation，再讀檔解析**：使用者點選確認後記錄 `attestedAt = DateTime.now().toUtc()`，之後才進入檔案讀取與 Isolate 解析。
- **安全上限（防 OOM / Zip Bomb / Zip-Slip）**：
  - 原始檔案大小上限：**50 MB**（超限明確提示，不載入記憶體）。
  - `SafeZipReader`（供 EPUB 與 BookPack 共用）：
    - 禁止檔名包含 `..`、絕對路徑（`/` 或 `\` 開頭）或控制字元（防 **Zip-Slip**）。
    - 單一 entry 解壓上限：**15 MB**；整包累計解壓上限：**150 MB**；entry 數量上限：**2,000**；壓縮比超過 **100:1** 且解壓後超過 10MB 視為 **Zip Bomb** 直接拒絕。
    - 偵測到 `META-INF/encryption.xml` 或 `META-INF/rights.xml` 標記 DRM 加密時，明確拋出 `DrmProtectedException`（歸為 X 類，絕不嘗試解密）。
- **TXT 多編碼支援（`lib/core/encoding.dart`）**：
  1. 檢查 BOM：UTF-8 BOM（剝除 `EF BB BF`）、UTF-16 LE / BE。
  2. 嘗試嚴格 UTF-8 解碼（`allowMalformed: false`）。
  3. 失敗時依字節分佈與使用者語系在 **Big5（繁中）** 與 **GBK（簡中）** 間偵測 fallback；若仍失敗才以 UTF-8 replacement 提示使用者編碼不受支援。

### 9.4 淨化與 PG 宣告保留

- `htmlToText`：跳過 `script`、`style`、`nav`；保留 `p`、`div`、`br`、`h1`–`h6`、`li` 段落邊界；解碼 HTML entity。
- `extractAndStripGutenbergBoilerplate(String text)`：
  - 改為回傳 `(cleanText, licenseNotice)` 雙值，**不要丟棄原始 PG 授權宣告**。
  - `cleanText` 用於切章與閱讀，`licenseNotice` 存入 `Book.licenseNotice` 供書本詳情查閱與 BookPack 合規匯出使用。

### 9.5 章節化（`Chapterizer`）

- 執行於 `Isolate.run`，不阻塞主執行緒。
- 支援中英文標題正則（`第X章/回/節/卷/篇/部`、`Chapter/Part/Book/Section X`、`Prologue/Epilogue/序章/前言/後記`）。
- 至少 2 個標題才切章；否則按段落約 6,000 字分段。第一個標題前內容歸 `Preface`。

### 9.6 AI 章節標題（可選、合規與防護）

**Contract：AI 只回標題，不碰正文，且未經明確同意不外傳任何文字。**

1. **Consent Gate（Apple 5.1.2(i) 強制合規）**：
   - 使用者點擊「Suggest chapter titles」前，若尚未對當前 `aiBaseUrl` 網域同意過資料外傳，必須跳出明確對話框：
     - 列出外傳範圍：「將傳送本書最多 24 章、每章開頭 500 字（不含整書全文）」
     - 列出接收對象：「將傳送至 `<host>`（由您自行設定之 API 服務）」
     - 提示使用者勿將不願提供給第三方 AI 的敏感私人文件送出。
   - 同意後將 `aiConsentedHost` 寫入設定；**若使用者更改 `aiBaseUrl` 網域，必須重新徵求同意**。
2. **傳輸安全校驗**：
   - 驗證 `aiBaseUrl`：除本機開發位址（`localhost`、`127.0.0.1`、`::1` 或區網私有 IP，且需跳出明文風險提示）外，**強制要求 `https://`**，拒絕公網明文 `http://` 以保護 API Key。
3. **批次與上限透明度**：
   - 每次請求最多送出 **24 章 × 每章前 500 字**。
   - 若書籍超過 24 章，UI 須清楚標示「將為第 1–24 章建議標題」（或提供「繼續處理下一批 25–48 章」按鈕），不讓使用者誤以為程式壞掉。
4. **輸出清洗（防 Prompt Injection）**：
   - 書籍正文屬於不受信任輸入。收到 AI 回傳的 `titles` 後：
     - 去除換行符與不可見控制字元。
     - 單一標題截斷上限 **120 字元**。
     - 若某項為空或格式異常，保留該章原標題。
5. **可還原性**：
   - 首次套用 AI 標題前，將原本 `chapter.title` 寫入 `chapter.originalTitle`（若尚未有值）。
   - `BookDetailScreen` 提供「還原原始章節標題」操作，一鍵復原。

---

## 10. 本地持久化與儲存分區策略

### 10.1 目錄結構與 iOS iCloud 備份合規（重要修正）

> **修正 v0.1 誤區**：iOS 的 `Documents/` 目錄**預設會進入系統 iCloud 裝置備份**。根據 Apple Data Storage Guidelines，可重新下載的公版書與可重新生成的匯出包不得佔用使用者 iCloud 備份空間。

| 資料類型 | Android 路徑 | iOS 路徑 | iOS iCloud 備份策略 |
|---|---|---|---|
| 書庫索引 `library.json` | `<appDocs>/weavebook/library.json` | `<Documents>/weavebook/library.json` | ✅ 納入備份（體積小） |
| 閱讀進度 `progress.json` | `<appDocs>/weavebook/progress.json` | `<Documents>/weavebook/progress.json` | ✅ 納入備份（體積小） |
| **使用者自帶本地書（B 類）** | `<appDocs>/weavebook/user_books/<uuid>.json` | `<Documents>/weavebook/user_books/<uuid>.json` | ✅ 納入備份（不可重新下載） |
| **公版下載書（A 類）** | `<appDocs>/weavebook/catalog_books/<uuid>.json` | `<AppSupport>/weavebook/catalog_books/<uuid>.json` | ❌ **標記 `isExcludedFromBackup = true`** |
| **BookPack 匯出暫存** | `<cache>/weavebook/packs/<uuid>.wbook.zip` | `<Caches>/weavebook/packs/<uuid>.wbook.zip` | ❌ 不進備份，系統可回收且 App 啟動時可清過期檔 |

* 若在 iOS 上還原備份後發現 `library.json` 記錄了某本 A 類公版書但本地檔已被排除備份，開啟時偵測到缺檔且有 `sourceKey` / `sourceUrl`，可提示使用者「一鍵重新下載公版書正文」並保留原閱讀進度！

### 10.2 Settings 與 Secrets

- 非敏感設定存於 `SharedPreferences`（前綴 `settings.`）：新增 `settings.aiConsentedHost`（String，空值代表尚未同意）。
- **API Key 絕不進 `SharedPreferences` / JSON / Log**：只存在 `flutter_secure_storage`，key 為 `ai.apiKey`。

### 10.3 真正的原子寫入與串行佇列（修正 v0.1 缺陷）

v0.1 的「先 `delete()` 再 `rename()`」在崩潰時會遺失檔案，且固定 `.tmp` 檔名在併發寫入時會互相覆蓋。v0.2 改為：

```dart
/// 每個目標檔案對應一條串行寫入佇列，避免同時寫入競態
Future<void> writeJsonAtomic(File file, Object? value) {
  return _WriteQueue.forPath(file.path).enqueue(() async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.${_uuid.v4()}.tmp');
    try {
      await tmp.writeAsString(jsonEncode(value), flush: true);
      if (Platform.isWindows) {
        // 僅 Windows 的 rename 不支援覆蓋既有檔，用備份交換減少風險
        final backup = File('${file.path}.bak');
        if (await file.exists()) {
          if (await backup.exists()) await backup.delete();
          await file.rename(backup.path);
        }
        await tmp.rename(file.path);
        if (await backup.exists()) await backup.delete();
      } else {
        // Android / iOS / macOS / Linux (POSIX): rename 本身即原子覆蓋
        await tmp.rename(file.path);
      }
    } catch (_) {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }
  });
}
```

- **進度寫入防抖（Debounce）**：`ReaderSessionController.saveProgress` 內建 **500ms debounce**，避免快速翻頁高頻寫入磁碟；並在 `ReaderScreen.dispose()` 與 `WidgetsBindingObserver`（`AppLifecycleState.paused` / `inactive`）時強制 `flushProgress()`。
- **大檔讀寫**：讀取/序列化單本 `books/<id>.json`（大於 200KB）交由 `Isolate.run` 執行 `jsonDecode` / `jsonEncode`。

### 10.4 刪除與清理

`LibraryController.deleteBook(id)`：
1. 依來源刪除 `user_books/<id>.json` 或 `catalog_books/<id>.json`。
2. 清理 `Caches/weavebook/packs/<id>.wbook.zip`（若存在）。
3. 從記憶體與 `library.json`、`progress.json` 移除並原子落盤。
4. 若該書正在閱讀，通知 `ReaderSessionController.closeBook()`。

---

## 11. BookPack 格式（匯出與匯入閉環）

BookPack 是**可攜、可審計、結構相容 EPUB 3 的書包格式**（副檔名 `.wbook.zip`）。v0.2 補齊**匯入閉環**與 **Project Gutenberg 商標合規**。

### 11.1 Zip 結構

```text
mimetype                       # application/epub+zip，stored（不壓縮），第一個 entry
manifest.json                  # WeaveBook manifest（format: weavebook/1）
META-INF/container.xml         # 指向 OEBPS/content.opf
OEBPS/content.opf              # EPUB 3 package
OEBPS/style.css
OEBPS/nav.xhtml
OEBPS/chapter-0001.xhtml
OEBPS/chapter-0002.xhtml
...
OEBPS/license.xhtml            # [PG 來源保留模式必備] 完整 Project Gutenberg 授權聲明
```

### 11.2 PG 來源匯出合規策略

- 若 `book.source == BookSource.gutenberg`：
  - **預設（保留來源模式）**：必須寫入 `OEBPS/license.xhtml`（內容來自 `book.licenseNotice`）並收錄進 `content.opf` spine 與 `nav.xhtml`，`manifest.json` 可保留 `"sourceName": "Project Gutenberg"`。
  - **若 `licenseNotice` 缺失或使用者選去商標模式**：匯出時**自動剝除所有 `Project Gutenberg` 商標字樣**，`sourceName` 寫為 `"Public Domain"`。

### 11.3 `manifest.json` 與 Canonical Hash

```json
{
  "format": "weavebook/1",
  "id": "<uuid>",
  "title": "...",
  "author": "...",
  "language": "en",
  "description": "...",
  "source": "gutenberg",
  "sourceKey": "gutenberg:1342",
  "sourceUrl": "https://www.gutenberg.org/ebooks/1342",
  "sourceName": "Project Gutenberg",
  "license": "publicDomain",
  "hasLicenseNotice": true,
  "importedAt": "2026-11-25T12:00:00.000Z",
  "chapterCount": 61,
  "canonicalHash": "<sha256 hex>",
  "chapters": [
    {
      "index": 0,
      "title": "Chapter I",
      "originalTitle": "CHAPTER I.",
      "href": "chapter-0001.xhtml"
    }
  ]
}
```

- `canonicalHash` 用途：檢驗匯出包完整性（偵測傳輸損毀或竄改）；**不是 DRM、不是數位簽章、不構成版權證明**。

### 11.4 BookPack 匯入規則（v0.2 新增）

1. **安全讀取**：經 `SafeZipReader`（防 Zip-Slip / Zip Bomb / 大小超限），於 `Isolate.run` 執行。
2. **格式與完整性校驗**：驗證 `mimetype`、`manifest.json` 的 `format == "weavebook/1"`、依章節 XHTML 還原純文字並比對 `canonicalHash`（若不符則警告檔案可能已修改或損毀，由使用者決定是否繼續）。
3. **嚴格過授權閘門（禁止後門）**：
   - BookPack 匯入**不得**直接盲信 `manifest.json` 裡的 `"license": "publicDomain"`。
   - 一律要求使用者完成本地匯入權利聲明（Attestation），以 **B 類（`userOwned`）** 進入 `BookFactory`。
4. **暫存清理**：匯出產生的 `.wbook.zip` 寫入 `Caches/weavebook/packs/`；匯出失敗自動刪除半成品。

---

## 12. 閱讀器、分頁與無障礙

### 12.1 架構邊界修復（純 Dart Domain）

- **Domain 層**（`lib/domain/models/paginated_page.dart`、`lib/domain/services/pagination_planner.dart`）：定義 `PaginatedPage(text, start, end)` 與 `TextMeasurer` 抽象介面（`bool fits(String text)`），以及二分搜尋 + 段落/標點自然斷行 + Surrogate Pair 安全切分演算法。
- **Presentation 層**（`lib/features/reader/pagination/text_painter_paginator.dart`）：實作 `TextPainterMeasurer`，透過 Flutter `TextPainter` 提供精確寬高量測。
- 好處：分頁斷句邏輯可在純 Dart unit test 中高速測試，且 Domain 層完全不依賴 Flutter。

### 12.2 Page Cache Key

以以下維度組合為 key，任一變動即重新分頁：
- `chapter.id` + `width` + `height` + `fontSize` + `lineHeight` + `readerFont` + `readerTheme`

### 12.3 進度與生命週期

- 以 `charOffset` 為主（非 page index），切字級/旋轉螢幕後仍可精準還原閱讀位置。
- 翻頁觸發 `ReaderSessionController.saveProgress`（500ms debounce）。
- 離開 `ReaderScreen` 或 App 進入背景（`AppLifecycleState.paused` / `inactive`）時強制 `flushProgress()`。

### 12.4 無障礙與系統字體縮放（v0.2 修正）

- **動態字體縮放原則**：
  - `MediaQuery.withClampedTextScaling(maxScaleFactor: 1.0)` **嚴格只包住閱讀器正文渲染區域**（因為閱讀器已有獨立字級滑桿控制排版與分頁）。
  - 書庫、設定頁、目錄（TOC）、按鈕與對話框**必須跟隨系統字體縮放**（建議 clamp 上限如 `2.0` 防止版面完全爆掉，但絕不鎖死在 `1.0`）。
- **Screen Reader / Semantics**：
  - 所有僅圖示按鈕補齊 `tooltip` / `Semantics(label: ...)`。
  - 閱讀器翻頁區提供明確語意動作（「上一頁」、「下一頁」、「打開目錄」、「閱讀設定」）。
  - 所有主題（含 paper / sepia / night）的文字與背景對比度須達 **WCAG AA（>= 4.5:1）**。

---

## 13. UI 結構與導航

### 13.1 畫面地圖

```text
Startup
  ├─ 初始化失敗 → _StartupScreen (Retry)
  ├─ onboardingDone == false → OnboardingScreen
  └─ onboardingDone == true → HomeShell (3-tab IndexedStack)
                               ├─ Library tab → LibraryScreen
                               │                 └─ BookDetailScreen
                               │                       └─ ReaderScreen
                               ├─ Add tab → AddBookScreen
                               │            ├─ Public Domain (Gutenberg) tab
                               │            └─ Local File (.epub / .txt / .wbook.zip) tab
                               └─ Settings tab → SettingsScreen
                                                 ├─ AI Configuration (BYOK)
                                                 ├─ Privacy Policy & Data Disclosure
                                                 └─ Legal / Open Source Licenses
```

### 13.2 狀態呈現規則

- **Loading**：各 Controller 獨立維護忙碌旗標，按鈕 disabled + indicator，防重複點擊。
- **Error**：長錯誤以 `StateBanner`（可 dismiss）呈現，網路錯誤附 Retry。
- **Confirm**：刪除書、本地匯入 Attestation、首次 AI 外傳同意、重複書本匯入，一律用明確 Dialog。
- **Widget 訂閱**：優先 `context.select`，觸發動作使用 `context.read`。

---

## 14. 國際化

- 支援：`en`（template）、`zh_Hans`、`zh_Hant`、`zh`（同步 `zh_Hans` fallback）、`system`。
- 新增任何使用者可見文案（包含法務免責、AI Consent Dialog、錯誤訊息）皆須補齊四個 ARB 檔並執行 `flutter gen-l10n`。
- 同步維護 iOS `Info.plist` 的 `CFBundleLocalizations` 與雙商店上架多語系文案。

---

## 15. 主題與閱讀排版

- Material 3 暖棕 seed，`buildAppTheme(Brightness)`。
- `readerPalette(ReaderTheme)` 支援 `paper` / `sepia` / `night`，三種主題均須通過 WCAG AA 4.5:1 文字對比度驗證。
- 禁止在 widget 中硬編碼顏色值 `Color(0x...)`。

---

## 16. 平台設定：Android / iOS

### 16.1 Android

| 項目 | 設定 / 要求 |
|---|---|
| `applicationId` / `namespace` | `app.weavebook.weavebook`（確認 Google Play 唯一性） |
| `minSdk` / `targetSdk` | `minSdk >= 24`、`targetSdk` 跟隨 Google Play 最新要求（目前 35/36） |
| 權限 | 僅申請 `android.permission.INTERNET`；不申請廣泛檔案存取權限（`file_picker` 走系統 SAF，不需 `READ_EXTERNAL_STORAGE` / `MANAGE_EXTERNAL_STORAGE`） |
| 簽名 | 正式發佈必設獨立 release keystore + `key.properties`（gitignored）+ Play App Signing |
| 發佈格式 | 上架 Google Play 必須使用 `flutter build appbundle`（AAB） |

### 16.2 iOS

| 項目 | 設定 / 要求 |
|---|---|
| Deployment Target | iOS 15.0+ |
| Bundle ID | `app.weavebook.weavebook`（於 Apple Developer Portal 註冊） |
| **`PrivacyInfo.xcprivacy`** | **必備**：宣告 `NSPrivacyTracking = false`、`NSPrivacyCollectedDataTypes = []`，以及 Required Reason APIs（如 `UserDefaults` → `CA92.1`、File Timestamp → `C617.1`） |
| **`ITSAppUsesNonExemptEncryption`** | `false`（僅使用 OS 標準 HTTPS 與 Keychain；禁止自研加密） |
| **iCloud 備份控制** | 透過輕量 Swift MethodChannel 對 `catalog_books/` 設定 `URLResourceValues.isExcludedFromBackup = true` |
| **Local Networking（審核注意）** | **預設關閉** `NSAllowsLocalNetworking` 與 `NSLocalNetworkUsageDescription`（降低首次審核盤問風險）；若 v1 明確支援本地 Ollama，開啟時須在 App Review Notes 詳細說明用途與操作路徑 |
| **Share Sheet** | iPad 必傳 `sharePositionOrigin`，避免彈出分享面板 crash |
| **Keychain Sharing** | 不設 App Group，不加不必要的 entitlements |

---

## 17. 開發流程

### 17.1 日常循環

```bash
dart format lib test
flutter gen-l10n          # 有動 ARB 時執行
flutter analyze
flutter test
```

### 17.2 分支與 Commit 規範

- `main` 保持可建置可測試；功能用 `feat/<name>`，修正用 `fix/<name>`。
- Commit message 使用祈使句（如 `Add AI consent dialog before remote request`）。
- 嚴禁提交 `build/`、`*.apk`、`*.aab`、`*.jks`、`key.properties`、`*.p12`、`*.mobileprovision`、API keys。

---

## 18. 測試策略

### 18.1 必備測試矩陣

| 測試類別 | 核心驗證項目 |
|---|---|
| **License Gate（純 Dart）** | A/B/C/D/X 決策；**`copyright == true/null` 拒絕進 A 類**；未 Attestation 拒絕進 B 類；BookPack 不能繞過閘門 |
| **Parsers & Security** | UTF-8 / UTF-8 BOM / UTF-16 / GBK / Big5 偵測；空檔/亂碼/DRM EPUB 阻擋；**Zip-Slip 路徑攔截**；**Zip Bomb 壓縮比與大小上限攔截**；PG boilerplate 抽取保留 `licenseNotice` |
| **Chapterizer & Pagination** | 中英文標題切章、序言、無標題分段；純 Dart `PaginationPlanner`（窄寬、大字級、Surrogate Pair、段落斷句） |
| **Atomic Store & Migration** | `writeJsonAtomic` 併發寫入不損毀（WriteQueue 測試）；`schemaVersion` v0 → v1 升級；高版本保護不覆寫；progress debounce 與 flush |
| **BookPack Round-Trip** | 匯出 → 匯入完整還原；`mimetype` 首項 stored；`canonicalHash` 竄改偵測；**PG 來源必含 `license.xhtml` 或正確去商標** |
| **AI 合規與安全** | 未同意 Consent 不得發送 HTTP；更換 Base URL 重置同意；拒絕公網明文 `http://`；標題清洗（移除換行、截斷 120 字元）；`restoreOriginalTitles` 還原驗證 |
| **Widget & Accessibility** | Onboarding、AI Consent Dialog、Attestation Dialog、無障礙字體縮放（UI 不鎖死 1.0）、Semantics 標籤 |
| **Integration Test** | 搜尋/模擬公版匯入 → 閱讀翻頁 → 重啟還原進度 → 匯出並重匯 BookPack → 刪除清理 |

### 18.2 CI 檢查

- Ubuntu CI：`pub get` → `gen-l10n` → `dart format --output=none --set-exit-if-changed` → `flutter analyze` → `flutter test` → `flutter build apk --debug`（與 release AAB dry-run）。
- macOS CI：`flutter build ios --release --no-codesign` + 檢查 `PrivacyInfo.xcprivacy` 存在且格式有效。

---

## 19. 應用商店合規與上架檢查清單（App Store / Google Play）

> 本章為上架前必跑的 **Go / No-Go 合規門檻**，任一必備項未完成不得提審。

### 19.1 通用法務與隱私（雙平台必備）

- [ ] **公開隱私權政策頁面（Privacy Policy URL）**已上線，清楚揭露：
  - 本機儲存內容（書籍、閱讀進度、設定、Keychain API Key）
  - 無帳號、無自家伺服器、無追蹤/廣告 SDK
  - 搜尋時會將關鍵字送至 `gutendex.com`（Project Gutenberg 目錄）
  - 使用者主動啟用 BYOK AI 時，會將最多前 24 章開頭片段送至使用者指定的外部 AI 服務商
- [ ] **使用條款 / 免責聲明**：在 App 內設定頁可查閱，載明公版書依美國法律判定、使用者須自行確認所在地版權法規、本地匯入須具備合法權利。
- [ ] **開源授權頁**：透過 `showLicensePage` 或專屬頁面列出 Flutter 與第三方套件授權（包含 Project Gutenberg 授權說明）。
- [ ] **商店素材自查**：截圖與文案無任何受版權保護的現代書籍名稱/封面，無「免費看全網書」等侵權暗示；強調差異化賣點（本地隱私、章節整理、BookPack）。

### 19.2 Apple App Store 專屬清單

- [ ] **Guideline 5.1.2(i)（AI 第三方資料共享）**：AI 請求前已實作明確同意對話框（列出傳送內容與目標網域），更換 API 網域會重新詢問。
- [ ] **Guideline 3.1.1（IAP / 導外付費）**：BYOK 設定頁**無**任何導向外部付費/購買 API Key 的超連結或按鈕。
- [ ] **Guideline 5.2.2（第三方版權）**：PG 來源已檢 `copyright == false`、匯出遵守 PG 商標條款、本地匯入具備明確 Attestation。
- [ ] **Guideline 4.3（防 Spam / 重複類別）**：App 描述與截圖清楚凸顯獨特功能，避免被判為泛濫的通用 Gutenberg 套殼。
- [ ] **Data Storage Guidelines（iCloud 備份）**：A 類公版書已標記 `isExcludedFromBackup`，BookPack 匯出暫存於 `Caches/`。
- [ ] **`PrivacyInfo.xcprivacy`**：已納入 Runner target，正確宣告 Required Reason APIs 與零追蹤聲明。
- [ ] **App Privacy（隱私營養標籤）**：填寫「不收集與使用者身分連結的資料」；若涉及第三方查詢/AI，依 Apple 最新表單指引如實說明。
- [ ] **App Review Notes（審核備註）**：
  - 說明無需帳號登入即可完整使用。
  - 說明公版搜尋來源為 Project Gutenberg（並附上免 API Key 的完整核心測試步驟）。
  - 說明 AI 功能為可選 BYOK 模式，若開啟 Local Networking 須詳述本地模型（如 Ollama）用途。
- [ ] **實機驗證**：於真實 iPhone 與 iPad（測試 Share Sheet popover origin）驗證安裝、匯入、閱讀、匯出與暗色模式。

### 19.3 Google Play 專屬清單

- [ ] **發佈格式**：使用 `flutter build appbundle` 產出正式簽名 `.aab`，啟用 Play App Signing。
- [ ] **個人帳號封閉測試**：若為個人開發者帳號，預留 **至少 12 名測試者連續 14 天** 的 Closed Testing 週期。
- [ ] **Data Safety（資料安全表單）**：如實填報無帳號、無開發者伺服器收集、搜尋與可選 AI 走加密傳輸（HTTPS）、使用者可透過刪除書籍或移除 App 刪除全部本地資料。
- [ ] **內容分級（IARC）與 AI 政策表單**：誠實填寫無使用者公開發布內容（UGC），AI 僅用於個人本機文件標題標註。
- [ ] **目標 API 等級**：確認 `targetSdk` 符合 Google Play 當年度最低要求。

### 19.4 地區分發策略提醒

| 地區 | 特殊合規要點 | 建議策略 |
|---|---|---|
| **全球主流市場（美、台、港、日、英等）** | 遵守美/當地版權差異提示與雙商店規範 | 優先首發 |
| **歐盟（EEA）** | GDPR（純本地架構極友善，仍須完整隱私政策與 AI 外傳同意）；歐盟 DSA 商家資訊（Apple/Google 要求填寫 Trader 狀態）；歐盟版權多為作者逝世後 70 年 | 補齊 Trader 聲明與地域公版提示後發佈 |
| **中國大陸** | 需 App ICP 備案；AI 功能（即使 BYOK）在中國區 App Store 審查極嚴常直接下架；`gutendex.com` / `gutenberg.org` / `api.openai.com` 多數直連不可用 | **v1 暫不勾選中國大陸區上架**；若未來要進軍，需獨立規劃備案、國內可用公版源與合規方案 |

---

## 20. 建置與發佈

### 20.1 版本號管理

`pubspec.yaml`：
```yaml
version: 1.0.0+1
```
每次上傳商店必須遞增 `+buildNumber`。

### 20.2 Android 正式建置

1. 建立正式 keystore（妥善備份於密碼管理器，**絕不進 repo**）。
2. 建立 `android/key.properties`（已列入 `.gitignore`）。
3. `android/app/build.gradle.kts` 讀取 `key.properties` 設定 `signingConfigs.release`（移除 debug key fallback）。
4. 建置與驗證：
```bash
flutter build appbundle --release
# 若需側載測試包：
flutter build apk --release --split-per-abi
```

### 20.3 iOS 正式建置

1. 於 macOS + Xcode 開啟 `ios/Runner.xcworkspace`。
2. 設定付費 Apple Developer Team 與對應 Bundle ID。
3. 確認 `PrivacyInfo.xcprivacy` 已加入 Copy Bundle Resources。
4. Archive 並透過 Xcode Organizer / Transporter 上傳至 App Store Connect，先經 **TestFlight** 實機驗證再提審。

---

## 21. 安全與隱私

### 21.1 資料流全景

```text
書名/作者查詢       → Gutendex（HTTPS，無帳號/裝置識別碼）
章節開頭片段（可選） → 使用者指定 AI Provider（強制 HTTPS，須先過 Consent Gate，BYOK）
本地書與閱讀進度     → 本機分區儲存（A 類排除 iCloud 備份；B 類可隨系統備份）
BookPack 匯出檔     → 本機 Caches/，僅在使用者主動點擊 Share 時交由系統分享
AI API Key          → 僅存系統安全儲存（Keychain / EncryptedSharedPreferences）
```

### 21.2 安全檢查規則

- 不在 log、crash 畫面、截圖、JSON 檔案中出現 API Key。
- 拒絕公網明文 `http://` 傳送 API Key。
- 所有外部壓縮檔（EPUB / BookPack）必經 `SafeZipReader` 防 Zip-Slip 與 Zip Bomb。
- 提交前執行 secret 掃描：
```bash
git diff --cached
git grep -nE 'sk-|ghp_|github_pat_|AIza|PRIVATE KEY|storePassword|keyPassword'
```

---

## 22. 錯誤處理

| Exception | 來源 | UI 行為 |
|---|---|---|
| `LicenseException` | `LicenseGate` / `BookFactory` | 顯示不允許原因，不匯入 |
| `DrmProtectedException` | `EpubParser` | 明確告知「不支援受 DRM 保護的檔案」 |
| `ArchiveSecurityException` | `SafeZipReader` | 告知「檔案過大或格式異常，已基於安全原因中止」 |
| `CatalogException` | `GutendexClient` | 顯示目錄服務暫時無法連線 + Retry（不影響本地匯入） |
| `AiConsentRequiredException` | `ReaderSessionController` | 觸發 AI 外傳同意對話框 |
| `AiException` | `AiStructurer` | 顯示於 AI 卡片，不影響閱讀與原標題 |
| `SchemaVersionTooNewException` | `SchemaMigrator` | 提示更新 App，不覆寫舊資料 |
| `FormatException` | Parser / JSON | 顯示匯入失敗或檔案損毀，不留半成品 |

---

## 23. 編碼規範

- 格式：`dart format lib test`；`flutter_lints` 全通過，不亂加 `// ignore`。
- 命名：檔案 `snake_case.dart`、類別 `PascalCase`、方法/常數 `lowerCamelCase`。
- Import 順序：`dart:` → `package:` → relative；`lib/domain/**` 嚴禁出現 `package:flutter` 或 `dart:io`。
- 所有 IO 用 `async/await`，所有 CPU 密集任務用 `Isolate.run`。
- UI 狀態訂閱優先 `context.select`；事件觸發用 `context.read`。
- 法務/授權/安全防禦邏輯必寫「為什麼」註釋，並對齊本文件。

---

## 24. 擴展手冊

- **新增公版來源**：實作 `CatalogClient` → 在 `LicenseGate` 補驗證規則與測試 → 確認商標/再分發條款 → 更新 UI 來源選擇器與隱私政策。
- **新增 AI Provider（非 OpenAI 格式）**：實作 `AiTitleAdapter`，維持 Extractive Contract、HTTPS 校驗、Consent Gate 與輸出清洗。
- **新增語言**：補齊 ARB → 更新 `localeForCode` → 更新 iOS `CFBundleLocalizations` → 執行 `flutter gen-l10n` 與測試。
- **新增閱讀設定**：更新 `AppSettings` + `SettingsStore` + `ReaderSettingsSheet` + Page Cache Key + 測試。

---

## 25. 疑難排解

| 症狀 | 可能原因 | 處理 |
|---|---|---|
| iOS 上傳 App Store Connect 被警告缺 Privacy Manifest | 未將 `PrivacyInfo.xcprivacy` 加入 Runner target | 檢查 Xcode Build Phases → Copy Bundle Resources |
| iOS 審核因 iCloud 備份過大被拒 | 公版書或 BookPack 寫進 `Documents/` 未設排除旗標 | 確認 A 類放 `AppSupport` 且設 `isExcludedFromBackup`；packs 放 `Caches` |
| iOS 審核盤問本地網路權限 | 開啟了 `NSAllowsLocalNetworking` 但審核員測不到用途 | 非必要先關閉；若保留需於 App Review Notes 詳述本地模型用途 |
| 翻頁掉幀或匯入大 TXT 卡死 | 解析/切章或大 JSON 跑在主執行緒 | 確認經由 `Isolate.run` 且進度寫入已啟用 500ms debounce |
| 繁中本地 TXT 亂碼 | 檔案為 Big5 或 UTF-16 BOM | 檢查 `lib/core/encoding.dart` BOM 與 Big5 偵測流程 |
| 快速翻頁後 `progress.json` 損毀或歸零 | 未走 WriteQueue 或誤用先刪後改 | 確認全部 JSON 寫入皆走 `AtomicJsonFile` + `WriteQueue` |
| AI 請求被擋或 401 | 尚未同意 Consent / 誤填公網 `http://` / Key 錯誤 | 重新檢查 Base URL（須 HTTPS）與 Key 並完成同意流程 |

---

## 26. 里程碑與路線圖

### Phase 1：架構地基與合規修補（上架前必做）
1. 修復 Domain 層純 Dart 邊界（抽離 `TextPainter` 分頁實作）。
2. 將單一 `AppState` 拆分為 4 個專注 Controller + `context.select`。
3. 升級真正原子寫入（POSIX `rename` + 唯一 `.tmp` + `WriteQueue`）與進度 debounce/flush；全面加入 `schemaVersion: 1`。
4. 解析、切章、壓縮移入 `Isolate.run`；實作 `SafeZipReader`（大小/Zip-Slip/Zip Bomb/DRM 偵測）與 Big5/UTF-16 編碼支援。
5. 修補法務與商店合規：`copyright == false` 閘門、PG `license.xhtml` / 去商標匯出、AI Consent Dialog + `originalTitle` 還原 + HTTPS 強制校驗 + 輸出清洗。

### Phase 2：功能閉環與平台合規
6. 實作 BookPack 匯入（`BookPackImporter`）與重複書籍偵測。
7. 實作 iOS 儲存分區與 `isExcludedFromBackup`、補齊 `PrivacyInfo.xcprivacy`、檢視並收斂 Local Networking 權限。
8. 修正無障礙字體縮放（只鎖正文區）、補上 Semantics 與對比度驗證。
9. 撰寫公開隱私權政策網頁與 App 內法務/開源授權頁。

### Phase 3：簽名、測試與上架
10. Android Release Keystore + AAB 建置；啟動 Google Play 封閉測試（個人帳號 12 人 × 14 天）。
11. iOS macOS 正式簽名 + TestFlight（iPhone & iPad 實機驗證）。
12. 執行 §19 上架前 Go / No-Go 全量檢查清單並提審。

---

## 27. Definition of Done

一個功能/修正要算完成，必須全部滿足：

- [ ] 符合 §3 全部架構與法務不變量
- [ ] Domain 層維持 100% 純 Dart（無 Flutter/IO/HTTP import）
- [ ] 重運算放 `Isolate.run`，持久化走原子寫入 + `schemaVersion` 相容
- [ ] 有對應單元/安全/Widget 測試，且 `flutter test`、`flutter analyze` 全過
- [ ] 三語 ARB 已補齊並執行 `flutter gen-l10n`
- [ ] 無障礙字體縮放與暗色/夜間對比度正常
- [ ] 不含新 secrets、telemetry、未授權來源或違反商店條款之連結
- [ ] 本文件與相關 ADR 已同步更新

---

## 28. 附錄 A：檔案與 API 索引

| 模組 | 關鍵檔案 | 核心 API |
|---|---|---|
| 啟動與注入 | `lib/main.dart`, `lib/app/app_container.dart` | `AppContainer.initialize()`, `MultiProvider` |
| 狀態層 | `lib/state/*.dart` | `SettingsController`, `LibraryController`, `SearchController`, `ReaderSessionController` |
| Domain Models | `lib/domain/models/*.dart` | `Book`, `Chapter`(含 `originalTitle`), `BookSummary`, `ReadingProgress`, `CatalogBook`(含 `copyright`), `PaginatedPage` |
| Domain Services | `lib/domain/services/*.dart` | `LicenseGate`, `BookFactory`, `Chapterizer`, `PaginationPlanner`, `TextMeasurer`, `CatalogClient` |
| 本地儲存 | `lib/data/local/*.dart` | `AtomicJsonFile`, `WriteQueue`, `SchemaMigrator`, `StoragePaths`, `IosBackupControl`, `LibraryStore`, `ProgressStore`, `SettingsStore` |
| 解析與安全 | `lib/data/parsers/*.dart`, `lib/core/encoding.dart` | `SafeZipReader`, `parseEpubInIsolate`, `parseTextInIsolate`, `decodeTextBytes` |
| 遠端服務 | `lib/data/remote/*.dart` | `GutendexClient`, `AiStructurer` |
| BookPack | `lib/data/bookpack/*.dart` | `BookPackExporter`, `BookPackImporter` |
| 閱讀器分頁 | `lib/features/reader/pagination/text_painter_paginator.dart` | `TextPainterMeasurer` |
| 平台合規 | `ios/Runner/PrivacyInfo.xcprivacy`, `ios/Runner/AppDelegate.swift` | Privacy Manifest, `isExcludedFromBackup` MethodChannel |

---

## 29. 附錄 B：關鍵架構決策（ADR）

- **ADR-001（純本地、無自家後端）**：避免帳號、雲端托管與伺服器法務成本；但明確揭露使用者主動觸發之外部請求（Gutendex / BYOK AI）。
- **ADR-002（合法來源 + 確定性 LicenseGate）**：所有全文必經程式化閘門（含 `copyright == false` 與 Attestation），AI 不參與版權判斷。
- **ADR-003（AI Extractive Contract + Consent + 可還原）**：AI 只回傳經清洗的章節標題，必先取得外傳同意並保留 `originalTitle`。
- **ADR-004（JSON + 真正原子寫入 + `schemaVersion`）**：MVP 暫不用 SQLite，但從 Day 1 確保並發寫入安全與可遷移性。
- **ADR-005（BookPack 雙向閉環 + PG 商標合規）**：相容 EPUB 3 結構，支援匯出與經閘門驗證之匯入，並依 PG 條款附帶 `license.xhtml` 或去商標。
- **ADR-006（Flutter 單一 codebase）**：共寫業務與 UI，僅在備份旗標、Keychain、簽名與 Privacy Manifest 處理平台差異。
- **ADR-007（Domain 純 Dart，分頁繪圖移出 Domain）**：修復 v0.1 中 `TextPainter` 汙染 Domain 的問題，保持核心邏輯獨立可測。
- **ADR-008（Multi-Notifier 狀態拆分 + Isolate 背景運算）**：避免翻頁全域重繪與大檔解析阻塞 UI 主執行緒。
- **ADR-009（iOS 儲存分區與 iCloud 備份合規）**：區分使用者原創/自帶檔案與可重新下載公版書/暫存包，符合 Apple Data Storage Guidelines。

---

## 30. 附錄 C：名詞表

| 名詞 | 定義 |
|---|---|
| **A/B/C/D/X** | 授權閘門代碼：公版（且 `copyright == false`）/ 使用者自帶已聲明 / 官方試讀 / 僅 metadata / 封鎖（含 DRM） |
| **BookPack** | WeaveBook 的可攜書包格式（`.wbook.zip`），含 `manifest.json`、XHTML 與合規授權頁 |
| **BYOK** | Bring Your Own Key；使用者自備 AI API Key，僅存系統安全儲存 |
| **Canonical hash** | 對書本關鍵欄位與章節內容做的 SHA-256，用於完整性檢驗 |
| **charOffset** | 章節內字元位移；跨字級與旋轉螢幕的閱讀進度真實來源 |
| **Consent Gate** | 發送任何文字片段至第三方 AI 前強制執行之使用者明確同意機制 |
| **Extractive contract** | AI 只從輸入抽取/命名標題、不改寫正文且保留原標題的約定 |
| **Privacy Manifest** | iOS `PrivacyInfo.xcprivacy`，向 Apple 宣告 Required Reason API 與隱私追蹤狀態 |
| **SafeZipReader** | 具備大小上限、壓縮比檢查（防 Zip Bomb）與路徑檢查（防 Zip-Slip）的安全解壓層 |
| **WriteQueue** | 針對單一持久化檔案的串行寫入佇列，與 POSIX `rename` 共同保證真正原子寫入 |

---

> **最後一條規則**：如果你要做的改動，需要「偷偷」繞過一條不變量或刪掉一項上架合規檢查才能通過，那就不是文件過時，是設計有風險。先停下來，開討論。

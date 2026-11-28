# App Store 上架與審核指南（書天下 / ShuTianXia）

## 1. App Store Review Notes（可直接貼上 App Store Connect 審核備註）

```text
Thank you for reviewing ShuTianXia (書天下).

1. No Account Required:
   The app is 100% local-first with no user account, no developer backend server,
   no ads, and no analytics/tracking SDKs.

2. Legal Book Sources & Copyright Compliance (Guideline 5.2.2):
   - The app bundles NO pre-installed books.
   - The "Discover > AI 找書" tab searches legal public-domain catalogs in parallel
     (Chinese Wikisource `zh.wikisource.org`, Internet Archive `archive.org`, and
     Project Gutenberg `gutendex.com`) and strictly enforces `copyright == false`
     in deterministic code before enabling Class A full-text import.
   - Users may also paste or discover public HTTPS web reading pages; importing
     any public web page requires an explicit ownership/legal-reading-rights
     attestation dialog (Class B). The app uses standard pure-text HTTP extraction
     with ZERO in-app WebView and NEVER bypasses CAPTCHAs, anti-bot challenges,
     login walls, or paywalls.
   - The "Discover > Local File Import" tab lets users import DRM-free EPUB, TXT,
     or BookPack (.wbook.zip) files they own after completing an explicit ownership
     attestation dialog. DRM-protected EPUBs are explicitly detected and rejected.
   - Exporting a Project Gutenberg book as BookPack preserves the full Project
     Gutenberg License page by default (or strips all PG trademarks if requested).

3. Optional BYOK AI Discovery, Chapter Labeling & Extractive Cleaning (Guidelines 3.1.1 & 5.1.2(i)):
   - AI features are OFF by default and completely optional; all core reading,
     public-domain catalog search, import, pagination, and export features work
     without any API key.
   - Users bring their own remote HTTPS OpenAI-compatible API key (and optional
     Bocha / Zhipu / Tavily / Brave Search API key) stored strictly in iOS Keychain. There are NO
     links or buttons directing users to external payment or subscription pages.
   - Before any search query, chapter opening snippets (max 24 chapters x 500
     characters), or short web-ad candidate paragraphs are sent to a third-party
     AI host, the app displays an explicit consent dialog naming the exact scope
     and target hostname, and requires re-consent whenever the target host changes.
   - AI never rewrites or synthesizes book body prose: chapter title labeling can
     be restored in one tap, and optional deep web-ad cleaning only returns
     paragraph drop indices bounded by a strict deterministic cap.

4. Reserved Multi-Role Audiobook Architecture:
   - The "Audio" tab currently offers an offline, rule-based Chinese quotation
     dialogue preview (`RuleDialogueAnalyzer`). Full audio synthesis and playback
     are planned for a future update; therefore, `UIBackgroundModes: audio` is NOT
     declared in this version.

5. Quick Review Steps (No API Key Needed):
   a. Tap "Skip" on onboarding to enter the main 4-tab interface.
   b. Switch language live between Traditional Chinese (繁體中文) and Simplified
      Chinese (简体中文) under the Settings tab.
   c. Go to Discover (找書) -> AI 找書 -> tap any classic chip (e.g. 三國演義) or
      Search (搜尋) -> import any public-domain classic -> open Book Detail ->
      tap Start Reading to test pagination, TOC, typography settings, and
      BookPack share export.
```

---

## 2. App Store Connect — App Privacy（隱私營養標籤對照）

- **Do you or your third-party partners collect data from this app?**
  - 開發者自身 **不收集任何資料**（`NSPrivacyTracking = false`、`NSPrivacyCollectedDataTypes = []`）。
  - 若審核表單針對第三方請求詢問：
    - Search Queries（僅使用者主動查詢公版目錄時傳送至 `zh.wikisource.org`、`archive.org`、`gutendex.com`，不與個人身分連結、不用於追蹤）。
    - User Content（僅使用者主動啟用 BYOK AI 並通過明確同意彈窗後，傳送查詢關鍵字、章節開頭片段或網頁待檢短段落至使用者自選之遠端 HTTPS AI 服務商）。
- **Privacy Policy URL**：
  - 將 [`docs/privacy-policy.html`](privacy-policy.html) 透過 GitHub Pages（或自訂網域）公開發布，填入完整 `https://` 網址。
  - 上架前記得把 `privacy-policy.html` 內的預設信箱 `support@shutianxia.app` 替換為你實際可收信的支援信箱。

---

## 3. Mac + Xcode 首次真機驗證與 TestFlight 上架步驟

```bash
# 1. 拉取或解開專案並安裝依賴
flutter pub get
flutter gen-l10n
flutter analyze
flutter test

# 2. 開啟 Xcode Workspace（注意開 .xcworkspace，不是 .xcodeproj）
open ios/Runner.xcworkspace
```

在 Xcode 中檢查：
1. **Runner Target → Signing & Capabilities**：選擇你的 Apple Developer Team，確認 Bundle Identifier 為 `app.shutianxia.shutianxia`（或替換為你已註冊的專屬 ID）。
2. **Runner Target → Build Phases → Copy Bundle Resources**：確認已包含 `PrivacyInfo.xcprivacy` 與本地化 `InfoPlist.strings`（`zh-Hant` / `zh-Hans`）。
3. **實機測試清單**：
   - iPhone（繁體與簡體系統下，桌面 App 名稱分別顯示 `書天下` / `书天下`）
   - iPad（確認 BookPack 分享面板不因 popover origin 崩潰）
   - 暗色模式、無障礙字級放大（設定頁與書庫跟隨放大、閱讀器正文由閱讀字級滑桿控制）
4. **Archive → Distribute App → TestFlight**，實測通過後再於 App Store Connect 勾選目標地區（建議首發港澳台、星馬、美加澳英日等海外華語區，暫不勾選中國大陸區）送審。

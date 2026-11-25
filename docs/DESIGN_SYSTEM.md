# 書天下（ShuTianXia）美術與設計系統規範（Design System）

> 主題美學：**宣紙墨韻 · 現代東方書房（Contemporary Eastern Literary Studio）**
>
> 原則：克制、溫潤、耐看、全應用視覺語言 100% 一致（從 iPhone 桌面圖示到書架、詳情、閱讀器與聽書預留頁皆共用同一套色票、字體節奏、圓角與動效曲線）。

---

## 1. 色彩體系（Color Tokens）

### 淺色模式 — 宣紙（Light / Xuan Paper）
| Token | Hex | 用途 |
|---|---|---|
| `paperCanvas` | `#F6F2EA` | 全域畫布底色（溫潤宣紙，不刺眼） |
| `paperSurface` | `#FCFBF7` | 卡片、導覽列、底部面板（棉紙質感） |
| `paperSurfaceMuted` | `#EDE7DC` | 搜尋框、標籤底、進度條軌道 |
| `paperBorder` | `#E4DCCF` | 1px 細邊線與分隔線 |
| `inkPrimary` | `#1D1B18` | 主標題與正文深松煙墨 |
| `inkSecondary` | `#6A6258` | 作者、章節數、說明副標 |
| `vermilionSeal` | `#A63D2F` | 主強調色（硃砂印紅：主按鈕、進度、印記） |
| `antiqueBronze` | `#8C6B48` | 次強調色（古桐金：公版書典藏、書脊點綴） |
| `celadonInk` | `#4A6B62` | 第三色（青瓷綠：自帶書籍、聽書聲波模組） |

### 深色模式 — 松煙（Dark / Pine Ink）
| Token | Hex | 用途 |
|---|---|---|
| `nightCanvas` | `#141311` | 深色全域底色（溫潤炭墨，非死黑） |
| `nightSurface` | `#1E1C19` | 深色卡片與面板 |
| `nightSurfaceMuted` | `#292622` | 深色搜尋框與次級底色 |
| `nightBorder` | `#332F2A` | 深色細邊框 |
| `nightInkPrimary` | `#EAE3D7` | 象牙暖白正文 |
| `nightInkSecondary` | `#A39B8F` | 柔和次級文字 |
| `nightVermilion` | `#D46F5E` | 高對比柔暖硃砂（通過 WCAG AA） |

### 閱讀器三套專調色板（全數通過 WCAG AA >= 7:1）
- **宣紙 (`paper`)**：底 `#F8F4EC` / 字 `#1F1C18` / 點綴 `#A63D2F`
- **古籍 (`sepia`)**：底 `#EFE3C8` / 字 `#2E2316` / 點綴 `#8F4A24`
- **松煙 (`night`)**：底 `#131416` / 字 `#DCD6CC` / 點綴 `#D46F5E`

---

## 2. 材質與書封視覺語言

- **線裝／精裝書封（`BookCover`）**：
  - 6 組低飽和東方典藏布面色票（黛青、赭石、松綠、玄墨、靛青、絳褐），依書籍 ID/書名穩定對應。
  - 左側精裝書脊壓痕（binding crease）＋ 內縮細線邊框 ＋ 宣紙題簽條（title plaque）＋ 微型硃砂印記。
- **統一品牌圖形元素（App Icon / 啟動畫面 / 空書架 / 聽書舞台共用）**：
  - 宣紙底 ＋ 層次遠山剪影 ＋ 展卷書頁 ＋ 硃砂方印。
  - iOS / Android 啟動畫面（`LaunchScreen.storyboard` + `LaunchBackground.colorset` + 淺／深色 `LaunchImage.imageset`）皆自動跟隨系統淺色（宣紙 `#F6F2EA`）與深色（松煙 `#141311`），冷啟動零白屏閃爍。

---

## 3. 動效原則（iOS-Grade Motion）

- **標準曲線**：進入 `Curves.easeOutCubic`（240–320ms）、互動按壓回彈 `120ms`、主題切換漸變 `280ms`。
- **共享元素過場**：書架書封 → 書籍詳情頁採用 `Hero` 無縫放大過渡 + 輕柔位移淡入路由（`FadeSlidePageRoute`）。
- **沉浸式閱讀器**：輕觸畫面中央自動滑隱／喚出上下工具列；輕觸左右邊緣平滑翻頁；切換紙張／古籍／松煙背景平順漸變；排版設定面板附三色圓點色票即時預覽。
- **尊重無障礙動態減弱**：所有自訂動效檢查 `MediaQuery.of(context).disableAnimations`，開啟減少動態效果時自動降級為靜態切換。

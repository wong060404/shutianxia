# 書天下 — 多角色 AI 聽書預留架構設計（Audiobook Architecture Reservation）

> 狀態：架構與 Domain 契約已預留（M2 完成） · 目標：後續支援類似「番茄小說」的多角色有聲劇朗讀

## 1. 核心設計原則

1. **原文零修改（Extractive Contract 延伸）**
   - 無論是規則式對白拆解或 AI 角色標註，都**嚴禁改寫 `Chapter.content`**。
   - 所有語音片段透過 `DialogueSpan(startCharOffset, endCharOffset)` 指向章節原文的字元區間。
2. **聽讀無縫同步（Unified `charOffset` Truth）**
   - 閱讀與聽書共用同一套 `ReadingProgress(chapterIndex, charOffset, lastPlaybackMode)`。
   - 聽書停在某句對白時切換回閱讀，自動翻至該句所在頁面；閱讀到某段點擊「從此處聽書」，直接定位對應 `DialogueSpan`。
3. **多角色音色解耦（Cast & Provider-Agnostic）**
   - `VoiceRole` 描述角色定位（旁白 `narrator`、主角/配角 `character`）、性別、語氣、語速/音高與供應商音色 ID（`providerVoiceId`）。
   - `AudiobookCast` 將一本書的角色表與系統預設旁白分開管理，並與 `Book` 以可選欄位掛載（向後相容 `schemaVersion: 1`）。
4. **iOS App Store 合規注意**
   - **音訊快取嚴格存於 `Caches/shutianxia/audio/`**：絕不寫入 `Documents/`，避免膨脹 iCloud 裝置備份遭 Apple Data Storage Guidelines 拒審。
   - **`UIBackgroundModes: audio` 延後啟用**：在正式實作真實音訊播放前，**不可**提前在 `Info.plist` 宣告 `audio` 背景模式，否則 Apple 會以「宣告未使用背景模式」拒審。
   - **AI 外傳同意升級**：啟用雲端 AI 多角色劇本分析或雲端 TTS 合成時，由於會送出完整章節對白，必須經過獨立的 AI 聽書外傳同意對話框（Consent Gate）。

## 2. 已預留的 Domain 模型與介面

| 檔案 | 類型 | 用途 |
|---|---|---|
| `lib/domain/models/audio_models.dart` | 純 Dart Model | `PlaybackMode`、`VoiceRoleType`、`VoiceGender`、`VoiceRole`、`DialogueSpan`、`ChapterAudioScript`、`AudiobookCast`、`AudioPlaybackState` |
| `lib/domain/services/audiobook_interfaces.dart` | 純 Dart Interface | `VoiceScriptAnalyzer`（對白拆分與角色歸屬）、`MultiRoleTtsEngine`（多角色語音合成）、`AudioCacheStore`（音訊片段快取管理） |
| `lib/domain/services/rule_dialogue_analyzer.dart` | 純 Dart 基礎實作 | 零網路、零 AI 的中文引號對白規則拆分器（「…」/『…』/“…”），將正文拆為旁白與對白 `DialogueSpan`，確保偏移量與原文 100% 吻合 |

## 3. 後續接入實作路線（M6+）

1. 實作 `AiVoiceScriptAnalyzer`（BYOK HTTPS，將對白歸屬到具體角色與情緒標籤）。
2. 實作 `SystemTtsEngine`（iOS `AVSpeechSynthesizer` / Android `TextToSpeech` 免費離線保底）與 `ByokAiTtsEngine`（OpenAI / Azure / FishAudio / CosyVoice 等多音色串流合成）。
3. 實作 `AudioPlayerController` 並整合 `just_audio` / `audio_service`（鎖屏控制與 `AVAudioSession.Category.playback`），同時於 `Info.plist` 啟用 `UIBackgroundModes: audio`。

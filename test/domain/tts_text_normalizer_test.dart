import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/audio_models.dart';
import 'package:shutianxia/domain/services/tts_text_normalizer.dart';

void main() {
  group('TtsTextNormalizer', () {
    test('normalizes Mandarin Traditional polyphones, HK/TW variants, and strips OOV symbols', () {
      expect(
        TtsTextNormalizer.normalizeForNeuralTts(
          '「她在銀行聽著音樂，覺得還是先回去睡覺比較好。」',
          language: AudioSpeechLanguage.mandarin,
        ),
        '她在银行听着音乐，觉得还是先回去睡觉比较好。',
      );

      expect(
        TtsTextNormalizer.normalizeForNeuralTts(
          '【作者有話說】***正文開始***（第一卷）',
          language: AudioSpeechLanguage.mandarin,
        ),
        '作者有话说，正文开始，第一卷',
      );

      expect(
        TtsTextNormalizer.normalizeForNeuralTts(
          '他説這件事絶對沒問題，眞正的硏究還在後面。',
          language: AudioSpeechLanguage.mandarin,
        ),
        '他说这件事绝对没问题，真正的研究还在后面。',
      );
    });

    test('preserves Traditional characters for Cantonese while cleaning decorative symbols', () {
      expect(
        TtsTextNormalizer.normalizeForNeuralTts(
          '「今日天氣好好啊……不如去飲茶——好唔好？」',
          language: AudioSpeechLanguage.cantonese,
        ),
        '今日天氣好好啊…不如去飲茶—好唔好？',
      );
    });

    test('returns empty string for punctuation-only or whitespace inputs', () {
      expect(
        TtsTextNormalizer.normalizeForNeuralTts(
          '……——？！「」***',
          language: AudioSpeechLanguage.mandarin,
        ),
        isEmpty,
      );
      expect(
        TtsTextNormalizer.normalizeForNeuralTts(
          '   \n\t  ',
          language: AudioSpeechLanguage.cantonese,
        ),
        isEmpty,
      );
    });

    test('collapses repeated exclamation/question/period runs while keeping prosody punctuation intact', () {
      expect(
        TtsTextNormalizer.normalizeForNeuralTts(
          '「給我住手！！！你到底想怎樣？？？我。。。我錯了……」',
          language: AudioSpeechLanguage.mandarin,
        ),
        '给我住手！你到底想怎样？我…我错了…',
      );
      expect(
        TtsTextNormalizer.normalizeForNeuralTts(
          '「竟然是你！？」',
          language: AudioSpeechLanguage.mandarin,
        ),
        '竟然是你！？',
      );
    });
  });
}

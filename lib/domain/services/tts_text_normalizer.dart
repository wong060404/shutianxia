import '../models/audio_models.dart';
import 'chinese_script_converter.dart';

/// Pure-Dart text preprocessor normalizing Chinese novel prose before offline
/// neural TTS (`sherpa_onnx` Chaowen / Kokoro / Cantonese VITS) synthesis.
///
/// Goals:
/// - Eliminate OOV symbols (`【】`, `***`, `()`, `「」`) that trigger native C++
///   lexicon warnings or acoustic artifacts.
/// - Normalize Traditional Hong Kong / Taiwan glyph variants to standard
///   Simplified characters for Mandarin so multi-character polyphone lexicon
///   entries (`銀行`→`银行`, `音樂`→`音乐`, `睡覺`→`睡觉`) match accurately.
/// - Preserve natural prosody punctuation (`，。！？；：、…—`) while converting
///   parentheticals into comma-delimited clauses and rejecting punctuation-only
///   fragments that would synthesize as breath noise.
class TtsTextNormalizer {
  const TtsTextNormalizer._();

  /// Common Hong Kong / Taiwan glyph variants missing from core 1:1 tables so
  /// multi-character Simplified lexicon lookups succeed on Mandarin neural TTS.
  static const Map<int, String> _mandarinVariantOverrides = <int, String>{
    0x8AAC: '说', // 説
    0x5CEF: '峰', // 峯
    0x771E: '真', // 眞
    0x5024: '值', // 値
    0x654E: '教', // 敎
    0x784F: '研', // 硏
    0x7D76: '绝', // 絶
    0x7E94: '才', // 纔
    0x9EAA: '面', // 麪
    0x654D: '叙', // 敍
    0x64E1: '抬', // 擡
    0x58BB: '墙', // 墻
    0x6ED9: '汇', // 滙
    0x7240: '床', // 牀
    0x9AD9: '高', // 髙
    0x6C59: '污', // 汙
    0x6C5A: '污', // 汚
    0x5920: '够', // 够
    0x518A: '册', // 冊
    0x522A: '删', // 刪
    0x53E0: '叠', // 叠
    0x70DF: '烟', // 烟
    0x5F14: '吊', // 弔
    0x6CC4: '泄', // 泄
    0x51C9: '凉', // 凉
    0x7FA3: '群', // 羣
    0x70BA: '为', // 爲
    0x88CF: '里', // 裏
    0x555F: '启', // 啓
    0x7DAB: '线', // 綫
    0x885E: '卫', // 衞
    0x8846: '众', // 衆
  };

  static final RegExp _dividerRuns = RegExp(r'[*=\-~_#·•▪▫★☆◆◇■□●○※]{2,}');
  static final RegExp _decorativeSymbols = RegExp(
    r'[「」『』《》〈〉【】\[\]{}“”‘’*#~•·▪▫★☆◆◇■□●○※_`^\\|<>]',
  );
  static final RegExp _openParen = RegExp(r'[（(]');
  static final RegExp _closeParen = RegExp(r'[）)]');
  static final RegExp _ellipsisRuns = RegExp(r'…{2,}|\.{3,}|。{2,}');
  static final RegExp _emDashRuns = RegExp(r'—{2,}|-{2,}');
  static final RegExp _multiExclam = RegExp(r'[！!]{2,}');
  static final RegExp _multiQuestion = RegExp(r'[？?]{2,}');
  static final RegExp _newlineWhitespace = RegExp(r'[\r\n\t]+');
  static final RegExp _multiSpaces = RegExp(r' {2,}');
  static final RegExp _duplicateSoftPunct = RegExp(r'[，,、]{2,}');
  static final RegExp _softBeforeHard = RegExp(r'[，,、]+\s*([。！？；…—])');
  static final RegExp _hardFollowedBySoft = RegExp(r'([。！？；…—])\s*[，,、]+');
  static final RegExp _leadingStrayPunct = RegExp(r'^[\s，,、；;：:。！？!?…—]+');
  static final RegExp _trailingSoftPunct = RegExp(r'[，,、：:]+$');
  static final RegExp _hasSpeakable = RegExp(
    r'[\u4e00-\u9fff\u3400-\u4dbfA-Za-z0-9]',
  );

  /// Prepares [text] for offline neural TTS synthesis in [language].
  /// Returns an empty string if no speakable content remains.
  static String normalizeForNeuralTts(
    String text, {
    required AudioSpeechLanguage language,
  }) {
    var out = text.trim();
    if (out.isEmpty) {
      return '';
    }

    if (language == AudioSpeechLanguage.mandarin) {
      out = ChineseScriptConverter.toSimplified(out);
      out = _applyMandarinVariantOverrides(out);
    }

    // Replace chapter/scene decorative dividers with a pause.
    out = out.replaceAll(_dividerRuns, '，');
    // Turn parenthetical asides into comma-delimited phrases for natural cadence.
    out = out.replaceAll(_openParen, '，').replaceAll(_closeParen, '，');
    // Strip decorative quotes and non-spoken symbols that trigger OOV warnings.
    out = out.replaceAll(_decorativeSymbols, '');
    // Normalize repeated ellipses, dashes, and dramatic punctuation into
    // clean model-supported tokens so VITS/Kokoro phonemizers inflect properly.
    out = out.replaceAll(_ellipsisRuns, '…');
    out = out.replaceAll(_emDashRuns, '—');
    out = out.replaceAll(_multiExclam, '！');
    out = out.replaceAll(_multiQuestion, '？');
    // Turn internal line breaks into soft pauses and collapse whitespace.
    out = out.replaceAll(_newlineWhitespace, '，');
    out = out.replaceAll(_multiSpaces, ' ');
    // Collapse redundant adjacent punctuation.
    out = out.replaceAll(_duplicateSoftPunct, '，');
    out = out.replaceAllMapped(_softBeforeHard, (m) => m[1]!);
    out = out.replaceAllMapped(_hardFollowedBySoft, (m) => m[1]!);
    out = out.replaceFirst(_leadingStrayPunct, '');
    out = out.replaceFirst(_trailingSoftPunct, '');
    out = out.trim();

    if (out.isEmpty || !_hasSpeakable.hasMatch(out)) {
      return '';
    }
    return out;
  }

  static String _applyMandarinVariantOverrides(String input) {
    StringBuffer? buffer;
    for (var i = 0; i < input.length; i++) {
      final replacement = _mandarinVariantOverrides[input.codeUnitAt(i)];
      if (replacement != null) {
        buffer ??= StringBuffer(input.substring(0, i));
        buffer.write(replacement);
      } else if (buffer != null) {
        buffer.writeCharCode(input.codeUnitAt(i));
      }
    }
    return buffer?.toString() ?? input;
  }
}

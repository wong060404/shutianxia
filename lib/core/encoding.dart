import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:enough_convert/gbk.dart';

/// Detected text encoding for local TXT and downloaded plain-text books.
enum DetectedEncoding {
  utf8,
  utf8Bom,
  utf16Le,
  utf16Be,
  big5,
  gbk,
  utf8LossyFallback,
}

class DecodedTextResult {
  const DecodedTextResult({required this.text, required this.encoding});

  final String text;
  final DetectedEncoding encoding;
}

const Big5Codec _strictBig5 = Big5Codec(allowInvalid: false);
const GbkCodec _strictGbk = GbkCodec(allowInvalid: false);

/// Decodes raw file bytes supporting UTF-8 (with or without BOM), UTF-16
/// LE/BE, Traditional Chinese Big5, and Simplified Chinese GBK.
DecodedTextResult decodeTextBytes(
  Uint8List bytes, {
  bool preferTraditional = true,
}) {
  if (bytes.isEmpty) {
    return const DecodedTextResult(text: '', encoding: DetectedEncoding.utf8);
  }

  // 1. UTF-8 BOM: EF BB BF
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    final stripped = Uint8List.sublistView(bytes, 3);
    return DecodedTextResult(
      text: utf8.decode(stripped, allowMalformed: true),
      encoding: DetectedEncoding.utf8Bom,
    );
  }

  // 2. UTF-16 LE BOM: FF FE
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return DecodedTextResult(
      text: _decodeUtf16(Uint8List.sublistView(bytes, 2), littleEndian: true),
      encoding: DetectedEncoding.utf16Le,
    );
  }

  // 3. UTF-16 BE BOM: FE FF
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return DecodedTextResult(
      text: _decodeUtf16(Uint8List.sublistView(bytes, 2), littleEndian: false),
      encoding: DetectedEncoding.utf16Be,
    );
  }

  // 4. Strict UTF-8
  try {
    return DecodedTextResult(
      text: utf8.decode(bytes, allowMalformed: false),
      encoding: DetectedEncoding.utf8,
    );
  } on FormatException {
    // Continue to Chinese legacy encoding detection (Big5 / GBK).
  }

  // 5. Try strict Big5 and strict GBK.
  String? big5Text;
  String? gbkText;
  try {
    big5Text = _strictBig5.decode(bytes);
  } on FormatException {
    big5Text = null;
  }
  try {
    gbkText = _strictGbk.decode(bytes);
  } on FormatException {
    gbkText = null;
  }

  if (big5Text != null && gbkText == null) {
    return DecodedTextResult(text: big5Text, encoding: DetectedEncoding.big5);
  }
  if (gbkText != null && big5Text == null) {
    return DecodedTextResult(text: gbkText, encoding: DetectedEncoding.gbk);
  }
  if (big5Text != null && gbkText != null) {
    final big5Score = _chineseReadabilityScore(big5Text);
    final gbkScore = _chineseReadabilityScore(gbkText);
    if (big5Score > gbkScore) {
      return DecodedTextResult(text: big5Text, encoding: DetectedEncoding.big5);
    }
    if (gbkScore > big5Score) {
      return DecodedTextResult(text: gbkText, encoding: DetectedEncoding.gbk);
    }
    return preferTraditional
        ? DecodedTextResult(text: big5Text, encoding: DetectedEncoding.big5)
        : DecodedTextResult(text: gbkText, encoding: DetectedEncoding.gbk);
  }

  // 6. Lossy Big5/GBK fallback before UTF-8 replacement.
  final fallbackCodec = preferTraditional
      ? const Big5Codec(allowInvalid: true)
      : const GbkCodec(allowInvalid: true);
  final decodedFallback = fallbackCodec.decode(bytes);
  if (_replacementCount(decodedFallback) * 10 < decodedFallback.length) {
    return DecodedTextResult(
      text: decodedFallback,
      encoding: preferTraditional
          ? DetectedEncoding.big5
          : DetectedEncoding.gbk,
    );
  }

  return DecodedTextResult(
    text: utf8.decode(bytes, allowMalformed: true),
    encoding: DetectedEncoding.utf8LossyFallback,
  );
}

String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
  final codeUnitCount = bytes.length ~/ 2;
  final data = ByteData.sublistView(bytes);
  final units = Uint16List(codeUnitCount);
  final endian = littleEndian ? Endian.little : Endian.big;
  for (var i = 0; i < codeUnitCount; i++) {
    units[i] = data.getUint16(i * 2, endian);
  }
  return String.fromCharCodes(units);
}

/// Scores decoded Chinese text by penalizing rare/control/private-use runes
/// and rewarding high-frequency Chinese characters & punctuation.
int _chineseReadabilityScore(String text) {
  const commonRunes =
      '的一是不了人我在有他這这个們们中來来上大為为和國国地到以說说時时要就出會会可也你對对生能而子那得於于著着下自之年過过發发後后作裡里用道行所然家種种事成方多經经麼么去法學学如都同現现當当沒没動动面起看定天分還还進进好小部其些主樣样理心她本前開开但因只從从想實实日軍军者意無无力它與与長长把機机十民第公此已工使情明性知全三又關关點点正業业外將将兩两高間间由問问很最重並并物手應应戰战向頭头文體体政美相見见被利什二等產产或新己制身果加西斯月話话合回特代內内信表化老給给世位次度門门任常先海通教兒儿原東东聲声提立及比員员解水名真論论處处走義义各入幾几口認认條条平氣气題题活爾尔更別别打女變变四神總总何電电數数安少報报才結结反受目太量再感建務务做接必場场件計计管期市直德資资命山金指克許许統统區区保至隊队形社便空決决治展馬马科司五基眼書书非則则聽听白卻却界達达光放強强即像難难且權权思王象完設设式色路記记南品住告類类求據据程北邊边死張张該该交規规萬万取拉格望覺觉術术領领共確确傳传師师觀观清今切院讓让識识候帶带導导爭争運运笑飛飞風风步改收根干造言聯联持組组每濟济車车親亲極极林服快辦办議议往元英士證证近失轉转夫令準准布始怎呢存未遠远叫台單单影具羅罗字愛爱擊击流備备兵連连調调深商算質质團团集百需價价花黨党華华城石級级整浪。，！？：「」『』“”、；（）';

  var score = 0;
  final sample = text.length > 4000 ? text.substring(0, 4000) : text;
  for (final rune in sample.runes) {
    if (rune == 0xFFFD ||
        (rune < 0x20 && rune != 0x0A && rune != 0x0D && rune != 0x09)) {
      score -= 10;
    } else if (rune >= 0xE000 && rune <= 0xF8FF) {
      // Private use area -> strong sign of wrong codec.
      score -= 8;
    } else if (commonRunes.contains(String.fromCharCode(rune))) {
      score += 4;
    } else if (rune >= 0x4E00 && rune <= 0x9FFF) {
      score += 1;
    }
  }
  return score;
}

int _replacementCount(String text) {
  var count = 0;
  for (final unit in text.codeUnits) {
    if (unit == 0xFFFD) {
      count++;
    }
  }
  return count;
}

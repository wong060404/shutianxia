import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:enough_convert/gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/core/encoding.dart';
import 'package:shutianxia/core/html_text.dart';
import 'package:shutianxia/core/text_utils.dart';

Uint8List _encodeUtf16(String text, {required bool littleEndian}) {
  final units = text.codeUnits;
  final bytes = Uint8List(2 + units.length * 2);
  bytes[0] = littleEndian ? 0xFF : 0xFE;
  bytes[1] = littleEndian ? 0xFE : 0xFF;
  final data = ByteData.sublistView(bytes);
  final endian = littleEndian ? Endian.little : Endian.big;
  for (var i = 0; i < units.length; i++) {
    data.setUint16(2 + i * 2, units[i], endian);
  }
  return bytes;
}

void main() {
  group('decodeTextBytes (Multi-Encoding Chinese)', () {
    test('decodes UTF-8 and strips UTF-8 BOM cleanly', () {
      const sample = '書天下：繁體與简体中文測試。';
      final utf8Bytes = Uint8List.fromList(utf8.encode(sample));
      final res1 = decodeTextBytes(utf8Bytes);
      expect(res1.encoding, DetectedEncoding.utf8);
      expect(res1.text, sample);

      final bomBytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8Bytes]);
      final res2 = decodeTextBytes(bomBytes);
      expect(res2.encoding, DetectedEncoding.utf8Bom);
      expect(res2.text, sample);
    });

    test('decodes UTF-16 LE and UTF-16 BE with BOM', () {
      const sample = '第一回 宴桃園豪傑三結義';
      final le = decodeTextBytes(_encodeUtf16(sample, littleEndian: true));
      expect(le.encoding, DetectedEncoding.utf16Le);
      expect(le.text, sample);

      final be = decodeTextBytes(_encodeUtf16(sample, littleEndian: false));
      expect(be.encoding, DetectedEncoding.utf16Be);
      expect(be.text, sample);
    });

    test('detects and decodes Traditional Chinese Big5 accurately', () {
      const traditional = '話說天下大勢，分久必合，合久必分。週末七國分爭，并入於秦。及秦滅之後，楚、漢分爭，又并入於漢。';
      final big5Bytes = Uint8List.fromList(
        const Big5Codec().encode(traditional),
      );
      final result = decodeTextBytes(big5Bytes, preferTraditional: true);

      expect(result.encoding, DetectedEncoding.big5);
      expect(result.text, traditional);
    });

    test('detects and decodes Simplified Chinese GBK accurately', () {
      const simplified =
          '话说天下大势，分久必合，合久必分。周末七国分争，并入于秦。及秦灭之后，楚、汉分争，又并入于汉。我们在这里阅读经典文学。';
      final gbkBytes = Uint8List.fromList(const GbkCodec().encode(simplified));
      final result = decodeTextBytes(gbkBytes, preferTraditional: true);

      expect(result.encoding, DetectedEncoding.gbk);
      expect(result.text, simplified);
    });
  });

  group('extractGutenbergBoilerplate & htmlToPlainText', () {
    test(
      'strips PG header/footer from body while preserving licenseNotice',
      () {
        const raw = '''
The Project Gutenberg eBook of Three Kingdoms
This eBook is for the use of anyone anywhere in the United States.
*** START OF THE PROJECT GUTENBERG EBOOK THREE KINGDOMS ***

第一回 宴桃園豪傑三結義
滾滾長江東逝水，浪花淘盡英雄。

*** END OF THE PROJECT GUTENBERG EBOOK THREE KINGDOMS ***
Full Project Gutenberg License terms apply.
''';

        final extracted = extractGutenbergBoilerplate(raw);
        expect(extracted.cleanText, startsWith('第一回 宴桃園豪傑三結義'));
        expect(extracted.cleanText, isNot(contains('Project Gutenberg')));
        expect(extracted.licenseNotice, isNotNull);
        expect(
          extracted.licenseNotice,
          contains('Full Project Gutenberg License terms apply.'),
        );
        expect(
          extracted.licenseNotice,
          contains('The Project Gutenberg eBook of Three Kingdoms'),
        );
      },
    );

    test(
      'sanitizes HTML scripts/styles/nav and keeps paragraph boundaries',
      () {
        const html = '''
<html>
  <head>
    <title>第一章 啟程</title>
    <style>body { color: red; }</style>
  </head>
  <body>
    <nav>目錄導覽</nav>
    <h1>第一章 啟程</h1>
    <p>第一段正文內容。</p>
    <script>alert('xss')</script>
    <p>第二段&amp;實體解碼。</p>
  </body>
</html>
''';

        expect(extractHtmlTitle(html), '第一章 啟程');
        final plain = htmlToPlainText(html);
        expect(plain, contains('第一段正文內容。'));
        expect(plain, contains('第二段&實體解碼。'));
        expect(plain, isNot(contains('alert')));
        expect(plain, isNot(contains('目錄導覽')));
        expect(plain, isNot(contains('color: red')));
      },
    );
  });
}

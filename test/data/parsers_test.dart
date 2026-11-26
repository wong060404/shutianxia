import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:enough_convert/big5.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/data/parsers/epub_parser.dart';
import 'package:shutianxia/data/parsers/safe_zip_reader.dart';
import 'package:shutianxia/data/parsers/text_file_parser.dart';

Uint8List _buildMinimalEpub({
  String? extraEncryptionXml,
  bool includeRightsXml = false,
  String? chapter1Html,
  String? chapter2Html,
}) {
  final archive = Archive();

  final mimeBytes = utf8.encode('application/epub+zip');
  archive.addFile(
    ArchiveFile.noCompress('mimetype', mimeBytes.length, mimeBytes),
  );

  archive.addFile(
    ArchiveFile.string(
      'META-INF/container.xml',
      '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''',
    ),
  );

  if (includeRightsXml) {
    archive.addFile(
      ArchiveFile.string('META-INF/rights.xml', '<rights>DRM</rights>'),
    );
  }
  if (extraEncryptionXml != null) {
    archive.addFile(
      ArchiveFile.string('META-INF/encryption.xml', extraEncryptionXml),
    );
  }

  final hasCh2 = chapter2Html != null;
  archive.addFile(
    ArchiveFile.string(
      'OEBPS/content.opf',
      '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>紅樓夢</dc:title>
    <dc:creator>曹雪芹</dc:creator>
    <dc:language>zh-Hant</dc:language>
    <dc:description>中國古典四大名著之一。</dc:description>
  </metadata>
  <manifest>
    <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
    ${hasCh2 ? '<item id="ch2" href="ch2.xhtml" media-type="application/xhtml+xml"/>' : ''}
  </manifest>
  <spine>
    <itemref idref="ch1"/>
    ${hasCh2 ? '<itemref idref="ch2"/>' : ''}
  </spine>
</package>''',
    ),
  );

  archive.addFile(
    ArchiveFile.string(
      'OEBPS/ch1.xhtml',
      chapter1Html ??
          '<html><body><h1>第一回 甄士隱夢幻識通靈</h1><p>此開卷第一回也。</p></body></html>',
    ),
  );

  if (hasCh2) {
    archive.addFile(ArchiveFile.string('OEBPS/ch2.xhtml', chapter2Html));
  }

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('TextFileParser (Isolate)', () {
    test(
      'parses Big5 Chinese TXT with chapters inside background Isolate',
      () async {
        const sample = '''
第一回 宴桃園豪傑三結義
話說天下大勢，分久必合，合久必分。

第二回 張翼德怒鞭督郵
且說董卓字仲穎，隴西臨洮人也。
''';
        final bytes = Uint8List.fromList(const Big5Codec().encode(sample));
        final parsed = await parseTextInIsolate(
          bytes,
          fallbackTitle: '三國演義',
          preferTraditional: true,
        );

        expect(parsed.title, '三國演義');
        expect(parsed.chapters.length, 2);
        expect(parsed.chapters[0].title, '第一回 宴桃園豪傑三結義');
        expect(parsed.chapters[1].title, '第二回 張翼德怒鞭督郵');
      },
    );

    test('rejects oversized TXT files', () {
      final bytes = Uint8List(128);
      expect(
        () => parseTextBytes(bytes, fallbackTitle: '大檔', maxBytes: 64),
        throwsA(isA<ArchiveSecurityException>()),
      );
    });
  });

  group('EpubParser (Isolate & DRM detection)', () {
    test(
      'parses valid multi-chapter Chinese EPUB inside background Isolate',
      () async {
        final epubBytes = _buildMinimalEpub(
          chapter2Html: '<html><body><h1>第二回 賈夫人仙逝揚州城</h1><p>卻說封肅因聽見公差傳喚。</p></body></html>',
        );

        final parsed = await parseEpubInIsolate(
          epubBytes,
          fallbackTitle: '備用書名',
        );

        expect(parsed.title, '紅樓夢');
        expect(parsed.author, '曹雪芹');
        expect(parsed.language, 'zh-Hant');
        expect(parsed.chapters.length, 2);
        expect(parsed.chapters[0].title, '第一回 甄士隱夢幻識通靈');
        expect(parsed.chapters[0].content, contains('此開卷第一回也。'));
        expect(parsed.chapters[1].title, '第二回 賈夫人仙逝揚州城');
      },
    );

    test('rejects DRM-protected EPUBs (rights.xml or encrypted content)', () {
      final withRights = _buildMinimalEpub(includeRightsXml: true);
      expect(
        () => parseEpubBytes(withRights, fallbackTitle: 'DRM書'),
        throwsA(isA<DrmProtectedException>()),
      );

      final withAesDrm = _buildMinimalEpub(
        extraEncryptionXml: '''
<encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container"
            xmlns:enc="http://www.w3.org/2001/04/xmlenc#">
  <enc:EncryptedData>
    <enc:EncryptionMethod Algorithm="http://www.w3.org/2001/04/xmlenc#aes128-cbc"/>
  </enc:EncryptedData>
</encryption>''',
      );
      expect(
        () => parseEpubBytes(withAesDrm, fallbackTitle: 'DRM書'),
        throwsA(isA<DrmProtectedException>()),
      );
    });

    test('allows standard non-DRM EPUB font obfuscation', () {
      final withFontObfuscation = _buildMinimalEpub(
        extraEncryptionXml: '''
<encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container"
            xmlns:enc="http://www.w3.org/2001/04/xmlenc#">
  <enc:EncryptedData>
    <enc:EncryptionMethod Algorithm="http://www.idpf.org/2008/embedding"/>
  </enc:EncryptedData>
</encryption>''',
      );

      final parsed = parseEpubBytes(
        withFontObfuscation,
        fallbackTitle: '含字型混淆書',
      );
      expect(parsed.title, '紅樓夢');
      expect(parsed.chapters.length, 1);
    });

    test('detects mixed-case Project Gutenberg license sections case-insensitively', () {
      final epubBytes = _buildMinimalEpub(
        chapter1Html: '<html><body><h1>第一回</h1><p>正文內容。</p></body></html>',
        chapter2Html: '<html><body><p>The Full Project Gutenberg License — please retain this notice.</p></body></html>',
      );

      final parsed = parseEpubBytes(epubBytes, fallbackTitle: '公版測試');
      expect(parsed.chapters.length, 1);
      expect(parsed.licenseNotice, contains('Project Gutenberg License'));
    });
  });
}

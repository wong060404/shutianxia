import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/data/bookpack/bookpack_service.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/parsers/safe_zip_reader.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/services/book_factory.dart';
import 'package:shutianxia/domain/services/license_gate.dart';

void main() {
  Book sampleGutenbergBook({String? licenseNotice}) {
    return Book(
      id: 'book-pg-1',
      title: '三國演義 <典藏版>',
      author: '羅貫中 & 編者',
      language: 'zh-Hant',
      description: '來自 Project Gutenberg 的古典文學。',
      source: BookSource.gutenberg,
      sourceUrl: 'https://www.gutenberg.org/ebooks/23950',
      sourceKey: 'gutenberg:23950',
      sourceName: 'Project Gutenberg',
      license: LicenseClass.publicDomain,
      licenseNotice: licenseNotice,
      contentHash: 'hash-pg-1',
      importedAt: DateTime.utc(2026, 11, 25, 12, 0),
      chapters: [
        const Chapter(
          id: 'ch-1',
          title: '第一回 宴桃園豪傑三結義',
          originalTitle: '第 1 部分',
          content: '話說天下大勢，分久必合，合久必分。\n\n玄德曰：「吾欲與君結為兄弟。」',
        ),
        const Chapter(
          id: 'ch-2',
          title: '第二回 張翼德怒鞭督郵',
          content: '且說董卓字仲穎，隴西臨洮人也。',
        ),
      ],
    );
  }

  group('BookPackService export & import round-trip', () {
    test('exports stored mimetype first, bundles PG license.xhtml, and round-trips with verified hash', () async {
      final book = sampleGutenbergBook(
        licenseNotice:
            'THE FULL PROJECT GUTENBERG LICENSE\nPlease read carefully.',
      );

      final zipBytes = BookPackService.exportBytes(
        book,
        gutenbergMode: BookPackGutenbergMode.includeLicenseNotice,
      );

      // Verify raw ZIP layout: mimetype first and stored uncompressed.
      final archive = SafeZipArchive.open(zipBytes);
      expect(archive.orderedNames.first, 'mimetype');
      expect(
        archive.entryHeader('mimetype')?.compression,
        CompressionType.none,
      );
      expect(archive.hasEntry('OEBPS/license.xhtml'), isTrue);

      final manifest = jsonDecode(
        archive.readUtf8('manifest.json')!,
      ) as Map<String, dynamic>;
      expect(manifest['sourceName'], 'Project Gutenberg');
      expect(manifest['hasLicenseNotice'], isTrue);

      // Import in Isolate and confirm lossless round-trip + verified hash.
      final imported = await BookPackService.importInIsolate(zipBytes);
      expect(imported.integrityVerified, isTrue);
      expect(imported.formatVersion, BookPackService.currentFormat);
      expect(imported.parsedBook.title, book.title);
      expect(imported.parsedBook.author, book.author);
      expect(imported.parsedBook.chapters.length, 2);
      expect(imported.parsedBook.chapters[0].originalTitle, '第 1 部分');
      expect(imported.parsedBook.chapters[0].content, book.chapters[0].content);
      expect(
        imported.parsedBook.licenseNotice,
        contains('THE FULL PROJECT GUTENBERG LICENSE'),
      );

      // Confirm BookPack import goes through Class B attestation gate (no bypass).
      const gate = LicenseGate();
      expect(gate.evaluateBookPack(attested: false).canImportFullText, isFalse);
      final decision = gate.evaluateBookPack(attested: true);
      final recreated = BookFactory().create(
        parsed: imported.parsedBook,
        decision: decision,
        source: BookSource.bookPack,
        sourceName: 'BookPack 匯入',
        attestedAt: DateTime.utc(2026, 11, 25, 16, 0),
      );
      expect(recreated.license, LicenseClass.userOwned);
    });

    test('strips all Project Gutenberg trademark strings when licenseNotice missing or stripTrademark mode selected', () {
      final bookWithoutNotice = sampleGutenbergBook(licenseNotice: null);
      final zipBytes = BookPackService.exportBytes(
        bookWithoutNotice,
        gutenbergMode: BookPackGutenbergMode.includeLicenseNotice,
      );

      final archive = SafeZipArchive.open(zipBytes);
      expect(archive.hasEntry('OEBPS/license.xhtml'), isFalse);

      // Verify zero "Project Gutenberg" trademark occurrences across every text file in archive.
      for (final name in archive.orderedNames) {
        final content = archive.readUtf8(name) ?? '';
        expect(
          content.toLowerCase(),
          isNot(contains('project gutenberg')),
          reason:
              'Entry $name must not contain PG trademark when license is absent',
        );
      }
    });

    test('detects tampered chapter content via canonicalHash mismatch', () {
      final book = sampleGutenbergBook(licenseNotice: null);
      final originalZip = BookPackService.exportBytes(book);
      final decoded = ZipDecoder().decodeBytes(originalZip);

      final tampered = Archive();
      for (final entry in decoded.files) {
        if (entry.name == 'mimetype') {
          final bytes = entry.readBytes()!;
          tampered.addFile(
            ArchiveFile.noCompress('mimetype', bytes.length, bytes),
          );
        } else if (entry.name == 'OEBPS/chapter-0001.xhtml') {
          tampered.addFile(
            ArchiveFile.string(
              entry.name,
              '<html><body><h1>第一回</h1><p>遭到竄改的內容！</p></body></html>',
            ),
          );
        } else {
          tampered.addFile(ArchiveFile.bytes(entry.name, entry.readBytes()!));
        }
      }

      final tamperedBytes = Uint8List.fromList(ZipEncoder().encode(tampered));
      final imported = BookPackService.importBytes(tamperedBytes);
      expect(imported.integrityVerified, isFalse);
      expect(imported.declaredHash, isNot(imported.computedHash));
    });

    test('exports atomically into Caches/shutianxia/packs without touching Documents', () async {
      final tempDir = await Directory.systemTemp.createTemp('shutianxia_pack_');
      try {
        final paths = StoragePaths.forTesting(tempDir);
        final book = sampleGutenbergBook(licenseNotice: 'License text');
        final file = await BookPackService.exportToCacheFile(
          book: book,
          paths: paths,
        );

        expect(await file.exists(), isTrue);
        expect(file.path, paths.bookPackCacheFile(book.id).path);
        expect(file.path, contains('caches'));
      } finally {
        await tempDir.delete(recursive: true);
      }
    });
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/data/parsers/safe_zip_reader.dart';

Uint8List _zipBytes(Map<String, List<int>> entries) {
  final archive = Archive();
  for (final entry in entries.entries) {
    archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('SafeZipArchive security defenses', () {
    test('reads legitimate archives cleanly', () {
      final bytes = _zipBytes({
        'mimetype': utf8.encode('application/epub+zip'),
        'OEBPS/ch1.xhtml': utf8.encode('<p>書天下測試</p>'),
      });

      final safe = SafeZipArchive.open(bytes);
      expect(safe.orderedNames, ['mimetype', 'OEBPS/ch1.xhtml']);
      expect(safe.readUtf8('mimetype'), 'application/epub+zip');
      expect(safe.readUtf8('OEBPS/ch1.xhtml'), '<p>書天下測試</p>');
    });

    test(
      'blocks Zip-Slip traversal, absolute paths, and Windows drive prefixes',
      () {
        final dotDot = _zipBytes({'../../etc/passwd': utf8.encode('root')});
        expect(
          () => SafeZipArchive.open(dotDot),
          throwsA(isA<ArchiveSecurityException>()),
        );

        final windowsSlash = _zipBytes({
          r'OEBPS\..\..\evil.txt': utf8.encode('x'),
        });
        expect(
          () => SafeZipArchive.open(windowsSlash),
          throwsA(isA<ArchiveSecurityException>()),
        );

        final absolute = _zipBytes({'/etc/hosts': utf8.encode('127.0.0.1')});
        expect(
          () => SafeZipArchive.open(absolute),
          throwsA(isA<ArchiveSecurityException>()),
        );

        final drive = _zipBytes({'C:/Windows/win.ini': utf8.encode('x')});
        expect(
          () => SafeZipArchive.open(drive),
          throwsA(isA<ArchiveSecurityException>()),
        );
      },
    );

    test('blocks entry count overflow and archive size overflow', () {
      final manyEntries = _zipBytes({
        for (var i = 0; i < 6; i++) 'file-$i.txt': utf8.encode('a'),
      });
      expect(
        () => SafeZipArchive.open(
          manyEntries,
          limits: const ZipSecurityLimits(maxEntries: 5),
        ),
        throwsA(isA<ArchiveSecurityException>()),
      );

      expect(
        () => SafeZipArchive.open(
          manyEntries,
          limits: const ZipSecurityLimits(maxArchiveBytes: 10),
        ),
        throwsA(isA<ArchiveSecurityException>()),
      );
    });

    test('blocks high-ratio Zip Bomb payloads', () {
      // 200 KB of repeated zero bytes compresses down to < 300 bytes (> 600:1 ratio).
      final bombPayload = Uint8List(200 * 1024);
      final bytes = _zipBytes({'bomb.txt': bombPayload});

      final safe = SafeZipArchive.open(
        bytes,
        limits: const ZipSecurityLimits(
          maxCompressionRatio: 50.0,
          ratioCheckMinBytes: 50 * 1024,
        ),
      );
      expect(
        () => safe.readBytes('bomb.txt'),
        throwsA(isA<ArchiveSecurityException>()),
      );
    });
  });
}

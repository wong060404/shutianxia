import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Thrown when an EPUB or BookPack ZIP archive violates security invariants
/// (oversized archive, Zip-Slip path traversal, symlink, or Zip Bomb).
class ArchiveSecurityException implements Exception {
  const ArchiveSecurityException(this.message);

  final String message;

  @override
  String toString() => 'ArchiveSecurityException: $message';
}

/// Configurable bounds protecting device memory and sandbox integrity against
/// malformed or malicious archives.
class ZipSecurityLimits {
  const ZipSecurityLimits({
    this.maxArchiveBytes = 200 * 1024 * 1024,
    this.maxEntries = 20000,
    this.maxSingleEntryBytes = 50 * 1024 * 1024,
    this.maxTotalUncompressedBytes = 500 * 1024 * 1024,
    this.maxCompressionRatio = 100.0,
    this.ratioCheckMinBytes = 10 * 1024 * 1024,
  });

  final int maxArchiveBytes;
  final int maxEntries;
  final int maxSingleEntryBytes;
  final int maxTotalUncompressedBytes;
  final double maxCompressionRatio;
  final int ratioCheckMinBytes;

  static const ZipSecurityLimits standard = ZipSecurityLimits();
}

/// Read-only, security-checked view over a ZIP archive (EPUB or BookPack).
class SafeZipArchive {
  SafeZipArchive._({
    required this.orderedNames,
    required Map<String, ArchiveFile> filesByNormalizedName,
    required this.limits,
  }) : _files = filesByNormalizedName;

  final List<String> orderedNames;
  final Map<String, ArchiveFile> _files;
  final ZipSecurityLimits limits;
  int _decompressedTotal = 0;

  /// Decodes and validates archive metadata (paths, symlinks, entry count,
  /// declared sizes) before any entry payload is decompressed.
  static SafeZipArchive open(
    Uint8List bytes, {
    ZipSecurityLimits limits = ZipSecurityLimits.standard,
  }) {
    if (bytes.isEmpty) {
      throw const FormatException('Archive bytes are empty');
    }
    if (bytes.length > limits.maxArchiveBytes) {
      throw ArchiveSecurityException(
        '檔案大小超過上限（${limits.maxArchiveBytes} bytes）。',
      );
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: false);
    } catch (error) {
      throw FormatException('無法解析 ZIP 壓縮檔：$error');
    }

    if (archive.length > limits.maxEntries) {
      throw ArchiveSecurityException('壓縮檔項目數超過安全上限（${limits.maxEntries}）。');
    }

    final orderedNames = <String>[];
    final files = <String, ArchiveFile>{};
    var declaredTotal = 0;

    for (final entry in archive.files) {
      if (entry.isSymbolicLink || entry.isHardLink) {
        throw ArchiveSecurityException('壓縮檔包含不允許的符號連結：${entry.name}');
      }
      final safeName = _validateAndNormalizePath(entry.name);
      if (entry.isDirectory) {
        continue;
      }

      if (entry.size < 0 || entry.size > limits.maxSingleEntryBytes) {
        throw ArchiveSecurityException('單一壓縮項目超過大小上限：$safeName');
      }
      declaredTotal += entry.size;
      if (declaredTotal > limits.maxTotalUncompressedBytes) {
        throw ArchiveSecurityException('壓縮檔解壓後總大小超過安全上限（疑為 Zip Bomb）。');
      }

      orderedNames.add(safeName);
      files[safeName] = entry;
    }

    return SafeZipArchive._(
      orderedNames: List<String>.unmodifiable(orderedNames),
      filesByNormalizedName: files,
      limits: limits,
    );
  }

  /// Returns true if an entry exists (case-sensitive normalized path).
  bool hasEntry(String path) => _files.containsKey(_normalizeLookup(path));

  /// Looks up the first entry matching [path] case-insensitively.
  String? findEntryCaseInsensitive(String path) {
    final target = _normalizeLookup(path).toLowerCase();
    for (final name in orderedNames) {
      if (name.toLowerCase() == target) {
        return name;
      }
    }
    return null;
  }

  /// Returns raw [ArchiveFile] header metadata (for example checking stored
  /// compression on BookPack's `mimetype`).
  ArchiveFile? entryHeader(String path) => _files[_normalizeLookup(path)];

  /// Safely decompresses and returns bytes for [path], enforcing single-entry,
  /// total uncompressed, and compression-ratio Zip Bomb checks on the actual
  /// inflated bytes.
  Uint8List? readBytes(String path) {
    final key = _normalizeLookup(path);
    final entry = _files[key];
    if (entry == null) {
      return null;
    }

    final compressedSize = entry.rawContent?.length ?? 0;
    final bytes = entry.readBytes();
    if (bytes == null) {
      return Uint8List(0);
    }

    if (bytes.length > limits.maxSingleEntryBytes) {
      throw ArchiveSecurityException('解壓項目實際大小超過上限：$key');
    }
    _decompressedTotal += bytes.length;
    if (_decompressedTotal > limits.maxTotalUncompressedBytes) {
      throw ArchiveSecurityException('累計解壓大小超過安全上限（疑為 Zip Bomb）。');
    }

    if (bytes.length >= limits.ratioCheckMinBytes) {
      final denom = compressedSize <= 0 ? 1 : compressedSize;
      final ratio = bytes.length / denom;
      if (ratio > limits.maxCompressionRatio) {
        throw ArchiveSecurityException(
          '壓縮比異常（${ratio.toStringAsFixed(1)}:1），已基於安全原因中止解壓：$key',
        );
      }
    }

    return bytes;
  }

  String? readUtf8(String path) {
    final bytes = readBytes(path);
    if (bytes == null) {
      return null;
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static String _normalizeLookup(String raw) {
    var normalized = raw.replaceAll('\\', '/').trim();
    while (normalized.startsWith('./')) {
      normalized = normalized.substring(2);
    }
    return normalized;
  }

  static String _validateAndNormalizePath(String rawName) {
    if (rawName.isEmpty) {
      throw const ArchiveSecurityException('壓縮檔包含空白路徑名稱。');
    }
    for (final unit in rawName.codeUnits) {
      if (unit < 0x20 || unit == 0x7F) {
        throw ArchiveSecurityException('壓縮檔路徑包含不合法控制字元：$rawName');
      }
    }
    if (rawName.startsWith('/') || rawName.startsWith('\\')) {
      throw ArchiveSecurityException('壓縮檔路徑不允許絕對路徑：$rawName');
    }
    // Reject Windows drive letter prefixes (e.g. C:\foo or C:/foo).
    if (rawName.length >= 2 && rawName.codeUnitAt(1) == 0x3A) {
      throw ArchiveSecurityException('壓縮檔路徑不允許磁碟機前綴：$rawName');
    }

    final normalized = rawName.replaceAll('\\', '/');
    final segments = normalized.split('/');
    for (final segment in segments) {
      if (segment == '..') {
        throw ArchiveSecurityException('偵測到路徑穿越（Zip-Slip）：$rawName');
      }
    }

    var clean = normalized;
    while (clean.startsWith('./')) {
      clean = clean.substring(2);
    }
    return clean;
  }
}

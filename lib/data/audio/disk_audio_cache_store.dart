import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../domain/services/audiobook_interfaces.dart';
import '../local/ios_backup_control.dart';
import '../local/storage_paths.dart';

/// Disk-backed [AudioCacheStore] storing synthesized TTS clips under
/// `Caches/shutianxia/audio/<bookId>/` with automatic iOS iCloud backup
/// exclusion and a 300 MB LRU eviction budget.
class DiskAudioCacheStore implements AudioCacheStore {
  DiskAudioCacheStore({
    required this._paths,
    this._backupControl,
    this.maxCacheBytes = defaultMaxCacheBytes,
  });

  static const int defaultMaxCacheBytes = 300 * 1024 * 1024; // 300 MB

  final StoragePaths _paths;
  final BackupExclusionControl? _backupControl;
  final int maxCacheBytes;
  bool _dirExcluded = false;

  /// Deterministically computes a filesystem-safe cache key from engine,
  /// speaker/voice ID, rate/pitch, and text payload.
  static String buildCacheKey({
    required String engineId,
    required String voiceId,
    required double playbackRate,
    required double pitch,
    required String text,
  }) {
    final payload =
        '$engineId|$voiceId|${playbackRate.toStringAsFixed(2)}|${pitch.toStringAsFixed(2)}|$text';
    return sha256.convert(utf8.encode(payload)).toString().substring(0, 32);
  }

  String _extensionForMime(String mimeType) {
    final lower = mimeType.toLowerCase();
    if (lower.contains('wav')) return '.wav';
    if (lower.contains('opus')) return '.opus';
    if (lower.contains('aac') || lower.contains('m4a')) return '.m4a';
    return '.mp3';
  }

  String _sanitizeSegment(String value) {
    return value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  Future<void> _ensureExcluded() async {
    if (_dirExcluded) {
      return;
    }
    await _paths.audioCacheDir.create(recursive: true);
    final control = _backupControl;
    if (control != null) {
      await control.setExcludedFromBackup(
        _paths.audioCacheDir.path,
        excluded: true,
      );
    }
    _dirExcluded = true;
  }

  @override
  Future<String?> getCachedClipPath({
    required String bookId,
    required String chapterId,
    required String cacheKey,
  }) async {
    final safeBook = _sanitizeSegment(bookId);
    final safeChapter = _sanitizeSegment(chapterId);
    final safeKey = _sanitizeSegment(cacheKey);
    final chapterDir = Directory(
      p.join(_paths.audioCacheDir.path, safeBook, safeChapter),
    );
    if (!await chapterDir.exists()) {
      return null;
    }
    for (final ext in const ['.wav', '.mp3', '.m4a', '.opus']) {
      final candidate = File(p.join(chapterDir.path, '$safeKey$ext'));
      if (await candidate.exists()) {
        final len = await candidate.length();
        if (len > 44) {
          // Touch modification time to support LRU eviction cleanly.
          try {
            await candidate.setLastModified(DateTime.now().toUtc());
          } catch (_) {}
          return candidate.path;
        }
      }
    }
    return null;
  }

  @override
  Future<String> putCachedClip({
    required String bookId,
    required String chapterId,
    required String cacheKey,
    required SynthesizedAudioChunk chunk,
  }) async {
    await _ensureExcluded();
    final safeBook = _sanitizeSegment(bookId);
    final safeChapter = _sanitizeSegment(chapterId);
    final safeKey = _sanitizeSegment(cacheKey);
    final chapterDir = Directory(
      p.join(_paths.audioCacheDir.path, safeBook, safeChapter),
    );
    await chapterDir.create(recursive: true);

    await _evictIfNeeded(incomingBytes: chunk.bytes.length);

    final ext = _extensionForMime(chunk.mimeType);
    final targetFile = File(p.join(chapterDir.path, '$safeKey$ext'));
    final tempFile = File('${targetFile.path}.tmp');
    await tempFile.writeAsBytes(chunk.bytes, flush: true);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    await tempFile.rename(targetFile.path);
    return targetFile.path;
  }

  @override
  Future<void> clearBookAudioCache(String bookId) async {
    final safeBook = _sanitizeSegment(bookId);
    final bookDir = Directory(p.join(_paths.audioCacheDir.path, safeBook));
    if (await bookDir.exists()) {
      await bookDir.delete(recursive: true);
    }
  }

  /// Removes a single corrupted or unreadable clip file safely.
  Future<void> deleteClipAtPath(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<int> computeTotalCacheBytes() async {
    if (!await _paths.audioCacheDir.exists()) {
      return 0;
    }
    var total = 0;
    await for (final entity in _paths.audioCacheDir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  Future<void> clearAllCache() async {
    if (await _paths.audioCacheDir.exists()) {
      await _paths.audioCacheDir.delete(recursive: true);
    }
    _dirExcluded = false;
  }

  Future<void> _evictIfNeeded({required int incomingBytes}) async {
    if (maxCacheBytes <= 0 || !await _paths.audioCacheDir.exists()) {
      return;
    }
    final entries = <({File file, int size, DateTime modified})>[];
    var totalBytes = 0;
    await for (final entity in _paths.audioCacheDir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File) {
        try {
          final stat = await entity.stat();
          totalBytes += stat.size;
          entries.add((file: entity, size: stat.size, modified: stat.modified));
        } catch (_) {}
      }
    }

    if (totalBytes + incomingBytes <= maxCacheBytes) {
      return;
    }

    // Evict oldest clips down to 80% budget so repeated synthesis doesn't thrash.
    final targetBudget = (maxCacheBytes * 0.8).round();
    entries.sort((a, b) => a.modified.compareTo(b.modified));
    var currentTotal = totalBytes + incomingBytes;
    for (final entry in entries) {
      if (currentTotal <= targetBudget) {
        break;
      }
      try {
        await entry.file.delete();
        currentTotal -= entry.size;
      } catch (_) {}
    }
  }
}

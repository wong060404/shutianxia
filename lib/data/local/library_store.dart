import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:uuid/uuid.dart';

import '../../domain/models/book.dart';
import '../../domain/models/schema_version.dart';
import '../../domain/services/chapterizer.dart';
import 'atomic_json_file.dart';
import 'ios_backup_control.dart';
import 'storage_paths.dart';
import 'write_queue.dart';

const Uuid _storeUuid = Uuid();

/// Persists `library.json` (versioned [BookSummary] index) and individual
/// full [Book] files partitioned cleanly by backup policy.
class LibraryStore {
  LibraryStore({required this.paths, BackupExclusionControl? backupControl})
    : _backupControl = backupControl ?? const PlatformBackupExclusionControl();

  final StoragePaths paths;
  final BackupExclusionControl _backupControl;

  Future<void> initialize() => paths.ensureDirectories(_backupControl);

  /// Loads all book summaries from `library.json`.
  ///
  /// Supports both schemaVersion v1 object envelope and legacy v0 bare list.
  /// Throws [SchemaVersionTooNewException] if created by a newer app version.
  Future<List<BookSummary>> loadSummaries() async {
    final decoded = await readJsonFile(paths.libraryFile);
    if (decoded == null) {
      return const [];
    }

    final List<dynamic> rawList;
    if (decoded is List) {
      // Legacy v0 bare JSON array migration path.
      rawList = decoded;
    } else if (decoded is Map<String, dynamic>) {
      validateSchemaVersion(decoded['schemaVersion']);
      rawList = (decoded['books'] as List<dynamic>?) ?? const [];
    } else {
      throw const FormatException('Invalid library.json structure');
    }

    return rawList
        .map((e) => BookSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Atomically persists the library summary index with `schemaVersion: 1`.
  Future<void> saveSummaries(List<BookSummary> summaries) async {
    final payload = {
      'schemaVersion': currentSchemaVersion,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'books': summaries.map((s) => s.toJson()).toList(),
    };
    await writeJsonAtomic(paths.libraryFile, payload);
  }

  /// Persists full [Book] JSON to the compliant partition and marks A-class
  /// public-domain files excluded from iOS iCloud backup.
  ///
  /// Performs `toJson`, `jsonEncode`, temp file write, and atomic rename inside
  /// a background Isolate so 50–200 MB books never stall the main UI isolate.
  Future<void> saveBook(Book book) async {
    final file = paths.bookFileForLicense(book.id, book.license);
    final targetPath = file.path;
    final tmpPath = '$targetPath.${_storeUuid.v4()}.tmp';
    final isWindows = Platform.isWindows;

    await WriteQueue.enqueue(targetPath, () async {
      await Isolate.run<void>(() {
        final target = File(targetPath);
        target.parent.createSync(recursive: true);
        final tmp = File(tmpPath);
        try {
          final encoded = jsonEncode(book.toJson());
          tmp.writeAsStringSync(encoded, flush: true);
          if (isWindows) {
            final backup = File('$targetPath.bak');
            var movedToBackup = false;
            if (target.existsSync()) {
              if (backup.existsSync()) {
                backup.deleteSync();
              }
              target.renameSync(backup.path);
              movedToBackup = true;
            }
            try {
              tmp.renameSync(targetPath);
            } catch (_) {
              if (movedToBackup &&
                  backup.existsSync() &&
                  !target.existsSync()) {
                try {
                  backup.renameSync(targetPath);
                } catch (_) {}
              }
              rethrow;
            }
            if (backup.existsSync()) {
              backup.deleteSync();
            }
          } else {
            tmp.renameSync(targetPath);
          }
        } catch (_) {
          if (tmp.existsSync()) {
            try {
              tmp.deleteSync();
            } catch (_) {}
          }
          rethrow;
        }
      });
    });

    if (book.license == LicenseClass.publicDomain) {
      await _backupControl.setExcludedFromBackup(file.path, excluded: true);
    }
  }

  /// Loads a full [Book] from either `user_books/` or `catalog_books/` inside
  /// a background Isolate (file read + JSON decode + [Book.fromJson] + word
  /// count pre-warm) so opening large books never freezes UI frames.
  Future<Book?> loadBook(String bookId, {LicenseClass? licenseHint}) async {
    final candidates = licenseHint == LicenseClass.publicDomain
        ? [paths.catalogBookFile(bookId), paths.userBookFile(bookId)]
        : [paths.userBookFile(bookId), paths.catalogBookFile(bookId)];

    for (final file in candidates) {
      if (await file.exists()) {
        final path = file.path;
        final loaded = await Isolate.run<Book?>(() {
          final f = File(path);
          if (!f.existsSync()) {
            return null;
          }
          final raw = f.readAsStringSync();
          if (raw.trim().isEmpty) {
            return null;
          }
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            var book = Book.fromJson(decoded);
            if (book.chapters.any((c) => c.content.length > 60000)) {
              final normalized = <Chapter>[];
              for (final ch in book.chapters) {
                if (ch.content.length <= 60000) {
                  normalized.add(ch);
                } else {
                  final sub = Chapterizer.split(
                    ch.content,
                    fallbackTitle: ch.title,
                    chunkSize: 15000,
                  );
                  for (var i = 0; i < sub.length; i++) {
                    normalized.add(
                      Chapter(
                        id: '${ch.id}_p${i + 1}',
                        title: sub.length == 1
                            ? ch.title
                            : '${ch.title} (${i + 1})',
                        content: sub[i].content,
                      ),
                    );
                  }
                }
              }
              book = book.copyWith(chapters: normalized);
            }
            // Warm cached wordCount inside the background isolate.
            book.wordCount;
            return book;
          }
          return null;
        });
        if (loaded != null) {
          return loaded;
        }
      }
    }
    return null;
  }

  /// Checks whether the full local JSON file exists and is non-empty on disk
  /// for [bookId].
  Future<bool> hasBookFile(String bookId) async {
    for (final file in [
      paths.userBookFile(bookId),
      paths.catalogBookFile(bookId),
    ]) {
      if (await file.exists() && await file.length() > 0) {
        return true;
      }
    }
    return false;
  }

  /// Deletes the full book file along with any cached BookPack or TTS audio
  /// clips belonging to [bookId].
  Future<void> deleteBookFiles(String bookId) async {
    for (final file in [
      paths.userBookFile(bookId),
      paths.catalogBookFile(bookId),
      paths.bookPackCacheFile(bookId),
    ]) {
      if (await file.exists()) {
        await file.delete();
      }
    }
    final audioDir = paths.bookAudioCacheDir(bookId);
    if (await audioDir.exists()) {
      await audioDir.delete(recursive: true);
    }
  }

  /// Searches [existing] summaries for a matching [sourceKey] or [contentHash]
  /// so the UI can warn the user about duplicate imports.
  static BookSummary? findDuplicate(
    List<BookSummary> existing, {
    String? sourceKey,
    String? contentHash,
  }) {
    for (final item in existing) {
      if (sourceKey != null &&
          sourceKey.isNotEmpty &&
          item.sourceKey == sourceKey) {
        return item;
      }
      if (contentHash != null &&
          contentHash.isNotEmpty &&
          item.contentHash == contentHash) {
        return item;
      }
    }
    return null;
  }
}

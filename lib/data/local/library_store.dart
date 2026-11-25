import '../../domain/models/book.dart';
import '../../domain/models/schema_version.dart';
import 'atomic_json_file.dart';
import 'ios_backup_control.dart';
import 'storage_paths.dart';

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
  Future<void> saveBook(Book book) async {
    final file = paths.bookFileForLicense(book.id, book.license);
    await writeJsonAtomic(file, book.toJson());
    if (book.license == LicenseClass.publicDomain) {
      await _backupControl.setExcludedFromBackup(file.path, excluded: true);
    }
  }

  /// Loads a full [Book] from either `user_books/` or `catalog_books/`.
  ///
  /// Returns `null` if the file is missing (for instance, an iOS iCloud
  /// restore where a public-domain catalog book was intentionally excluded
  /// from backup and should be re-downloaded).
  Future<Book?> loadBook(String bookId, {LicenseClass? licenseHint}) async {
    final candidates = licenseHint == LicenseClass.publicDomain
        ? [paths.catalogBookFile(bookId), paths.userBookFile(bookId)]
        : [paths.userBookFile(bookId), paths.catalogBookFile(bookId)];

    for (final file in candidates) {
      if (await file.exists()) {
        final decoded = await readJsonFile(file);
        if (decoded is Map<String, dynamic>) {
          return Book.fromJson(decoded);
        }
      }
    }
    return null;
  }

  /// Checks whether the full local JSON file exists on disk for [bookId].
  Future<bool> hasBookFile(String bookId) async {
    return await paths.userBookFile(bookId).exists() ||
        await paths.catalogBookFile(bookId).exists();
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

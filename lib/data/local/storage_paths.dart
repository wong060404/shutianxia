import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/book.dart';
import 'ios_backup_control.dart';

/// Manages Apple Data Storage Guidelines compliant local storage partitioning:
///
/// - `Documents/shutianxia/`: user-owned data that CANNOT be re-downloaded
///   (`library.json`, `progress.json`, `user_books/`).
/// - `Application Support/shutianxia/catalog_books/`: re-downloadable
///   public-domain books, explicitly marked `isExcludedFromBackup = true` on iOS.
/// - `Caches/shutianxia/packs/` & `Caches/shutianxia/audio/`: temporary
///   BookPack export archives and future TTS audio clips (never backed up).
class StoragePaths {
  const StoragePaths({
    required this.documentsRoot,
    required this.appSupportRoot,
    required this.cacheRoot,
  });

  final Directory documentsRoot;
  final Directory appSupportRoot;
  final Directory cacheRoot;

  static const String _appFolder = 'shutianxia';

  /// Creates production platform storage paths via `path_provider`.
  static Future<StoragePaths> resolvePlatform() async {
    final docs = await getApplicationDocumentsDirectory();
    final support = await getApplicationSupportDirectory();
    final cache = await getApplicationCacheDirectory();
    return StoragePaths(
      documentsRoot: Directory(p.join(docs.path, _appFolder)),
      appSupportRoot: Directory(p.join(support.path, _appFolder)),
      cacheRoot: Directory(p.join(cache.path, _appFolder)),
    );
  }

  /// Creates isolated temporary paths under [root] for unit/integration tests.
  factory StoragePaths.forTesting(Directory root) {
    return StoragePaths(
      documentsRoot: Directory(p.join(root.path, 'documents', _appFolder)),
      appSupportRoot: Directory(p.join(root.path, 'app_support', _appFolder)),
      cacheRoot: Directory(p.join(root.path, 'caches', _appFolder)),
    );
  }

  File get libraryFile => File(p.join(documentsRoot.path, 'library.json'));
  File get progressFile => File(p.join(documentsRoot.path, 'progress.json'));
  File get annotationsFile =>
      File(p.join(documentsRoot.path, 'annotations.json'));
  File get readingStatsFile =>
      File(p.join(documentsRoot.path, 'reading_stats.json'));

  /// User-provided Class B books (eligible for system/iCloud backup).
  Directory get userBooksDir =>
      Directory(p.join(documentsRoot.path, 'user_books'));

  /// User-imported local TrueType/OpenType reading font files (`.ttf`/`.otf`/`.ttc`).
  Directory get customFontsDir =>
      Directory(p.join(documentsRoot.path, 'custom_fonts'));

  File get customFontsManifestFile =>
      File(p.join(documentsRoot.path, 'custom_fonts.json'));

  /// Re-downloadable Class A public-domain books (excluded from iOS iCloud backup).
  Directory get catalogBooksDir =>
      Directory(p.join(appSupportRoot.path, 'catalog_books'));

  /// Temporary exported `.wbook.zip` files (Caches — never backed up).
  Directory get packsCacheDir => Directory(p.join(cacheRoot.path, 'packs'));

  /// Cached TTS audio clips (Caches — excluded from iOS backup).
  Directory get audioCacheDir => Directory(p.join(cacheRoot.path, 'audio'));

  /// On-demand downloaded neural TTS voice models (e.g. Kokoro int8).
  Directory get ttsModelsDir => Directory(p.join(cacheRoot.path, 'tts_models'));

  File userBookFile(String bookId) =>
      File(p.join(userBooksDir.path, '$bookId.json'));

  File catalogBookFile(String bookId) =>
      File(p.join(catalogBooksDir.path, '$bookId.json'));

  File bookPackCacheFile(String bookId) =>
      File(p.join(packsCacheDir.path, '$bookId.wbook.zip'));

  Directory bookAudioCacheDir(String bookId) =>
      Directory(p.join(audioCacheDir.path, bookId));

  /// Chooses the compliant storage file location based on [license].
  File bookFileForLicense(String bookId, LicenseClass license) {
    if (license == LicenseClass.publicDomain) {
      return catalogBookFile(bookId);
    }
    return userBookFile(bookId);
  }

  Future<void> ensureDirectories(BackupExclusionControl backupControl) async {
    await documentsRoot.create(recursive: true);
    await userBooksDir.create(recursive: true);
    await customFontsDir.create(recursive: true);
    await catalogBooksDir.create(recursive: true);
    await packsCacheDir.create(recursive: true);
    await audioCacheDir.create(recursive: true);
    await ttsModelsDir.create(recursive: true);

    // Exclude re-downloadable catalog books and caches from iOS iCloud backup.
    await backupControl.setExcludedFromBackup(
      catalogBooksDir.path,
      excluded: true,
    );
    await backupControl.setExcludedFromBackup(
      audioCacheDir.path,
      excluded: true,
    );
    await backupControl.setExcludedFromBackup(
      ttsModelsDir.path,
      excluded: true,
    );
  }
}

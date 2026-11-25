import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/library_store.dart';
import 'package:shutianxia/data/local/progress_store.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/domain/models/audio_models.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/models/schema_version.dart';

class _RecordingBackupControl implements BackupExclusionControl {
  final List<(String path, bool excluded)> calls = [];

  @override
  Future<void> setExcludedFromBackup(
    String path, {
    bool excluded = true,
  }) async {
    calls.add((path, excluded));
  }
}

void main() {
  late Directory tempDir;
  late StoragePaths paths;
  late _RecordingBackupControl backupControl;
  late LibraryStore libraryStore;
  late ProgressStore progressStore;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('shutianxia_store_');
    paths = StoragePaths.forTesting(tempDir);
    backupControl = _RecordingBackupControl();
    libraryStore = LibraryStore(paths: paths, backupControl: backupControl);
    progressStore = ProgressStore(paths: paths);
    await libraryStore.initialize();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Book makeBook({
    required String id,
    required LicenseClass license,
    required BookSource source,
    String? sourceKey,
    String contentHash = 'hash-1',
  }) {
    return Book(
      id: id,
      title: '測試書籍 $id',
      author: '作者',
      language: 'zh-Hant',
      source: source,
      sourceKey: sourceKey,
      sourceName: source == BookSource.gutenberg ? 'Project Gutenberg' : '本地檔案',
      license: license,
      attestedAt: license == LicenseClass.userOwned
          ? DateTime.utc(2026, 11, 25)
          : null,
      contentHash: contentHash,
      importedAt: DateTime.utc(2026, 11, 25),
      chapters: const [Chapter(id: 'ch-1', title: '第一章', content: '這是一段測試正文。')],
    );
  }

  group('LibraryStore & StoragePaths iOS partitioning', () {
    test('partitions Class A public-domain books into backup-excluded catalog_books and Class B into Documents/user_books', () async {
      final publicBook = makeBook(
        id: 'pub-1',
        license: LicenseClass.publicDomain,
        source: BookSource.gutenberg,
        sourceKey: 'gutenberg:100',
        contentHash: 'hash-pub',
      );
      final userBook = makeBook(
        id: 'usr-1',
        license: LicenseClass.userOwned,
        source: BookSource.localTxt,
        contentHash: 'hash-usr',
      );

      await libraryStore.saveBook(publicBook);
      await libraryStore.saveBook(userBook);

      // Verify exact filesystem partition.
      expect(await paths.catalogBookFile('pub-1').exists(), isTrue);
      expect(await paths.userBookFile('pub-1').exists(), isFalse);
      expect(await paths.userBookFile('usr-1').exists(), isTrue);
      expect(await paths.catalogBookFile('usr-1').exists(), isFalse);

      // Verify iOS isExcludedFromBackup called for catalog_books dir & pub-1 file,
      // and NEVER called for user_books file.
      final excludedPaths = backupControl.calls
          .where((c) => c.$2)
          .map((c) => c.$1)
          .toList();
      expect(excludedPaths, contains(paths.catalogBooksDir.path));
      expect(excludedPaths, contains(paths.catalogBookFile('pub-1').path));
      expect(excludedPaths, isNot(contains(paths.userBookFile('usr-1').path)));

      // Both load cleanly regardless of partition.
      final loadedPub = await libraryStore.loadBook(
        'pub-1',
        licenseHint: LicenseClass.publicDomain,
      );
      final loadedUsr = await libraryStore.loadBook('usr-1');
      expect(loadedPub?.title, '測試書籍 pub-1');
      expect(loadedUsr?.title, '測試書籍 usr-1');
    });

    test('detects duplicates by sourceKey or contentHash and cleans caches on delete', () async {
      final book = makeBook(
        id: 'book-del',
        license: LicenseClass.publicDomain,
        source: BookSource.gutenberg,
        sourceKey: 'gutenberg:23950',
        contentHash: 'sha256-xyz',
      );
      await libraryStore.saveBook(book);
      final summaries = [book.toSummary()];
      await libraryStore.saveSummaries(summaries);

      // Duplicate detection by sourceKey or contentHash.
      expect(
        LibraryStore.findDuplicate(summaries, sourceKey: 'gutenberg:23950')?.id,
        'book-del',
      );
      expect(
        LibraryStore.findDuplicate(summaries, contentHash: 'sha256-xyz')?.id,
        'book-del',
      );
      expect(
        LibraryStore.findDuplicate(summaries, contentHash: 'other'),
        isNull,
      );

      // Create dummy pack cache and audio cache for this book.
      final packFile = paths.bookPackCacheFile('book-del');
      await packFile.writeAsString('zip-data');
      final audioClip = File(
        '${paths.bookAudioCacheDir('book-del').path}/0.mp3',
      );
      await audioClip.parent.create(recursive: true);
      await audioClip.writeAsString('mp3-data');

      await libraryStore.deleteBookFiles('book-del');
      expect(await libraryStore.hasBookFile('book-del'), isFalse);
      expect(await packFile.exists(), isFalse);
      expect(await paths.bookAudioCacheDir('book-del').exists(), isFalse);
    });

    test('migrates legacy v0 library.json and blocks future schemaVersion', () async {
      final legacy = [
        makeBook(
          id: 'legacy-1',
          license: LicenseClass.userOwned,
          source: BookSource.localTxt,
        ).toSummary().toJson(),
      ];
      await paths.libraryFile.writeAsString(jsonEncode(legacy));

      final loaded = await libraryStore.loadSummaries();
      expect(loaded.length, 1);
      expect(loaded.first.id, 'legacy-1');

      // Write future schemaVersion and ensure it refuses to silently overwrite.
      await paths.libraryFile.writeAsString(
        jsonEncode({'schemaVersion': currentSchemaVersion + 10, 'books': []}),
      );
      expect(
        () => libraryStore.loadSummaries(),
        throwsA(isA<SchemaVersionTooNewException>()),
      );
    });
  });

  group('ProgressStore', () {
    test('saves and loads versioned progress including PlaybackMode', () async {
      final now = DateTime.utc(2026, 11, 25, 15, 0);
      await progressStore.save({
        'b-1': ReadingProgress(
          bookId: 'b-1',
          chapterIndex: 3,
          charOffset: 420,
          percent: 0.65,
          lastPlaybackMode: PlaybackMode.listen,
          updatedAt: now,
        ),
      });

      final loaded = await progressStore.load();
      expect(loaded['b-1']?.charOffset, 420);
      expect(loaded['b-1']?.lastPlaybackMode, PlaybackMode.listen);

      // Verify file envelope includes schemaVersion.
      final raw = jsonDecode(
        await paths.progressFile.readAsString(),
      ) as Map<String, dynamic>;
      expect(raw['schemaVersion'], currentSchemaVersion);
    });
  });
}

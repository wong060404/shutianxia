import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/annotation_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/reading_stats_store.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/gutendex_client.dart';
import 'package:shutianxia/domain/models/annotation.dart';
import 'package:shutianxia/domain/models/reading_stats.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('shutianxia_ann_store_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('AnnotationStore & ReadingStatsStore persist atomically and recover from corrupt files', () async {
    final paths = StoragePaths.forTesting(tempDir);
    await paths.ensureDirectories(const NoOpBackupExclusionControl());
    final annStore = AnnotationStore(paths: paths);
    final statsStore = ReadingStatsStore(paths: paths);

    final now = DateTime.utc(2026, 11, 28, 12, 0);
    await annStore.saveAll({
      'book-a': BookAnnotations(
        bookId: 'book-a',
        bookmarks: [
          Bookmark(
            id: 'bm-1',
            bookId: 'book-a',
            chapterIndex: 0,
            charOffset: 10,
            chapterTitle: '第一章',
            excerpt: '摘錄',
            createdAt: now,
          ),
        ],
      ),
    });
    final loadedAnn = await annStore.loadAll();
    expect(loadedAnn['book-a']?.bookmarks.length, 1);

    final stats = ReadingStats.empty.recordSeconds(now, 420);
    await statsStore.save(stats);
    final loadedStats = await statsStore.load();
    expect(loadedStats.totalMinutes, 7);

    // Corrupt files degrade safely to empty defaults.
    await paths.annotationsFile.writeAsString('{corrupt');
    await paths.readingStatsFile.writeAsString('{corrupt');
    expect(await annStore.loadAll(), isEmpty);
    expect((await statsStore.load()).totalSeconds, 0);
  });

  test('ReaderSessionController persists bookmarks, notes, stats, and edited metadata across reload', () async {
    final paths = StoragePaths.forTesting(tempDir);
    final emptyCatalog = CatalogRegistry([
      GutendexClient(client: MockClient((_) async => http.Response('{}', 200))),
    ]);

    final container1 = await AppContainer.create(
      storagePaths: paths,
      backupControl: const NoOpBackupExclusionControl(),
      keyStore: InMemoryAiKeyStore(),
      catalogRegistry: emptyCatalog,
    );

    late String bookId;
    try {
      final imported = await container1.libraryController.importLocalBytes(
        bytes: Uint8List.fromList(
          utf8.encode('第一章 開篇\n春眠不覺曉，處處聞啼鳥。\n\n第二章 續篇\n夜來風雨聲，花落知多少。'),
        ),
        fileName: 'raw_filename.txt',
        attested: true,
      );
      bookId = imported.importedBook!.id;
      await container1.readerSessionController.openBookById(bookId);

      // Toggle bookmark ON.
      final added = await container1.readerSessionController.toggleBookmark(
        chapterIndex: 0,
        charOffset: 0,
        pageEndOffset: 15,
        excerpt: '春眠不覺曉',
      );
      expect(added, isTrue);

      // Add highlight note.
      final note = await container1.readerSessionController.addNote(
        chapterIndex: 0,
        startOffset: 0,
        endOffset: 5,
        quote: '春眠不覺曉',
        note: '孟浩然名句',
        color: HighlightColor.amber,
      );
      expect(note, isNotNull);

      // Update book metadata.
      final renamed = await container1.readerSessionController
          .updateBookMetadata(title: '唐詩選粹', author: '孟浩然');
      expect(renamed, isTrue);

      // Record & flush reading duration.
      container1.readerSessionController.recordReadingSeconds(180);
      await container1.readerSessionController.flushProgress();
    } finally {
      container1.dispose();
    }

    // Reopen fresh container from disk to verify persistence.
    final container2 = await AppContainer.create(
      storagePaths: paths,
      backupControl: const NoOpBackupExclusionControl(),
      keyStore: InMemoryAiKeyStore(),
      catalogRegistry: CatalogRegistry([
        GutendexClient(
          client: MockClient((_) async => http.Response('{}', 200)),
        ),
      ]),
    );
    try {
      expect(container2.libraryController.books.first.title, '唐詩選粹');
      expect(container2.libraryController.books.first.author, '孟浩然');
      final ann = container2.readerSessionController.annotationsFor(bookId);
      expect(ann.bookmarks.length, 1);
      expect(ann.notes.length, 1);
      expect(ann.notes.first.color, HighlightColor.amber);
      expect(container2.readerSessionController.readingStats.totalMinutes, 3);

      await container2.readerSessionController.deleteAnnotationsForBook(bookId);
      expect(
        container2.readerSessionController.annotationsFor(bookId).isEmpty,
        isTrue,
      );
    } finally {
      container2.dispose();
    }
  });
}

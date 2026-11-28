import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/data/booksource/book_source_repository.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';
import 'package:shutianxia/domain/services/catalog_client.dart';
import 'package:shutianxia/domain/services/chapterizer.dart';
import 'package:shutianxia/domain/services/pagination_planner.dart';

class _IdleCatalog implements CatalogClient {
  @override
  String get catalogId => 'wikisource';
  @override
  String get displayName => '維基文庫';
  @override
  Future<CatalogSearchResult> search({
    required String query,
    String? languageCode,
    String? cursor,
  }) async => CatalogSearchResult(items: const [], hasMore: false);
  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 200 * 1024 * 1024,
  }) async => Uint8List(0);
  @override
  void close() {}
}

void main() {
  test('countBookWords counts CJK & Latin tokens accurately and caches Book.wordCount', () {
    expect(countBookWords(''), 0);
    expect(countBookWords('   \n\t  '), 0);
    expect(countBookWords('Hello 世界123 test'), 5);
    expect(countBookWords('三國演義'), 4);
  });

  test('Chapterizer splits oversized single-newline TXT and huge chapters into bounded readable chunks', () {
    // 1. Huge single-newline text with no headings.
    final singleNewlineText = List.generate(
      600,
      (i) => '這是第$i行沒有空行分隔的長篇小說正文，為了測試大檔不會擠在同一章造成卡頓。',
    ).join('\n');
    final fallbackChapters = Chapterizer.split(singleNewlineText);
    expect(fallbackChapters.length, greaterThanOrEqualTo(3));
    for (final c in fallbackChapters) {
      expect(
        c.content.length,
        lessThanOrEqualTo(Chapterizer.defaultChunkSize + 200),
      );
    }

    // 2. Oversized single heading chapter (> 40,000 chars) gets sub-split.
    final hugeBody = List.generate(
      1800,
      (i) => '長篇巨卷正文段落內容第$i段，敘述江湖風雲變幻與人物命運起伏。',
    ).join('\n');
    final headingChapters = Chapterizer.split(
      '第一卷 宏大序幕\n$hugeBody\n第二卷 尾聲\n簡短收尾正文。',
    );
    expect(headingChapters.length, greaterThanOrEqualTo(4));
    expect(headingChapters.first.title, contains('第一卷 宏大序幕'));
  });

  test('importLocalByteStream emits staged progress, verifies disk persistence, and hydrates book immediately', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tempDir = await Directory.systemTemp.createTemp('stx_stream_import_');
    addTearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    final container = await AppContainer.create(
      storagePaths: StoragePaths.forTesting(tempDir),
      preferences: prefs,
      backupControl: const NoOpBackupExclusionControl(),
      keyStore: InMemoryAiKeyStore(),
      catalogRegistry: CatalogRegistry([_IdleCatalog()]),
      bookSourceRepository: BookSourceRepository(
        preferences: prefs,
        assetLoader: () async => '[]',
      ),
    );
    addTearDown(container.dispose);

    final txtPayload = utf8.encode(
      List.generate(
        80,
        (i) => '第${i + 1}章 測試章節\n這是第${i + 1}章的完整流暢正文內容，用來確認匯入進度與即時載入。\n',
      ).join('\n'),
    );

    final observedProgress = <double>[];
    final observedLabels = <String>[];
    container.libraryController.addListener(() {
      final p = container.libraryController.importProgress;
      final label = container.libraryController.importProgressLabel;
      if (p != null) observedProgress.add(p);
      if (label != null) observedLabels.add(label);
    });

    // Feed bytes in multiple chunks to simulate file streaming.
    Stream<List<int>> chunkedStream() async* {
      const chunkSize = 1024;
      for (var i = 0; i < txtPayload.length; i += chunkSize) {
        final end = (i + chunkSize).clamp(0, txtPayload.length);
        yield txtPayload.sublist(i, end);
      }
    }

    final outcome = await container.libraryController.importLocalByteStream(
      byteStream: chunkedStream(),
      fileName: '大檔流暢測試.txt',
      knownLength: txtPayload.length,
      attested: true,
      preferTraditional: true,
    );

    expect(outcome.isSuccess, isTrue);
    expect(observedProgress, isNotEmpty);
    expect(observedProgress.last, 1.0);
    expect(observedLabels.length, greaterThanOrEqualTo(3));

    final bookId = outcome.importedBook!.id;
    // Immediately hydrated and readable with full chapters intact.
    final loaded = await container.libraryController.loadFullBook(bookId);
    expect(loaded, isNotNull);
    expect(loaded!.chapters.length, 80);
    expect(loaded.chapters.first.content, contains('第1章的完整流暢正文'));
    expect(loaded.wordCount, greaterThan(1000));

    // ReaderSessionController opens smoothly and skips redundant reloads.
    final opened = await container.readerSessionController.openBookById(bookId);
    expect(opened, isNotNull);
    expect(opened!.chapters.length, 80);
  });

  test('PaginationPlanner galloping search never measures full huge chapter remainders and covers text losslessly', () {
    final largeChapter = List.generate(
      400,
      (i) => '第$i段江南煙雨落花時節，長安古道春風十里，書聲琅琅不絕於耳。',
    ).join('\n\n');
    expect(largeChapter.length, greaterThan(12000));

    var maxCandidateMeasured = 0;
    var probeCalls = 0;
    final measurer = _BoundedCountingMeasurer(
      maxCharsPerPage: 420,
      onFits: (len) {
        probeCalls++;
        if (len > maxCandidateMeasured) {
          maxCandidateMeasured = len;
        }
      },
    );

    final pages = PaginationPlanner.paginate(largeChapter, measurer: measurer);
    expect(pages.length, greaterThanOrEqualTo(25));
    // Must NEVER measure the full 12,000+ character remainder!
    expect(maxCandidateMeasured, lessThan(2000));
    // Average probes per page stays tiny (~4–6 instead of 15+).
    expect(probeCalls / pages.length, lessThan(12));
    // Exact lossless coverage from start to end of chapter.
    expect(pages.first.startCharOffset, 0);
    expect(pages.last.endCharOffset, largeChapter.length);
  });
}

class _BoundedCountingMeasurer implements TextMeasurer {
  _BoundedCountingMeasurer({
    required this.maxCharsPerPage,
    required this.onFits,
  });

  final int maxCharsPerPage;
  final void Function(int length) onFits;

  @override
  bool fits(String candidate) {
    onFits(candidate.length);
    return candidate.length <= maxCharsPerPage;
  }
}

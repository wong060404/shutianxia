import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/ai_client.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/gutendex_client.dart';
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';
import 'package:shutianxia/state/settings_controller.dart';

class _FailingAiKeyStore implements AiKeyStore {
  @override
  Future<void> clearApiKey() async {}

  @override
  Future<void> clearSearchApiKey() async {}

  @override
  Future<void> clearTtsApiKey() async {}

  @override
  Future<bool> hasApiKey() async => false;

  @override
  Future<bool> hasSearchApiKey() async => false;

  @override
  Future<bool> hasTtsApiKey() async => false;

  @override
  Future<String?> readApiKey() async => null;

  @override
  Future<String?> readSearchApiKey() async => null;

  @override
  Future<String?> readTtsApiKey() async => null;

  @override
  Future<void> saveApiKey(String apiKey) async {
    throw Exception('PlatformException(-25299, errSecDuplicateItem)');
  }

  @override
  Future<void> saveSearchApiKey(String apiKey) async {
    throw Exception('PlatformException(-25299, errSecDuplicateItem)');
  }

  @override
  Future<void> saveTtsApiKey(String apiKey) async {
    throw Exception('PlatformException(-25299, errSecDuplicateItem)');
  }
}

void main() {
  late Directory tempDir;
  late AppContainer container;
  late InMemoryAiKeyStore keyStore;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('shutianxia_ctrl_');
    keyStore = InMemoryAiKeyStore();

    final mockCatalogHttp = MockClient((request) async {
      if (request.url.path.endsWith('/books')) {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'count': 2,
              'next': null,
              'results': [
                {
                  'id': 23950,
                  'title': '三國演義',
                  'authors': [
                    {'name': '羅貫中'},
                  ],
                  'languages': ['zh'],
                  'copyright': false,
                  'formats': {
                    'text/plain; charset=utf-8':
                        'https://www.gutenberg.org/files/23950/23950-0.txt',
                  },
                },
                {
                  'id': 88888,
                  'title': '受版權限制書籍',
                  'authors': [],
                  'languages': ['zh'],
                  'copyright': true,
                  'formats': {
                    'text/plain; charset=utf-8':
                        'https://www.gutenberg.org/files/88888/88888-0.txt',
                  },
                },
              ],
            }),
          ),
          200,
        );
      }
      if (request.url.path.endsWith('23950-0.txt')) {
        const body = '''
*** START OF THE PROJECT GUTENBERG EBOOK THREE KINGDOMS ***

第一回 宴桃園豪傑三結義
話說天下大勢，分久必合，合久必分。玄德曰：「吾欲結義。」

第二回 張翼德怒鞭督郵
且說董卓字仲穎，隴西臨洮人也。

*** END OF THE PROJECT GUTENBERG EBOOK THREE KINGDOMS ***
THE FULL PROJECT GUTENBERG LICENSE
''';
        return http.Response.bytes(utf8.encode(body), 200);
      }
      return http.Response('Not found', 404);
    });

    final mockAiHttp = MockClient((request) async {
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'titles': ['AI 標題：桃園三結義', 'AI 標題：怒鞭督郵'],
                  }),
                },
              },
            ],
          }),
        ),
        200,
      );
    });

    container = await AppContainer.create(
      storagePaths: StoragePaths.forTesting(tempDir),
      backupControl: const NoOpBackupExclusionControl(),
      keyStore: keyStore,
      catalogRegistry: CatalogRegistry([
        GutendexClient(client: mockCatalogHttp),
      ]),
      aiStructurer: AiStructurer(client: mockAiHttp),
      progressDebounce: const Duration(milliseconds: 50),
    );
  });

  tearDown(() async {
    container.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('SettingsController', () {
    test(
      'validates HTTPS-only AI URL and resets consent when host changes',
      () async {
        final settings = container.settingsController;
        expect(
          await settings.saveAiConfig(
            enabled: true,
            baseUrl: 'http://insecure.example.com/v1',
            model: 'gpt-4o-mini',
          ),
          isFalse,
        );
        expect(settings.error, isNotNull);

        expect(
          await settings.saveAiConfig(
            enabled: true,
            baseUrl: 'https://api.openai.com/v1',
            model: 'gpt-4o-mini',
            newApiKey: 'sk-123',
          ),
          isTrue,
        );
        expect(settings.hasApiKey, isTrue);

        await settings.grantAiConsentForHost('api.openai.com');
        expect(settings.settings.aiConsentedHost, 'api.openai.com');

        // Changing provider host automatically clears previous host consent.
        expect(
          await settings.saveAiConfig(
            enabled: true,
            baseUrl: 'https://api.deepseek.com/v1',
            model: 'deepseek-chat',
          ),
          isTrue,
        );
        expect(settings.settings.aiConsentedHost, isNull);

        // Update reader typography cleanly.
        await settings.updateReaderSettings(
          readerTheme: ReaderTheme.night,
          readerFontSize: 22.0,
        );
        expect(settings.settings.readerTheme, ReaderTheme.night);
        expect(settings.settings.readerFontSize, 22.0);

        // Disabling AI succeeds even if inputs were cleared by the user.
        expect(
          await settings.saveAiConfig(enabled: false, baseUrl: '', model: ''),
          isTrue,
        );
        expect(settings.settings.aiEnabled, isFalse);
        expect(settings.settings.aiBaseUrl, 'https://api.deepseek.com/v1');
      },
    );

    test('surfaces clear error and keeps state consistent when Keychain write fails', () async {
      final controller = SettingsController(keyStore: _FailingAiKeyStore());
      await controller.initialize();

      final ok = await controller.saveAiConfig(
        enabled: true,
        baseUrl: 'https://api.deepseek.com/v1',
        model: 'deepseek-chat',
        newApiKey: 'sk-do-not-leak-keychain-err',
      );

      expect(ok, isFalse);
      expect(controller.hasApiKey, isFalse);
      expect(controller.aiReady, isFalse);
      expect(controller.error, contains('安全鑰匙圈'));
      expect(controller.error, isNot(contains('sk-do-not-leak-keychain-err')));
    });

    test('CatalogSearchController ignores stale out-of-order search responses and resets cursor on filter switch', () async {
      final slowDone = Completer<http.Response>();
      final racingClient = MockClient((request) async {
        final q = request.url.queryParameters['search'];
        if (q == 'slow') {
          return slowDone.future;
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'count': 1,
              'next': 'https://gutendex.com/books?languages=zh&page=2',
              'results': [
                {
                  'id': 99,
                  'title': '最新搜尋結果',
                  'authors': [],
                  'languages': ['zh'],
                  'copyright': false,
                  'formats': {},
                },
              ],
            }),
          ),
          200,
        );
      });

      final racingContainer = await AppContainer.create(
        storagePaths: StoragePaths.forTesting(tempDir),
        backupControl: const NoOpBackupExclusionControl(),
        keyStore: InMemoryAiKeyStore(),
        catalogRegistry: CatalogRegistry([
          GutendexClient(client: racingClient),
        ]),
      );
      try {
        final search = racingContainer.searchController;
        final slowFuture = search.search('slow');
        await search.search('fast');
        expect(search.results.first.title, '最新搜尋結果');
        expect(search.hasMore, isTrue);

        // Complete older slow search after newer search already succeeded.
        slowDone.complete(
          http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'count': 1,
                'next': null,
                'results': [
                  {
                    'id': 1,
                    'title': '過期慢速結果',
                    'authors': [],
                    'languages': ['zh'],
                    'copyright': false,
                    'formats': {},
                  },
                ],
              }),
            ),
            200,
          ),
        );
        await slowFuture;
        expect(search.results.first.title, '最新搜尋結果');

        // Changing language filter MUST invalidate the previous language's pagination cursor.
        search.setLanguageFilter(null);
        expect(search.hasMore, isFalse);
      } finally {
        racingContainer.dispose();
      }
    });
  });

  group('CatalogSearchController & LibraryController', () {
    test('searches, imports public-domain book, blocks copyrighted book, and detects duplicates', () async {
      final search = container.searchController;
      final library = container.libraryController;

      await search.search('三國');
      expect(search.results.length, 2);

      // Attempt importing copyrighted item -> blocked before download.
      final blocked = await library.importCatalogBook(search.results[1]);
      expect(blocked.isSuccess, isFalse);
      expect(blocked.errorMessage, isNotNull);

      // Import public-domain item -> succeeds and preserves PG licenseNotice.
      final imported = await library.importCatalogBook(search.results[0]);
      expect(imported.isSuccess, isTrue);
      expect(imported.importedBook!.license, LicenseClass.publicDomain);
      expect(
        imported.importedBook!.licenseNotice,
        contains('PROJECT GUTENBERG LICENSE'),
      );
      expect(library.books.length, 1);

      // Importing same book again triggers duplicate detection.
      final dup = await library.importCatalogBook(search.results[0]);
      expect(dup.isDuplicate, isTrue);
      expect(dup.duplicateOf?.id, imported.importedBook!.id);
    });

    test('imports Big5 TXT with attestation, exports & re-imports BookPack, and deletes cleanly', () async {
      final library = container.libraryController;
      const sample = '第一章 測試\n內容甲。\n\n第二章 續篇\n內容乙。';
      final big5Bytes = Uint8List.fromList(const Big5Codec().encode(sample));

      // Unattested local file -> refused before parsing.
      final refused = await library.importLocalBytes(
        bytes: big5Bytes,
        fileName: '測試書.txt',
        attested: false,
      );
      expect(refused.isSuccess, isFalse);

      // Attested local file -> succeeds.
      final imported = await library.importLocalBytes(
        bytes: big5Bytes,
        fileName: '測試書.txt',
        attested: true,
      );
      expect(imported.isSuccess, isTrue);
      final bookId = imported.importedBook!.id;

      // Export BookPack and re-import as new copy.
      final packFile = await library.exportBookPack(bookId);
      expect(packFile, isNotNull);
      expect(await packFile!.exists(), isTrue);

      final reimported = await library.importLocalBytes(
        bytes: await packFile.readAsBytes(),
        fileName: '測試書.wbook.zip',
        attested: true,
        allowDuplicate: true,
      );
      expect(reimported.isSuccess, isTrue);
      expect(reimported.bookPackIntegrityWarning, isFalse);
      expect(library.books.length, 2);

      // Delete original book.
      await library.deleteBook(bookId);
      expect(library.books.length, 1);
      expect(await library.loadFullBook(bookId), isNull);
    });

    test('recovers from www.gutenberg.org HTTP 503 by failing over to official PGLAF TXT mirror', () async {
      final failoverHttp = MockClient((request) async {
        if (request.url.host == 'www.gutenberg.org') {
          return http.Response('Service Unavailable', 503);
        }
        if (request.url.host == 'gutenberg.pglaf.org' &&
            request.url.path.endsWith('/pg23962.txt')) {
          const text = '''
*** START OF THE PROJECT GUTENBERG EBOOK XI YOU JI ***

第一回 靈根育孕源流出
蓋聞天地之數，有十二萬九千六百歲為一元。

第二回 悟徹菩提真妙理
話表美猴王得了姓名，怡然踴躍。

*** END OF THE PROJECT GUTENBERG EBOOK XI YOU JI ***
THE FULL PROJECT GUTENBERG LICENSE
''';
          return http.Response.bytes(
            utf8.encode(text),
            200,
            headers: {'content-type': 'text/plain; charset=utf-8'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final failoverDir = await Directory.systemTemp.createTemp(
        'shutianxia_gutenberg_503_',
      );
      final failoverContainer = await AppContainer.create(
        storagePaths: StoragePaths.forTesting(failoverDir),
        backupControl: const NoOpBackupExclusionControl(),
        keyStore: InMemoryAiKeyStore(),
        catalogRegistry: CatalogRegistry([
          GutendexClient(client: failoverHttp, retryDelay: Duration.zero),
        ]),
      );

      try {
        const xiyouji = CatalogBook(
          catalogId: 'gutenberg',
          externalId: '23962',
          title: '西遊記',
          authors: ['Wu, Cheng\'en'],
          languages: ['zh'],
          copyright: false,
          epubUrl: 'https://www.gutenberg.org/ebooks/23962.epub3.images',
          textUrl: 'https://www.gutenberg.org/ebooks/23962.txt.utf-8',
          sourceUrl: 'https://www.gutenberg.org/ebooks/23962',
          sourceName: 'Project Gutenberg',
        );

        final outcome = await failoverContainer.libraryController
            .importCatalogBook(xiyouji, preferTraditional: false);
        expect(outcome.isSuccess, isTrue);
        expect(outcome.importedBook!.title, '西遊記');
        expect(outcome.importedBook!.chapters.length, greaterThanOrEqualTo(2));
        expect(
          outcome.importedBook!.licenseNotice,
          contains('PROJECT GUTENBERG LICENSE'),
        );
        expect(failoverContainer.libraryController.statusMessage, '已导入《西遊記》');
      } finally {
        failoverContainer.dispose();
        if (await failoverDir.exists()) {
          await failoverDir.delete(recursive: true);
        }
      }
    });

    test('returns actionable Simplified Chinese message when all Project Gutenberg mirrors return HTTP 503', () async {
      final all503Http = MockClient(
        (_) async => http.Response('Service Unavailable', 503),
      );
      final failDir = await Directory.systemTemp.createTemp(
        'shutianxia_gutenberg_all503_',
      );
      final failContainer = await AppContainer.create(
        storagePaths: StoragePaths.forTesting(failDir),
        backupControl: const NoOpBackupExclusionControl(),
        keyStore: InMemoryAiKeyStore(),
        catalogRegistry: CatalogRegistry([
          GutendexClient(client: all503Http, retryDelay: Duration.zero),
        ]),
      );

      try {
        const xiyouji = CatalogBook(
          catalogId: 'gutenberg',
          externalId: '23962',
          title: '西遊記',
          authors: ['Wu, Cheng\'en'],
          languages: ['zh'],
          copyright: false,
          epubUrl: 'https://www.gutenberg.org/ebooks/23962.epub3.images',
          textUrl: 'https://www.gutenberg.org/ebooks/23962.txt.utf-8',
          sourceUrl: 'https://www.gutenberg.org/ebooks/23962',
          sourceName: 'Project Gutenberg',
        );

        final outcome = await failContainer.libraryController.importCatalogBook(
          xiyouji,
          preferTraditional: false,
        );
        expect(outcome.isSuccess, isFalse);
        expect(outcome.errorMessage, contains('HTTP 503'));
        expect(outcome.errorMessage, contains('服务器暂时繁忙'));
        expect(outcome.errorMessage, isNot(contains('下載書籍失敗')));
      } finally {
        failContainer.dispose();
        if (await failDir.exists()) {
          await failDir.delete(recursive: true);
        }
      }
    });
  });

  group('ReaderSessionController & AudioPlayerController', () {
    test('debounces & flushes progress, enforces AI consent, restores original titles, and previews audio dialogue', () async {
      final library = container.libraryController;
      final reader = container.readerSessionController;
      final settings = container.settingsController;
      final audio = container.audioPlayerController;

      final catalogOutcome = await library.importCatalogBook(
        const CatalogBook(
          catalogId: 'gutenberg',
          externalId: '23950',
          title: '三國演義',
          authors: ['羅貫中'],
          languages: ['zh'],
          copyright: false,
          textUrl: 'https://www.gutenberg.org/files/23950/23950-0.txt',
          sourceUrl: 'https://www.gutenberg.org/ebooks/23950',
          sourceName: 'Project Gutenberg',
        ),
      );
      final book = catalogOutcome.importedBook!;
      final opened = await reader.openBookById(book.id);
      expect(opened?.id, book.id);

      // Save progress and flush immediately.
      reader.saveProgress(chapterIndex: 0, charOffset: 12, percent: 0.45);
      await reader.flushProgress();
      expect(library.progressFor(book.id)?.charOffset, 12);
      expect(library.summaryById(book.id)?.progress, 0.45);

      // Configure BYOK AI without consent -> must ask for consent first.
      await settings.saveAiConfig(
        enabled: true,
        baseUrl: 'https://api.openai.com/v1',
        model: 'gpt-4o-mini',
        newApiKey: 'sk-valid',
      );
      final needsConsent = await reader.suggestChapterTitles(
        settingsController: settings,
        preferTraditionalChinese: true,
      );
      expect(needsConsent.needsConsent, isTrue);
      expect(needsConsent.consentRequiredHost, 'api.openai.com');

      // Grant host consent -> updates titles only, preserving exact content.
      final originalContent0 = reader.openBook!.chapters[0].content;
      final originalTitle0 = reader.openBook!.chapters[0].title;
      await settings.grantAiConsentForHost('api.openai.com');

      final renamed = await reader.suggestChapterTitles(
        settingsController: settings,
        preferTraditionalChinese: true,
      );
      expect(renamed.isSuccess, isTrue);
      expect(renamed.updatedCount, 2);
      expect(reader.openBook!.chapters[0].title, 'AI 標題：桃園三結義');
      expect(reader.openBook!.chapters[0].originalTitle, originalTitle0);
      expect(reader.openBook!.chapters[0].content, originalContent0);

      // Restore original titles in one tap.
      final restoredCount = await reader.restoreOriginalChapterTitles();
      expect(restoredCount, 2);
      expect(reader.openBook!.chapters[0].title, originalTitle0);
      expect(reader.openBook!.chapters[0].originalTitle, isNull);

      // Preview multi-role audiobook dialogue spans on Chapter 0.
      final script = await audio.previewChapterScript(
        book: reader.openBook!,
        chapterIndex: 0,
      );
      expect(script.spans.any((s) => s.isDialogue), isTrue);
      expect(
        script.spans.map((s) => s.extractText(originalContent0)).join(),
        originalContent0,
      );
    });
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/data/booksource/book_source_repository.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/ai_client.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';
import 'package:shutianxia/domain/services/catalog_client.dart';
import 'package:shutianxia/state/book_organize_controller.dart';

class _NoopCatalog implements CatalogClient {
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
    int maxBytes = 50 * 1024 * 1024,
  }) async => Uint8List(0);
  @override
  void close() {}
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('stx_organize_test_');
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<AppContainer> buildContainer({
    required http.Client aiHttpClient,
    required AiKeyStore keyStore,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return AppContainer.create(
      storagePaths: StoragePaths.forTesting(tempDir),
      preferences: prefs,
      backupControl: const NoOpBackupExclusionControl(),
      keyStore: keyStore,
      catalogRegistry: CatalogRegistry([_NoopCatalog()]),
      aiStructurer: AiStructurer(client: aiHttpClient),
      bookSourceRepository: BookSourceRepository(
        preferences: prefs,
        assetLoader: () async => '[]',
      ),
    );
  }

  test('enforces consent gate, cleans chapters with BYOK AI, protects against truncation, and restores original text', () async {
    var aiCalls = 0;
    final aiHttp = MockClient((request) async {
      aiCalls++;
      final decoded = jsonDecode(request.body) as Map<String, dynamic>;
      final messages = decoded['messages'] as List<dynamic>;
      final userText =
          (messages.last as Map<String, dynamic>)['content'] as String;

      // Chapter 1: return genuinely cleaned fluent text.
      if (userText.contains('第一章')) {
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '江南煙雨濛濛，青石巷裡傳來一陣清脆的腳步聲。\n\n'
                      '書生收起油紙傘，推開老茶館的木門，屋內茶香四溢。',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }

      // Chapter 2: simulate an erratic model that over-truncates -> must fall back safely!
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '過短的摘要。'},
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final keyStore = InMemoryAiKeyStore();
    final container = await buildContainer(
      aiHttpClient: aiHttp,
      keyStore: keyStore,
    );
    addTearDown(container.dispose);

    // Import a messy 2-chapter local TXT book.
    const messyTxt = '''
第一章 煙雨江南
天才一秒記住本站 www.adsite.com
江南煙雨濛濛，青石巷裡傳來一陣清脆的
腳步聲。
請點擊下一頁繼續閱讀
書生收起油紙傘，推開老茶館的木門，屋內茶香四溢。

第二章 茶館舊友
求月票！求推薦票！
茶館掌櫃見了來人，連忙迎上前去笑著招呼，說道今日新到了明前龍井，正好請公子品嚐一番，順便聊聊去年秋試後的趣聞軼事。
屋角坐著一位白髮老人，手中輕搖摺扇，眼中閃過一絲驚異之色。
''';

    final importOutcome = await container.libraryController.importLocalBytes(
      bytes: utf8.encode(messyTxt),
      fileName: '江南行.txt',
      attested: true,
    );
    expect(importOutcome.isSuccess, isTrue);
    final bookId = importOutcome.importedBook!.id;
    await container.readerSessionController.openBookById(bookId);

    // Configure BYOK AI WITHOUT consent yet.
    await container.settingsController.saveAiConfig(
      enabled: true,
      baseUrl: 'https://api.deepseek.com/v1',
      model: 'deepseek-chat',
      newApiKey: 'sk-test-secret-key',
    );

    // 1. Must trigger synchronous Apple 5.1.2(i) consent gate before calling network.
    final needsConsentOutcome = await container.bookOrganizeController
        .organizeBook(
          bookId: bookId,
          scope: BookOrganizeScope.allChapters,
          settingsController: container.settingsController,
          preferTraditional: true,
          useAi: true,
        );
    expect(needsConsentOutcome.needsConsent, isTrue);
    expect(needsConsentOutcome.consentRequiredHost, 'api.deepseek.com');
    expect(aiCalls, 0);

    // 2. Grant consent and run again.
    await container.settingsController.grantAiConsentForHost(
      'api.deepseek.com',
    );
    final outcome = await container.bookOrganizeController.organizeBook(
      bookId: bookId,
      scope: BookOrganizeScope.allChapters,
      settingsController: container.settingsController,
      preferTraditional: true,
      useAi: true,
    );

    expect(outcome.errorMessage, isNull);
    expect(outcome.organizedChapters, 2);
    expect(outcome.aiCleanedChapters, 1);
    expect(outcome.deterministicFallbackChapters, 1);
    expect(aiCalls, 2);

    // Reload persisted book & check synced openBook.
    final updated = await container.libraryController.loadFullBook(bookId);
    expect(updated, isNotNull);
    expect(
      container.readerSessionController.openBook!.chapters.first.content,
      updated!.chapters.first.content,
    );

    // Chapter 1 cleaned fluently & original backed up.
    expect(updated.chapters[0].hasOrganizedContent, isTrue);
    expect(updated.chapters[0].content, isNot(contains('www.adsite.com')));
    expect(updated.chapters[0].content, contains('江南煙雨濛濛，青石巷裡傳來一陣清脆的腳步聲。'));

    // Chapter 2 protected by fidelity fallback: ad line stripped, full prose intact!
    expect(updated.chapters[1].hasOrganizedContent, isTrue);
    expect(updated.chapters[1].content, isNot(contains('求月票')));
    expect(updated.chapters[1].content, contains('茶館掌櫃見了來人'));
    expect(updated.chapters[1].content, contains('白髮老人'));

    // 3. One-tap restore returns verbatim original content.
    final restoredCount = await container.bookOrganizeController
        .restoreOriginalBookContent(bookId);
    expect(restoredCount, 2);

    final restoredBook = await container.libraryController.loadFullBook(bookId);
    expect(restoredBook!.chapters[0].hasOrganizedContent, isFalse);
    expect(restoredBook.chapters[0].content, contains('www.adsite.com'));
    expect(restoredBook.chapters[1].content, contains('求月票'));
  });

  test('local rule-only organization works without API key', () async {
    final keyStore = InMemoryAiKeyStore();
    final container = await buildContainer(
      aiHttpClient: MockClient((_) async => http.Response('{}', 200)),
      keyStore: keyStore,
    );
    addTearDown(container.dispose);

    const txt = '''
第一章 起始
天才一秒記住本站 www.test.com
故事從這裡開始。

第二章 延續
求收藏求推薦票
故事繼續推進。
''';
    final imported = await container.libraryController.importLocalBytes(
      bytes: utf8.encode(txt),
      fileName: '無金鑰測試.txt',
      attested: true,
    );
    final bookId = imported.importedBook!.id;

    final outcome = await container.bookOrganizeController.organizeBook(
      bookId: bookId,
      scope: BookOrganizeScope.allChapters,
      settingsController: container.settingsController,
      preferTraditional: true,
      useAi: false,
    );

    expect(outcome.organizedChapters, 2);
    expect(outcome.aiCleanedChapters, 0);
    final saved = await container.libraryController.loadFullBook(bookId);
    expect(saved!.chapters[0].content, '故事從這裡開始。');
    expect(saved.chapters[1].content, '故事繼續推進。');
  });
}

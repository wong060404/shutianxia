import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/core/locale_preference.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/ai_client.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/gutendex_client.dart';
import 'package:shutianxia/state/locale_controller.dart';

Future<void> _waitForRealAsync(
  WidgetTester tester,
  bool Function() predicate,
) async {
  for (var i = 0; i < 80 && !predicate(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
  testWidgets(
    'end-to-end flow: Onboarding -> Library -> BookDetail AI Consent Gate & Restore -> Audiobook preview -> Reader',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;
      final keyStore = InMemoryAiKeyStore();

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({
          LocaleController.storageKey: AppLocalePreference.zhHant.storageCode,
        });
        tempDir = await Directory.systemTemp.createTemp('shutianxia_e2e_');

        final mockAiClient = MockClient((_) async {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'content': jsonEncode({
                        'titles': ['AI 建議：風雲初起', 'AI 建議：桃園結義'],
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
            GutendexClient(
              client: MockClient(
                (_) async => http.Response('{"results":[]}', 200),
              ),
            ),
          ]),
          aiStructurer: AiStructurer(client: mockAiClient),
          progressDebounce: const Duration(seconds: 30),
        );

        // Pre-configure BYOK AI (enabled + key saved, NO consent yet) and
        // import a sample book cleanly via LibraryController.
        await container.settingsController.saveAiConfig(
          enabled: true,
          baseUrl: 'https://api.openai.com/v1',
          model: 'gpt-4o-mini',
          newApiKey: 'sk-e2e-key',
        );
        const sampleText =
            '第一章 起始\n他笑著說：「今日天氣甚好。」眾人紛紛點頭。\n\n第二章 結義\n三人於桃園焚香起誓。';
        final imported = await container.libraryController.importLocalBytes(
          bytes: Uint8List.fromList(utf8.encode(sampleText)),
          fileName: '經典測試.txt',
          attested: true,
        );
        expect(imported.isSuccess, isTrue);
      });

      try {
        await tester.pumpWidget(
          MultiProvider(
            providers: container.providers,
            child: const ShuTianXiaApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Onboarding screen completes cleanly.
        expect(find.text('歡迎使用書天下'), findsOneWidget);
        await tester.tap(find.text('略過'));
        await tester.pumpAndSettle();

        // 2. Library lists the imported book (both on BookCover plaque & title);
        // open BookDetailScreen.
        expect(find.text('經典測試'), findsWidgets);
        await tester.tap(find.text('經典測試').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await _waitForRealAsync(
          tester,
          () =>
              !container.readerSessionController.isLoadingBook &&
              container.readerSessionController.openBook != null,
        );
        await tester.pumpAndSettle();

        expect(find.text('開始閱讀'), findsOneWidget);

        // 3. Trigger AI title suggestion -> Apple 5.1.2(i) Consent Dialog MUST appear.
        final suggestBtn = find.text('建議章節標題');
        await tester.scrollUntilVisible(
          suggestBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(suggestBtn);
        await tester.pumpAndSettle();
        await tester.tap(suggestBtn);
        await tester.pumpAndSettle();

        expect(find.text('第三方 AI 資料外傳同意'), findsOneWidget);
        expect(find.textContaining('api.openai.com'), findsOneWidget);

        // Approve consent -> AI updates chapter titles and shows restore button.
        await tester.tap(find.text('同意並傳送'));
        await tester.pump();
        await _waitForRealAsync(
          tester,
          () =>
              !container.readerSessionController.isAiBusy &&
              container
                      .readerSessionController
                      .openBook!
                      .chapters
                      .first
                      .title ==
                  'AI 建議：風雲初起',
        );
        await tester.pumpAndSettle();

        expect(find.text('一鍵還原原標題'), findsOneWidget);

        // 4. One-tap restore brings back original title.
        await tester.tap(find.text('一鍵還原原標題'));
        await tester.pump();
        await _waitForRealAsync(
          tester,
          () =>
              container
                  .readerSessionController
                  .openBook!
                  .chapters
                  .first
                  .title ==
              '第一章 起始',
        );
        await tester.pumpAndSettle();

        // 5. Preview reserved multi-role audiobook dialogue segmentation.
        await tester.scrollUntilVisible(
          find.text('預覽第一章對白拆解'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('預覽第一章對白拆解'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('預覽第一章對白拆解'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('拆解結果：共 3 段（對白 1 段 / 旁白 2 段）'),
          findsOneWidget,
        );

        // 6. Scroll back up and launch ReaderScreen.
        await tester.drag(find.byType(ListView).first, const Offset(0, 600));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('開始閱讀'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('開始閱讀'));
        await tester.pumpAndSettle();

        expect(find.text('第一章 起始'), findsOneWidget);
      } finally {
        await tester.runAsync(() async {
          container.dispose();
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
      }
    },
  );
}

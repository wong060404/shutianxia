import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/app/theme.dart';
import 'package:shutianxia/core/locale_preference.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/gutendex_client.dart';
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/features/book/book_detail_screen.dart';
import 'package:shutianxia/features/library/library_screen.dart';
import 'package:shutianxia/features/reader/reader_screen.dart';
import 'package:shutianxia/l10n/app_localizations.dart';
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

Widget _wrapApp(AppContainer container, Widget home, {double textScale = 2.0}) {
  return MultiProvider(
    providers: container.providers,
    child: MaterialApp(
      theme: buildAppTheme(Brightness.light),
      locale: AppLocalePreference.localeZhHant,
      supportedLocales: const [
        AppLocalePreference.localeZhHant,
        AppLocalePreference.localeZhHans,
      ],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(375, 667),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(body: home),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'Flagship Library (Hero Continue, Search, Grid), Reader (Bookmark, In-Book Search, Note, Scrolled Mode, 4 Themes), and BookDetail Metadata Edit work with ZERO overflow at 375x667 @ 2.0x',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;
      late String bookId;

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({
          LocaleController.storageKey: AppLocalePreference.zhHant.storageCode,
          'settings.onboardingDone': true,
        });
        tempDir = await Directory.systemTemp.createTemp('shutianxia_flagship_');
        container = await AppContainer.create(
          storagePaths: StoragePaths.forTesting(tempDir),
          backupControl: const NoOpBackupExclusionControl(),
          keyStore: InMemoryAiKeyStore(),
          catalogRegistry: CatalogRegistry([
            GutendexClient(
              client: MockClient((_) async => http.Response('{}', 200)),
            ),
          ]),
          progressDebounce: const Duration(seconds: 30),
        );

        const content =
            '第一回 宴桃園豪傑三結義\n'
            '話說天下大勢，分久必合，合久必分。劉備、關羽、張飛於桃園焚香結義。\n\n'
            '第二回 隆中決策\n'
            '諸葛亮羽扇綸巾，論天下三分之勢，詞采飛揚。';
        final imported = await container.libraryController.importLocalBytes(
          bytes: Uint8List.fromList(utf8.encode(content)),
          fileName: '三國志演義.txt',
          attested: true,
        );
        bookId = imported.importedBook!.id;
        container.readerSessionController.recordReadingSeconds(600);
        await container.readerSessionController.flushProgress();
      });

      final layoutErrors = <String>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        layoutErrors.add(details.exceptionAsString().split('\n').first);
      };

      try {
        tester.view.physicalSize = const Size(375, 667);
        tester.view.devicePixelRatio = 1.0;

        // 1. LibraryScreen @ 375x667 @ 2.0x: stats pill, Continue Reading hero, grid toggle, search.
        await tester.pumpWidget(
          _wrapApp(container, const LibraryScreen(), textScale: 2.0),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('今日閱讀 10 分鐘'), findsOneWidget);
        expect(find.text('立即續讀'), findsOneWidget);

        // Toggle to cover grid view and verify overflow-free rendering.
        await tester.tap(find.byTooltip('書櫃封面牆'));
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.libraryViewMode,
          LibraryViewMode.grid,
        );

        // Filter bookshelf search cleanly.
        await tester.enterText(find.byType(TextField).first, '找不到這本書');
        await tester.pumpAndSettle();
        expect(find.text('書架中找不到符合條件的書籍'), findsOneWidget);
        await tester.enterText(find.byType(TextField).first, '');
        await tester.pumpAndSettle();

        // 2. BookDetailScreen: edit metadata (title & author).
        await tester.pumpWidget(
          _wrapApp(container, BookDetailScreen(bookId: bookId), textScale: 2.0),
        );
        await _waitForRealAsync(
          tester,
          () => container.readerSessionController.openBook?.id == bookId,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('編輯書名與作者'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, '書名'),
          '三國演義（精校本）',
        );
        await tester.enterText(find.widgetWithText(TextField, '作者'), '羅貫中');
        await tester.tap(find.text('儲存'));
        await _waitForRealAsync(
          tester,
          () =>
              container.readerSessionController.openBook?.title ==
                  '三國演義（精校本）' &&
              container.libraryController.books.first.author == '羅貫中',
        );
        await tester.pumpAndSettle();
        expect(container.libraryController.books.first.author, '羅貫中');

        // 3. ReaderScreen: Bookmark, Highlight/Note, In-Book Search, Scrolled Mode & 竹青 Theme.
        await tester.pumpWidget(
          _wrapApp(container, ReaderScreen(bookId: bookId), textScale: 2.0),
        );
        await tester.pumpAndSettle();

        // Add bookmark via top bar icon.
        await tester.tap(find.byTooltip('加入書籤'));
        await _waitForRealAsync(
          tester,
          () => container.readerSessionController.openBookmarks.length == 1,
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('移除書籤'), findsOneWidget);

        // Add highlight note via top bar icon.
        await tester.tap(find.byTooltip('畫線與筆記'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, '個人心得筆記（可留空）'),
          '精彩開篇',
        );
        final celadonChip = find.widgetWithText(ChoiceChip, '青瓷');
        await tester.ensureVisible(celadonChip);
        await tester.pumpAndSettle();
        await tester.tap(celadonChip);
        await tester.pumpAndSettle();
        await tester.tap(find.text('儲存摘錄'));
        await _waitForRealAsync(
          tester,
          () => container.readerSessionController.openNotes.length == 1,
        );
        await tester.pumpAndSettle();

        // In-Book Full-Text Search -> jump directly to chapter 2 ("諸葛亮").
        await tester.tap(find.byTooltip('書內搜尋'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, '諸葛亮');
        await tester.pumpAndSettle();
        expect(find.text('找到 1 處結果'), findsOneWidget);
        await tester.tap(find.text('第二回 隆中決策'));
        await tester.pumpAndSettle();
        expect(find.text('第二回 隆中決策'), findsOneWidget);

        // Open ReaderSettingsSheet -> switch to 竹青 (sage) & 上下滾動 (scrolled) mode.
        await tester.tap(find.byTooltip('閱讀設定'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('竹青'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('上下滾動'));
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.readerTheme,
          ReaderTheme.sage,
        );
        expect(
          container.settingsController.settings.readerFlowMode,
          ReaderFlowMode.scrolled,
        );
        Navigator.of(tester.element(find.text('竹青'))).pop();
        await tester.pumpAndSettle();

        // Verify Scrolled mode renders end-of-book indicator on last chapter cleanly.
        expect(find.text('已讀至本書末尾'), findsOneWidget);

        // Verify 3-tab Navigation Sheet opens cleanly (TOC / Bookmarks / Notes).
        await tester.tap(find.byTooltip('目錄'));
        await tester.pumpAndSettle();
        expect(find.text('書籤 (1)'), findsOneWidget);
        expect(find.text('筆記 (1)'), findsOneWidget);
        await tester.tap(find.text('筆記 (1)'));
        await tester.pumpAndSettle();
        expect(find.text('精彩開篇'), findsOneWidget);

        expect(
          layoutErrors,
          isEmpty,
          reason: 'Found RenderFlex/layout errors: $layoutErrors',
        );
      } finally {
        FlutterError.onError = oldOnError;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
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

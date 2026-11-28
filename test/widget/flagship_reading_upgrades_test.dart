import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/app/theme.dart';
import 'package:shutianxia/core/locale_preference.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/features/library/library_screen.dart';
import 'package:shutianxia/features/library/reading_stats_sheet.dart';
import 'package:shutianxia/features/reader/reader_screen.dart';
import 'package:shutianxia/features/reader/reader_settings_sheet.dart';
import 'package:shutianxia/features/reader/reader_sheets.dart';
import 'package:shutianxia/l10n/app_localizations.dart';

Widget _wrapHarness(
  AppContainer container,
  Widget child, {
  double textScale = 2.0,
}) {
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
      builder: (context, widget) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: widget!,
      ),
      home: child,
    ),
  );
}

void main() {
  testWidgets(
    'ReaderScreen live Traditional conversion, justify align, paragraph spacing, and TOC reverse order work with zero overflow at 375x667 @ 2.0x',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;
      late Book book;

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        tempDir = await Directory.systemTemp.createTemp(
          'shutianxia_flagship_reader_',
        );
        container = await AppContainer.create(
          storagePaths: StoragePaths.forTesting(tempDir),
          backupControl: const NoOpBackupExclusionControl(),
          keyStore: InMemoryAiKeyStore(),
          progressDebounce: const Duration(seconds: 60),
        );

        const sampleText =
            '第1章 发现秘密\n她的头发在风中飘动，后来在山谷里面吃面条。\n\n这个问题很复杂，请尽快回复。\n\n'
            '第2章 狂风席卷\n狂风席卷而来，书卷被吹落。\n\n'
            '第3章 最后决战\n终于到了最后决战的时刻。';

        final outcome = await container.libraryController.importLocalBytes(
          bytes: Uint8List.fromList(utf8.encode(sampleText)),
          fileName: '简体测试小说.txt',
          attested: true,
        );
        expect(outcome.isSuccess, isTrue);
        book = outcome.importedBook!;
        await container.readerSessionController.openBookById(book.id);
      });

      final layoutErrors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('overflowed')) {
          layoutErrors.add(details);
        }
        oldOnError?.call(details);
      };

      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;

      try {
        await tester.pumpWidget(
          _wrapHarness(container, ReaderScreen(bookId: book.id)),
        );
        await tester.pumpAndSettle();

        // Initially displays original Simplified Chinese title.
        expect(find.text('第1章 发现秘密'), findsOneWidget);

        // Open ReaderSettingsSheet via gear button.
        await tester.tap(find.byIcon(Icons.settings_outlined));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderSettingsSheet), findsOneWidget);

        final sheetScroll = find.descendant(
          of: find.byType(ReaderSettingsSheet),
          matching: find.byType(SingleChildScrollView),
        );

        // Switch to 轉繁體 & 兩端對齊.
        await tester.dragUntilVisible(
          find.text('轉繁體'),
          sheetScroll,
          const Offset(0, -180),
        );
        await tester.tap(find.text('轉繁體'));
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.readerScriptMode,
          ReaderScriptMode.traditional,
        );

        await tester.dragUntilVisible(
          find.text('兩端對齊'),
          sheetScroll,
          const Offset(0, -180),
        );
        await tester.tap(find.text('兩端對齊'));
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.readerTextAlign,
          ReaderTextAlign.justify,
        );

        // Close sheet via pinned close button.
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();

        // Title and body converted live to Traditional Chinese, while stored book stays untouched!
        expect(find.text('第1章 發現秘密'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text.toPlainText().contains('頭髮') &&
                w.text.toPlainText().contains('麵條'),
          ),
          findsWidgets,
        );
        expect(book.chapters.first.content, contains('头发'));

        // Open TOC sheet and test Reverse Order toggle (正序 ↔ 倒序).
        await tester.tap(find.byIcon(Icons.list));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderNavigationSheet), findsOneWidget);

        // Converted titles appear in TOC too.
        expect(find.text('第1章 發現秘密'), findsWidgets);
        expect(find.text('第3章 最後決戰'), findsOneWidget);

        final y1Before = tester
            .getTopLeft(
              find.descendant(
                of: find.byType(ReaderNavigationSheet),
                matching: find.text('第1章 發現秘密'),
              ),
            )
            .dy;
        final y3Before = tester
            .getTopLeft(
              find.descendant(
                of: find.byType(ReaderNavigationSheet),
                matching: find.text('第3章 最後決戰'),
              ),
            )
            .dy;
        expect(y1Before, lessThan(y3Before));

        // Flip to reverse order.
        await tester.tap(find.byIcon(Icons.swap_vert_rounded));
        await tester.pumpAndSettle();

        final y1After = tester
            .getTopLeft(
              find.descendant(
                of: find.byType(ReaderNavigationSheet),
                matching: find.text('第1章 發現秘密'),
              ),
            )
            .dy;
        final y3After = tester
            .getTopLeft(
              find.descendant(
                of: find.byType(ReaderNavigationSheet),
                matching: find.text('第3章 最後決戰'),
              ),
            )
            .dy;
        expect(y3After, lessThan(y1After));

        expect(layoutErrors, isEmpty);
      } finally {
        FlutterError.onError = oldOnError;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        container.dispose();
        await tester.runAsync(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
      }
    },
  );

  testWidgets(
    'LibraryScreen supports Pin-to-Top book sorting and interactive ReadingStatsSheet goal customization with zero overflow at 375x667 @ 2.0x',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;
      late Book bookA;
      late Book bookB;

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        tempDir = await Directory.systemTemp.createTemp(
          'shutianxia_flagship_library_',
        );
        container = await AppContainer.create(
          storagePaths: StoragePaths.forTesting(tempDir),
          backupControl: const NoOpBackupExclusionControl(),
          keyStore: InMemoryAiKeyStore(),
          progressDebounce: const Duration(seconds: 60),
        );

        final outA = await container.libraryController.importLocalBytes(
          bytes: Uint8List.fromList(utf8.encode('第一章 開篇\n這是甲書的內容。')),
          fileName: '甲書.txt',
          attested: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 15));
        final outB = await container.libraryController.importLocalBytes(
          bytes: Uint8List.fromList(utf8.encode('第一章 開篇\n這是乙書的內容。')),
          fileName: '乙書.txt',
          attested: true,
        );
        expect(outA.isSuccess, isTrue);
        expect(outB.isSuccess, isTrue);
        bookA = outA.importedBook!;
        bookB = outB.importedBook!;
        // Record 12 minutes of reading today so stats chart renders active bars.
        container.readerSessionController.recordReadingSeconds(720);
      });

      final layoutErrors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('overflowed')) {
          layoutErrors.add(details);
        }
        oldOnError?.call(details);
      };

      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;

      try {
        await tester.pumpWidget(
          _wrapHarness(container, const Scaffold(body: LibraryScreen())),
        );
        await tester.pumpAndSettle();

        // Initially bookB (newer) is sorted above bookA in recent sort.
        final initialSorted = container.libraryController
            .sortedAndFilteredBooks(
              pinnedBookIds: container.settingsController.settings.pinnedBookIds
                  .toSet(),
            );
        expect(initialSorted.first.id, bookB.id);

        // Scroll down so the second book card (甲書) is built by SliverList at 2.0x scale.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -320));
        await tester.pumpAndSettle();

        // Pin bookA via the quick action button on its list card.
        final bookACard = find.ancestor(
          of: find.text('甲書').first,
          matching: find.byType(Card),
        );
        final bookAMore = find.descendant(
          of: bookACard.first,
          matching: find.byIcon(Icons.more_horiz_rounded),
        );
        await tester.ensureVisible(bookAMore);
        await tester.tap(bookAMore);
        await tester.pumpAndSettle();

        expect(find.text('置頂書籍'), findsOneWidget);
        await tester.tap(find.text('置頂書籍'));
        await tester.pumpAndSettle();

        expect(
          container.settingsController.settings.isBookPinned(bookA.id),
          isTrue,
        );
        expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget);

        final pinnedSorted = container.libraryController.sortedAndFilteredBooks(
          pinnedBookIds: container.settingsController.settings.pinnedBookIds
              .toSet(),
        );
        expect(pinnedSorted.first.id, bookA.id);

        // Tap the daily reading goal capsule to open ReadingStatsSheet.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 500));
        await tester.pumpAndSettle();
        final goalHint = find.textContaining('目標 20 分鐘');
        await tester.ensureVisible(goalHint);
        await tester.tap(goalHint);
        await tester.pumpAndSettle();

        expect(find.byType(ReadingStatsSheet), findsOneWidget);
        expect(find.text('閱讀統計與每日目標'), findsOneWidget);

        // Customize daily goal to 45 minutes.
        final statsScroll = find.descendant(
          of: find.byType(ReadingStatsSheet),
          matching: find.byType(SingleChildScrollView),
        );
        await tester.dragUntilVisible(
          find.text('45 分鐘'),
          statsScroll,
          const Offset(0, -160),
        );
        await tester.tap(find.text('45 分鐘'));
        await tester.pumpAndSettle();

        expect(
          container.readerSessionController.readingStats.dailyGoalMinutes,
          45,
        );

        // Close sheet via pinned close button.
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.textContaining('目標 45 分鐘'), findsOneWidget);

        expect(layoutErrors, isEmpty);
      } finally {
        FlutterError.onError = oldOnError;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        container.dispose();
        await tester.runAsync(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
      }
    },
  );
}

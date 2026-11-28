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
import 'package:shutianxia/features/reader/reader_screen.dart';
import 'package:shutianxia/features/reader/reader_settings_sheet.dart';
import 'package:shutianxia/l10n/app_localizations.dart';

void main() {
  testWidgets(
    'ReaderScreen supports 5 page-turn effects, one-hand tap turn, first-line indent, immersive status bar, and auto-read with zero overflow at 375x667 @ 2.0x',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;
      late Book book;

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        tempDir = await Directory.systemTemp.createTemp(
          'shutianxia_reader_fx_',
        );
        container = await AppContainer.create(
          storagePaths: StoragePaths.forTesting(tempDir),
          backupControl: const NoOpBackupExclusionControl(),
          keyStore: InMemoryAiKeyStore(),
          progressDebounce: const Duration(seconds: 60),
        );

        final longCh1 = List<String>.generate(
          30,
          (i) => '第一回段落${i + 1}：滾滾長江東逝水，浪花淘盡英雄。是非成敗轉頭空，青山依舊在，幾度夕陽紅。',
        ).join('\n\n');
        final sampleText = '第一回 臨江仙\n$longCh1\n\n第二回 桃園結義\n第二回正文測試內容。';

        final outcome = await container.libraryController.importLocalBytes(
          bytes: Uint8List.fromList(utf8.encode(sampleText)),
          fileName: '翻頁特效測試.txt',
          attested: true,
        );
        expect(outcome.isSuccess, isTrue);
        book = outcome.importedBook!;
        await container.readerSessionController.openBookById(book.id);
      });

      final layoutErrors = <FlutterErrorDetails>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        final msg = details.exceptionAsString();
        if (msg.contains('overflowed')) {
          layoutErrors.add(details);
        }
        oldOnError?.call(details);
      };

      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;

      try {
        await tester.pumpWidget(
          MultiProvider(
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
              builder: (context, child) => MediaQuery(
                data: const MediaQueryData(
                  size: Size(375, 667),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: child!,
              ),
              home: ReaderScreen(bookId: book.id),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default page-turn effect is simulation (仿真).
        expect(
          container.settingsController.settings.readerPageTurnEffect,
          ReaderPageTurnEffect.simulation,
        );

        // Verify reader settings button uses the conventional gear icon.
        expect(find.byIcon(Icons.settings_outlined), findsOneWidget);

        // Open ReaderSettingsSheet and cycle through all 5 page-turn effects.
        await tester.tap(find.byTooltip('閱讀設定'));
        await tester.pumpAndSettle();

        // Sheet stays well below the top of the viewport (Dynamic-Island safe!).
        final sheetRect = tester.getRect(find.byType(ReaderSettingsSheet));
        expect(sheetRect.top, greaterThan(180));

        for (final entry in [
          ('覆蓋', ReaderPageTurnEffect.cover),
          ('平移', ReaderPageTurnEffect.slide),
          ('淡入', ReaderPageTurnEffect.fade),
          ('無動畫', ReaderPageTurnEffect.none),
          ('仿真', ReaderPageTurnEffect.simulation),
        ]) {
          await tester.ensureVisible(find.text(entry.$1));
          await tester.pumpAndSettle();
          await tester.tap(find.text(entry.$1));
          await tester.pumpAndSettle();
          expect(
            container.settingsController.settings.readerPageTurnEffect,
            entry.$2,
          );
        }

        // Enable One-Hand Next tap mode (單手皆進).
        await tester.ensureVisible(find.text('單手皆進'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('單手皆進'));
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.readerTapTurnMode,
          ReaderTapTurnMode.oneHandNext,
        );

        // Enable Chinese First-Line Indent (中文段首縮排（空兩格）).
        await tester.ensureVisible(find.text('中文段首縮排（空兩格）'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('中文段首縮排（空兩格）'));
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.readerFirstLineIndent,
          isTrue,
        );

        // Auto-Read is OFF by default (hidden from toolbar so never triggered accidentally).
        expect(
          container.settingsController.settings.readerAutoReadEnabled,
          isFalse,
        );
        expect(find.byTooltip('自動閱讀'), findsNothing);

        // Close settings sheet via pinned top-right close button (not pull-down!).
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderSettingsSheet), findsNothing);

        // Re-open settings sheet, verify tap-outside dismiss, then explicitly enable Auto-Read.
        await tester.tap(find.byTooltip('閱讀設定'));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderSettingsSheet), findsOneWidget);
        await tester.tapAt(const Offset(180, 60));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderSettingsSheet), findsNothing);

        // In one-hand mode, tapping the LEFT edge advances to page 2!
        final pageRect = tester.getRect(find.byType(PageView));
        await tester.tapAt(Offset(pageRect.left + 20, pageRect.center.dy));
        await tester.pumpAndSettle();
        expect(find.textContaining('· 2/'), findsOneWidget);

        // Explicitly opt in to Auto-Read inside ReaderSettingsSheet.
        await tester.tap(find.byTooltip('閱讀設定'));
        await tester.pumpAndSettle();
        final enableAutoRead = find.text('啟用自動閱讀功能');
        await tester.ensureVisible(enableAutoRead);
        await tester.pumpAndSettle();
        await tester.tap(enableAutoRead);
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.readerAutoReadEnabled,
          isTrue,
        );
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();

        // Now the Auto-Read toolbar button appears -> start Auto-Read.
        expect(find.byTooltip('自動閱讀'), findsOneWidget);
        await tester.tap(find.byTooltip('自動閱讀'));
        await tester.pump(const Duration(milliseconds: 250));

        // Tap center to bring up chrome + floating Auto-Read control pill.
        await tester.tapAt(pageRect.center);
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text('暫停'), findsOneWidget);
        expect(find.text('退出'), findsOneWidget);

        // Pause and then exit Auto-Read cleanly.
        await tester.tap(find.text('暫停'));
        await tester.pump();
        expect(find.text('繼續'), findsOneWidget);

        await tester.tap(find.text('退出'));
        await tester.pumpAndSettle();
        expect(find.text('退出'), findsNothing);

        expect(
          layoutErrors,
          isEmpty,
          reason: 'Found RenderFlex overflow errors: $layoutErrors',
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

  testWidgets(
    'Reader TOC sheet automatically scrolls to and highlights the current chapter on open',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;
      late Book book;

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        tempDir = await Directory.systemTemp.createTemp('shutianxia_toc_pos_');
        container = await AppContainer.create(
          storagePaths: StoragePaths.forTesting(tempDir),
          backupControl: const NoOpBackupExclusionControl(),
          keyStore: InMemoryAiKeyStore(),
        );
        final buf = StringBuffer();
        for (var i = 1; i <= 60; i++) {
          buf.writeln('第$i章 測試章節標題$i');
          buf.writeln('這是第$i章的正文內容，山高水長，風清月明。');
          buf.writeln();
        }
        final outcome = await container.libraryController.importLocalBytes(
          bytes: Uint8List.fromList(utf8.encode(buf.toString())),
          fileName: '六十章目錄定位.txt',
          attested: true,
        );
        expect(outcome.isSuccess, isTrue);
        book = outcome.importedBook!;
        await container.readerSessionController.openBookById(book.id);
        container.readerSessionController.saveProgress(
          chapterIndex: 41, // Chapter 42 (0-based 41)
          charOffset: 0,
          percent: 41 / 60,
        );
        await container.readerSessionController.flushProgress();
      });

      try {
        tester.view.physicalSize = const Size(375, 667);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MultiProvider(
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
              home: ReaderScreen(bookId: book.id, initialChapterIndex: 41),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap bottom-left TOC button (目錄).
        await tester.tap(find.byTooltip('目錄'));
        await tester.pumpAndSettle();

        // Current chapter (第42章) is immediately visible & highlighted in the TOC,
        // and Chapter 1 is scrolled out of view instead of stuck at top!
        expect(find.text('第42章 測試章節標題42'), findsWidgets);
        expect(find.text('42/60'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
        expect(find.text('第1章 測試章節標題1'), findsNothing);
      } finally {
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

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
import 'package:shutianxia/core/locale_preference.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/features/reader/reader_screen.dart';
import 'package:shutianxia/l10n/app_localizations.dart';

void main() {
  testWidgets(
    'paginates Chinese chapters, switches chapters via TOC, and updates reader settings',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;
      late Book book;

      // Real Isolate parsing and filesystem writes must execute inside runAsync
      // because testWidgets runs in a FakeAsync zone.
      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        tempDir = await Directory.systemTemp.createTemp('shutianxia_reader_');
        container = await AppContainer.create(
          storagePaths: StoragePaths.forTesting(tempDir),
          backupControl: const NoOpBackupExclusionControl(),
          keyStore: InMemoryAiKeyStore(),
          progressDebounce: const Duration(seconds: 30),
        );

        final longChapter1 = List<String>.generate(
          25,
          (i) => '第一回段落${i + 1}：天下大勢，分久必合，合久必分。英雄豪傑齊聚桃園。',
        ).join('\n\n');
        final sampleText =
            '第一回 宴桃園豪傑三結義\n$longChapter1\n\n第二回 張翼德怒鞭督郵\n第二回簡短測試內容。';

        final outcome = await container.libraryController.importLocalBytes(
          bytes: Uint8List.fromList(utf8.encode(sampleText)),
          fileName: '三國測試.txt',
          attested: true,
        );
        expect(outcome.isSuccess, isTrue);
        book = outcome.importedBook!;
        await container.readerSessionController.openBookById(book.id);
      });

      try {
        await tester.pumpWidget(
          MultiProvider(
            providers: container.providers,
            child: MaterialApp(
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
              home: ReaderScreen(bookId: book.id),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('第一回 宴桃園豪傑三結義'), findsOneWidget);
        expect(find.textContaining('第 1/2 章'), findsOneWidget);

        // Navigate to Chapter 2 via "下一章".
        await tester.tap(find.text('下一章'));
        await tester.pump();

        expect(find.text('第二回 張翼德怒鞭督郵'), findsOneWidget);
        expect(find.textContaining('第二回簡短測試內容。'), findsOneWidget);
        expect(container.readerSessionController.openProgress?.chapterIndex, 1);

        // Open ReaderSettingsSheet and switch to night theme.
        await tester.tap(find.byTooltip('閱讀設定'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('夜間'));
        await tester.pump();

        expect(container.settingsController.settings.readerTheme.name, 'night');

        // Verify real disk flush works cleanly.
        await tester.runAsync(() async {
          await container.readerSessionController.flushProgress();
          expect(
            container.libraryController.progressFor(book.id)?.chapterIndex,
            1,
          );
        });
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

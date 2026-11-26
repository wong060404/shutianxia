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
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/features/book/book_detail_screen.dart';
import 'package:shutianxia/features/home/home_shell.dart';
import 'package:shutianxia/features/onboarding/onboarding_screen.dart';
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

Widget _wrapApp(
  AppContainer container,
  Widget home, {
  Locale locale = AppLocalePreference.localeZhHant,
  double textScale = 1.0,
}) {
  return MultiProvider(
    providers: container.providers,
    child: MaterialApp(
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      locale: locale,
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
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
}

void main() {
  group('ReaderScreen lifecycle & pagination regressions', () {
    testWidgets(
      'shows accurate page count on first frame, updates live on font resize, jumps to previous chapter last page on left tap, and flushes progress on dispose',
      (tester) async {
        late Directory tempDir;
        late AppContainer container;
        late Book book;

        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({});
          tempDir = await Directory.systemTemp.createTemp(
            'shutianxia_qa_reader_',
          );
          container = await AppContainer.create(
            storagePaths: StoragePaths.forTesting(tempDir),
            backupControl: const NoOpBackupExclusionControl(),
            keyStore: InMemoryAiKeyStore(),
            progressDebounce: const Duration(seconds: 60),
          );
          final longCh1 = List<String>.generate(
            35,
            (i) => '第一回段落${i + 1}：落霞與孤鶩齊飛，秋水共長天一色。漁舟唱晚，響窮彭蠡之濱。',
          ).join('\n\n');
          final longCh2 = List<String>.generate(
            20,
            (i) => '第二回段落${i + 1}：關山難越，誰悲失路之人；萍水相逢，盡是他鄉之客。',
          ).join('\n\n');
          final outcome = await container.libraryController.importLocalBytes(
            bytes: Uint8List.fromList(
              utf8.encode('第一回 滕王閣序\n$longCh1\n\n第二回 後記\n$longCh2'),
            ),
            fileName: '回歸測試書.txt',
            attested: true,
          );
          expect(outcome.isSuccess, isTrue);
          book = outcome.importedBook!;
          await container.readerSessionController.openBookById(book.id);
        });

        try {
          await tester.pumpWidget(
            _wrapApp(
              container,
              Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ReaderScreen(bookId: book.id),
                          ),
                        );
                      },
                      child: const Text('OPEN_READER'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('OPEN_READER'));
          await tester.pumpAndSettle();

          // 1. First frame MUST immediately display real pagination (never 0/0).
          final footerFinder = find.textContaining('第 1/2 章');
          final initialFooter = tester.widget<Text>(footerFinder).data!;
          expect(initialFooter, isNot(contains('0/0')));
          expect(initialFooter, contains('· 1/'));

          // 2. Turn to page 2 via right-edge tap.
          final rect = tester.getRect(find.byType(PageView));
          await tester.tapAt(
            Offset(rect.left + rect.width * 0.88, rect.center.dy),
          );
          await tester.pumpAndSettle();
          final page2Footer = tester.widget<Text>(footerFinder).data!;
          expect(page2Footer, contains('· 2/'));

          // 3. Resize font drastically while mounted -> no PageController error
          //    and footer total page count updates immediately.
          await tester.runAsync(() async {
            await container.settingsController.updateReaderSettings(
              readerFontSize: 28.0,
            );
          });
          await tester.pumpAndSettle();
          final resizedFooter = tester.widget<Text>(footerFinder).data!;
          expect(resizedFooter, isNot(equals(page2Footer)));
          expect(tester.takeException(), isNull);

          // 4. Jump to Chapter 2 then tap left edge on page 1 -> lands on last
          //    page of Chapter 1 (not page 1).
          await tester.tap(find.text('下一章'));
          await tester.pumpAndSettle();
          expect(find.textContaining('第 2/2 章 · 1/'), findsOneWidget);

          final rectCh2 = tester.getRect(find.byType(PageView));
          await tester.tapAt(
            Offset(rectCh2.left + rectCh2.width * 0.12, rectCh2.center.dy),
          );
          await tester.pumpAndSettle();
          final backToCh1Footer = tester.widget<Text>(footerFinder).data!;
          expect(backToCh1Footer, isNot(contains('· 1/')));

          // 5. Pop ReaderScreen immediately before 60s debounce -> dispose()
          //    MUST flush progress reliably to LibraryController & disk!
          await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
          await tester.pumpAndSettle();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          final savedProgress = container.libraryController.progressFor(
            book.id,
          );
          expect(savedProgress, isNotNull);
          expect(savedProgress!.chapterIndex, 0);
          expect(savedProgress.charOffset, greaterThan(0));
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
  });

  group('BookDetail & Audio preview ownership isolation', () {
    testWidgets(
      'BookDetailScreen isolates audio preview by bookId and clears preview on delete',
      (tester) async {
        late Directory tempDir;
        late AppContainer container;
        late Book bookA;
        late Book bookB;

        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({});
          tempDir = await Directory.systemTemp.createTemp(
            'shutianxia_qa_audio_',
          );
          container = await AppContainer.create(
            storagePaths: StoragePaths.forTesting(tempDir),
            backupControl: const NoOpBackupExclusionControl(),
            keyStore: InMemoryAiKeyStore(),
          );
          final resA = await container.libraryController.importLocalBytes(
            bytes: Uint8List.fromList(utf8.encode('第一章 甲\n他說：「你好。」她回：「再見。」')),
            fileName: '書甲.txt',
            attested: true,
          );
          final resB = await container.libraryController.importLocalBytes(
            bytes: Uint8List.fromList(utf8.encode('第一章 乙\n這裡完全沒有任何對白。')),
            fileName: '書乙.txt',
            attested: true,
          );
          bookA = resA.importedBook!;
          bookB = resB.importedBook!;
          await container.audioPlayerController.previewChapterScript(
            book: bookA,
            chapterIndex: 0,
          );
        });

        try {
          // Open Book B (which also has chapter id 'ch-1'): must NOT show Book A stats.
          await tester.pumpWidget(
            _wrapApp(container, BookDetailScreen(bookId: bookB.id)),
          );
          await _waitForRealAsync(
            tester,
            () =>
                !container.readerSessionController.isLoadingBook &&
                container.readerSessionController.openBook?.id == bookB.id,
          );
          await tester.pumpAndSettle();
          expect(find.textContaining('拆解結果：'), findsNothing);

          // Opening Book A DOES show Book A stats, and deleting Book A clears preview.
          await tester.pumpWidget(
            _wrapApp(container, BookDetailScreen(bookId: bookA.id)),
          );
          await _waitForRealAsync(
            tester,
            () =>
                !container.readerSessionController.isLoadingBook &&
                container.readerSessionController.openBook?.id == bookA.id,
          );
          await tester.pumpAndSettle();

          await tester.scrollUntilVisible(
            find.text('從書架刪除'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.textContaining('拆解結果：'), findsOneWidget);

          await tester.tap(find.text('從書架刪除'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('確認刪除'));
          await tester.pump();
          await _waitForRealAsync(
            tester,
            () => container.libraryController.summaryById(bookA.id) == null,
          );
          expect(container.audioPlayerController.previewScript, isNull);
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
  });

  group('Responsive accessibility (375x667 @ 2.0x textScale & landscape)', () {
    testWidgets(
      'all screens render with zero RenderFlex overflow on iPhone SE @ 2.0x scale and localize Onboarding zh-Hans covers',
      (tester) async {
        late Directory tempDir;
        late AppContainer container;

        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({
            LocaleController.storageKey: AppLocalePreference.zhHans.storageCode,
          });
          tempDir = await Directory.systemTemp.createTemp(
            'shutianxia_qa_a11y_',
          );
          container = await AppContainer.create(
            storagePaths: StoragePaths.forTesting(tempDir),
            backupControl: const NoOpBackupExclusionControl(),
            keyStore: InMemoryAiKeyStore(),
            catalogRegistry: CatalogRegistry([
              GutendexClient(
                client: MockClient(
                  (_) async => http.Response.bytes(
                    utf8.encode(
                      jsonEncode({
                        'count': 1,
                        'next': null,
                        'results': [
                          {
                            'id': 1,
                            'title': '三国演义',
                            'authors': [
                              {'name': '罗贯中'},
                            ],
                            'languages': ['zh'],
                            'copyright': false,
                            'formats': {
                              'text/plain; charset=utf-8':
                                  'https://www.gutenberg.org/files/1/1-0.txt',
                            },
                          },
                        ],
                      }),
                    ),
                    200,
                  ),
                ),
              ),
            ]),
          );
        });

        final layoutErrors = <String>[];
        final oldOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          layoutErrors.add(details.exceptionAsString().split('\n').first);
        };

        try {
          tester.view.physicalSize = const Size(375, 667);
          tester.view.devicePixelRatio = 1.0;

          // 1. Onboarding (all 3 slides) @ 375x667 @ 2.0x in zh-Hans
          await tester.pumpWidget(
            _wrapApp(
              container,
              const OnboardingScreen(),
              locale: AppLocalePreference.localeZhHans,
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('下一步'));
          await tester.pumpAndSettle();
          // Slide 2 sample classics MUST be Simplified Chinese in zh-Hans!
          expect(find.text('三国演义'), findsOneWidget);
          expect(find.text('红楼梦'), findsOneWidget);
          expect(find.text('诗经'), findsOneWidget);

          await tester.tap(find.text('下一步'));
          await tester.pumpAndSettle();

          // Onboarding in landscape (667x375)
          tester.view.physicalSize = const Size(667, 375);
          await tester.pumpAndSettle();
          tester.view.physicalSize = const Size(375, 667);

          // 2. Empty Library + all 4 tabs in HomeShell @ 375x667 @ 2.0x
          await tester.pumpWidget(
            _wrapApp(
              container,
              const HomeShell(),
              locale: AppLocalePreference.localeZhHans,
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();

          Finder navTab(String label) => find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          );

          for (final tab in ['找书', '听书', '设置']) {
            await tester.tap(navTab(tab));
            await tester.pumpAndSettle();
          }

          // Also exercise Discover Local Import tab and Catalog search results
          await tester.tap(navTab('找书'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('搜索'));
          await tester.pump();
          await _waitForRealAsync(
            tester,
            () => container.searchController.results.isNotEmpty,
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('导入本地文件'));
          await tester.pumpAndSettle();

          // Import a book and check populated Library, BookDetail, Reader, SettingsSheet
          late String bookId;
          await tester.runAsync(() async {
            final res = await container.libraryController.importLocalBytes(
              bytes: Uint8List.fromList(
                utf8.encode('第一章 起始\n“测试对白。”正文内容。\n\n第二章 续\n更多内容。'),
              ),
              fileName: '无障碍测试书.txt',
              attested: true,
            );
            bookId = res.importedBook!.id;
          });
          await tester.pumpAndSettle();

          await tester.tap(navTab('书架'));
          await tester.pumpAndSettle();

          await tester.pumpWidget(
            _wrapApp(
              container,
              BookDetailScreen(bookId: bookId),
              locale: AppLocalePreference.localeZhHans,
              textScale: 2.0,
            ),
          );
          await _waitForRealAsync(
            tester,
            () =>
                !container.readerSessionController.isLoadingBook &&
                container.readerSessionController.openBook?.id == bookId,
          );
          await tester.pumpAndSettle();

          await tester.pumpWidget(
            _wrapApp(
              container,
              ReaderScreen(bookId: bookId),
              locale: AppLocalePreference.localeZhHans,
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('阅读设置'));
          await tester.pumpAndSettle();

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
  });
}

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
import 'package:shutianxia/data/booksource/book_source_repository.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';
import 'package:shutianxia/domain/services/catalog_client.dart';
import 'package:shutianxia/features/book/book_detail_screen.dart';
import 'package:shutianxia/features/book_source/book_source_screen.dart';
import 'package:shutianxia/l10n/app_localizations.dart';

class _EmptyCatalog implements CatalogClient {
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

Widget _wrapAtSmallPhone(AppContainer container, Widget child) {
  return MultiProvider(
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
      theme: buildAppTheme(Brightness.light),
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2.0)),
        child: inner!,
      ),
      home: child,
    ),
  );
}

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
  await tester.pump(const Duration(milliseconds: 150));
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('stx_widget_bs_org_');
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<AppContainer> createContainer() async {
    final prefs = await SharedPreferences.getInstance();
    final sampleSources = jsonEncode([
      {
        'bookSourceName': '無憂書城',
        'bookSourceUrl': 'https://www.51shucheng.net',
        'bookSourceType': 0,
        'enabled': true,
        'searchUrl': '/search?q={{key}}',
        'ruleSearch': {'bookList': 'li', 'name': 'a@text', 'bookUrl': 'a@href'},
        'ruleToc': {
          'chapterList': 'li',
          'chapterName': 'a@text',
          'chapterUrl': 'a@href',
        },
        'ruleContent': {'content': 'id.content@html'},
      },
      {
        'bookSourceName': '腳本書源',
        'bookSourceUrl': 'https://js.example.com',
        'bookSourceType': 0,
        'enabled': true,
        'searchUrl': '<js>search()</js>',
        'ruleSearch': {'bookList': 'li', 'name': 'a@text', 'bookUrl': 'a@href'},
        'ruleToc': {
          'chapterList': 'li',
          'chapterName': 'a@text',
          'chapterUrl': 'a@href',
        },
        'ruleContent': {'content': 'id.content@html'},
      },
    ]);
    return AppContainer.create(
      storagePaths: StoragePaths.forTesting(tempDir),
      preferences: prefs,
      backupControl: const NoOpBackupExclusionControl(),
      keyStore: InMemoryAiKeyStore(),
      catalogRegistry: CatalogRegistry([_EmptyCatalog()]),
      bookSourceRepository: BookSourceRepository(
        preferences: prefs,
        assetLoader: () async => sampleSources,
      ),
    );
  }

  testWidgets(
    'BookSourceScreen renders at 375x667 @ 2.0x text scale without overflow and toggles source',
    (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = await tester.runAsync(createContainer);
      addTearDown(container!.dispose);

      await tester.pumpWidget(
        _wrapAtSmallPhone(container, const BookSourceScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('內建書源管理'), findsOneWidget);
      expect(find.text('無憂書城'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Scroll the Switch into view at 2.0x text scale and toggle it OFF.
      final toggle = find.byType(Switch).first;
      await tester.scrollUntilVisible(
        toggle,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await _waitForRealAsync(
        tester,
        () => container.bookSourceController.enabledExecutableCount == 0,
      );
      expect(container.bookSourceController.enabledExecutableCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BookDetailScreen organize card and options sheet render at 375x667 @ 2.0x without overflow and organize + restore work',
    (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = await tester.runAsync(createContainer);
      addTearDown(container!.dispose);

      final imported = await tester.runAsync(
        () => container.libraryController.importLocalBytes(
          bytes: utf8.encode('第一章 測試\n天才一秒記住本站 www.demo.com\n正文段落保持流暢完整。\n'),
          fileName: '整理測試.txt',
          attested: true,
        ),
      );
      final bookId = imported!.importedBook!.id;

      await tester.pumpWidget(
        _wrapAtSmallPhone(container, BookDetailScreen(bookId: bookId)),
      );
      await _waitForRealAsync(
        tester,
        () => container.readerSessionController.openBook?.id == bookId,
      );
      await tester.pumpAndSettle();

      // Scroll to Book Organization card and tap start button.
      await tester.scrollUntilVisible(
        find.text('整理書本正文'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('書本整理（去廣告與流暢排版）'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('整理書本正文'));
      await tester.pumpAndSettle();
      expect(find.text('選擇書本整理範圍與方式'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Start rule-only organization from the modal sheet (scroll into view at 2.0x).
      final startBtn = find.text('開始整理');
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      await _waitForRealAsync(
        tester,
        () =>
            !container.bookOrganizeController.isOrganizing &&
            (container.readerSessionController.openBook?.chapters.any(
                  (c) => c.hasOrganizedContent,
                ) ??
                false),
      );
      await tester.pumpAndSettle();

      // Verify restore button appears and restores original content.
      final restoreBtn = find.text('還原原始正文');
      expect(restoreBtn, findsOneWidget);
      await tester.ensureVisible(restoreBtn);
      await tester.pumpAndSettle();
      await tester.tap(restoreBtn);
      await _waitForRealAsync(
        tester,
        () =>
            !(container.readerSessionController.openBook?.chapters.any(
                  (c) => c.hasOrganizedContent,
                ) ??
                true),
      );
      await tester.pumpAndSettle();
      expect(find.text('還原原始正文'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

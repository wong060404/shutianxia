import 'dart:convert';
import 'dart:io';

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
import 'package:shutianxia/data/booksource/book_source_repository.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/wikisource_client.dart';
import 'package:shutianxia/features/discover/discover_screen.dart';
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

Widget _wrapScreen(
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
      builder: (context, childWidget) {
        return MediaQuery(
          data: MediaQueryData(
            size: const Size(375, 667),
            textScaler: TextScaler.linear(textScale),
          ),
          child: childWidget!,
        );
      },
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets(
    'Tapping a search result opens DiscoverBookPreviewScreen with full book details, searchable & reversible chapter list, and zero overflow at 375x667 @ 2.0x',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({
          LocaleController.storageKey: AppLocalePreference.zhHant.storageCode,
          'settings.onboardingDone': true,
        });
        tempDir = await Directory.systemTemp.createTemp(
          'shutianxia_ui_preview_',
        );

        final wikisourceHttp = MockClient((request) async {
          final list = request.url.queryParameters['list'];
          if (list == 'search') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'query': {
                    'search': [
                      {'title': '三國演義/第001回', 'snippet': '滾滾長江東逝水，古典章回演義名著。'},
                    ],
                  },
                }),
              ),
              200,
            );
          }
          if (list == 'allpages') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'query': {
                    'allpages': [
                      {'title': '三國演義/第001回 宴桃園豪傑三結義'},
                      {'title': '三國演義/第002回 張翼德怒鞭督郵'},
                      {'title': '三國演義/第003回 議溫明董卓叱丁原'},
                      {'title': '三國演義/第004回 廢漢帝陳留踐位'},
                      {'title': '三國演義/第005回 發矯詔諸鎮應曹公'},
                      {'title': '三國演義/第006回 焚金闕董卓行兇'},
                    ],
                  },
                }),
              ),
              200,
            );
          }
          if (request.url.queryParameters['action'] == 'parse') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'parse': {
                    'title': '三國演義',
                    'displaytitle': '三國演義',
                    'text': '<article><meta name="author" content="羅貫中" /><p>明代羅貫中撰寫之歷史演義名著。</p></article>',
                  },
                }),
              ),
              200,
            );
          }
          return http.Response('Not found', 404);
        });

        container = await AppContainer.create(
          storagePaths: StoragePaths.forTesting(tempDir),
          backupControl: const NoOpBackupExclusionControl(),
          keyStore: InMemoryAiKeyStore(),
          bookSourceRepository: BookSourceRepository(
            assetLoader: () async => '[]',
          ),
          catalogRegistry: CatalogRegistry([
            WikisourceCatalogClient(client: wikisourceHttp),
          ]),
        );
      });

      addTearDown(() async {
        container.dispose();
        await tester.runAsync(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });
      });

      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_wrapScreen(container, const DiscoverScreen()));
      await tester.pumpAndSettle();

      // Search for 三國演義.
      await tester.enterText(find.byType(TextField).first, '三國演義');
      await tester.tap(find.text('搜尋'));
      await _waitForRealAsync(
        tester,
        () => container.searchController.results.isNotEmpty,
      );
      await tester.pumpAndSettle();

      final discoverScrollable = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;

      // At 375x667 @ 2.0x text scale, scroll the search result card into view.
      await tester.scrollUntilVisible(
        find.text('詳情與目錄'),
        180,
        scrollable: discoverScrollable,
      );
      await tester.pumpAndSettle();

      expect(find.text('三國演義'), findsWidgets);
      expect(find.text('詳情與目錄'), findsOneWidget);

      // Tap the result's 詳情與目錄 button to navigate to DiscoverBookPreviewScreen.
      await tester.tap(find.text('詳情與目錄'));
      await _waitForRealAsync(
        tester,
        () => find.text('章節目錄（共 6 章）').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      final previewScrollable = find
          .descendant(
            of: find.byType(CustomScrollView).last,
            matching: find.byType(Scrollable),
          )
          .first;

      // Verify full book details and chapter directory header are displayed.
      expect(find.text('書籍詳情與目錄'), findsOneWidget);
      expect(find.text('匯入並加入書架'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('作品簡介'),
        180,
        scrollable: previewScrollable,
      );
      expect(find.text('作品簡介'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('章節目錄（共 6 章）'),
        180,
        scrollable: previewScrollable,
      );
      expect(find.text('章節目錄（共 6 章）'), findsOneWidget);

      // Scroll down to verify chapters are rendered cleanly.
      await tester.scrollUntilVisible(
        find.text('第001回 宴桃園豪傑三結義'),
        180,
        scrollable: previewScrollable,
      );
      expect(find.text('第001回 宴桃園豪傑三結義'), findsOneWidget);

      // Toggle 正序 -> 倒序 so latest chapter appears first.
      await tester.scrollUntilVisible(
        find.text('正序'),
        -180,
        scrollable: previewScrollable,
      );
      await tester.ensureVisible(find.text('正序'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('正序'));
      await tester.pumpAndSettle();
      expect(find.text('倒序'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('第006回 焚金闕董卓行兇'),
        180,
        scrollable: previewScrollable,
      );
      expect(find.text('第006回 焚金闕董卓行兇'), findsOneWidget);

      // Filter chapters by keyword "董卓".
      await tester.scrollUntilVisible(
        find.byType(TextField).last,
        -180,
        scrollable: previewScrollable,
      );
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '董卓');
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('第003回 議溫明董卓叱丁原'),
        150,
        scrollable: previewScrollable,
      );
      expect(find.text('第003回 議溫明董卓叱丁原'), findsOneWidget);
      expect(find.text('第001回 宴桃園豪傑三結義'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

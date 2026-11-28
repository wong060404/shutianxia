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
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/data/remote/ai_client.dart';
import 'package:shutianxia/data/remote/catalog_registry.dart';
import 'package:shutianxia/data/remote/web_book_extractor.dart';
import 'package:shutianxia/data/remote/web_search_client.dart';
import 'package:shutianxia/data/remote/wikisource_client.dart';
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/features/discover/discover_screen.dart';
import 'package:shutianxia/features/settings/settings_screen.dart';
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
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(375, 667),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'DiscoverScreen AI consent + quick classic + public web attestation and SettingsScreen deep cleaning + Tavily stay overflow-free at 375x667 @ 2.0x',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;
      final keyStore = InMemoryAiKeyStore();

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({
          LocaleController.storageKey: AppLocalePreference.zhHant.storageCode,
          'settings.onboardingDone': true,
        });
        tempDir = await Directory.systemTemp.createTemp('shutianxia_ui_ai_');

        final wikisourceHttp = MockClient((request) async {
          final q = request.url.queryParameters['srsearch'] ?? '';
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'query': {
                  'search': [
                    {
                      'title': q.contains('三國') ? '三國演義/第001回' : '紅樓夢/第001回',
                      'snippet': '古典名著公版全文',
                    },
                  ],
                },
              }),
            ),
            200,
          );
        });

        final aiHttp = MockClient((request) async {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'content': jsonEncode({
                        'searchQueries': ['三國演義', '紅樓夢'],
                        'summaryHint': 'AI 已為您展開三國與經典公版書檢索',
                        'webCandidates': [],
                      }),
                    },
                  },
                ],
              }),
            ),
            200,
          );
        });

        final webSearchHttp = MockClient((request) async {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'results': [
                  {
                    'title': '三國志公開全文頁',
                    'url': 'https://open.example.org/sanguozhi.html',
                    'content': '公開典藏線上全文',
                  },
                ],
              }),
            ),
            200,
          );
        });

        final webHttp = MockClient((request) async {
          return http.Response.bytes(
            utf8.encode(
              '<html><head><title>古典散文選</title></head>'
              '<body><article><p>春江潮水連海平，海上明月共潮生。這是公開網頁提取的典雅純文字正文。</p></article></body></html>',
            ),
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        });

        container = await AppContainer.create(
          storagePaths: StoragePaths.forTesting(tempDir),
          backupControl: const NoOpBackupExclusionControl(),
          keyStore: keyStore,
          catalogRegistry: CatalogRegistry([
            WikisourceCatalogClient(client: wikisourceHttp),
          ]),
          aiStructurer: AiStructurer(client: aiHttp),
          webBookExtractor: WebBookExtractor(client: webHttp),
          webSearchClient: WebSearchApiClient(client: webSearchHttp),
        );

        await container.settingsController.saveAiConfig(
          enabled: true,
          baseUrl: 'https://api.deepseek.com/v1',
          model: 'deepseek-chat',
          newApiKey: 'sk-ui-test',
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

        // 1. SettingsScreen @ 375x667 @ 2.0x: enable deep cleaning + Tavily key.
        await tester.pumpWidget(
          _wrapScreen(container, const SettingsScreen(), textScale: 2.0),
        );
        await tester.pumpAndSettle();

        final settingsScroll = find.byType(Scrollable).first;
        final deepCleanFinder = find.text('深度 AI 網頁去廣告清洗');
        await tester.scrollUntilVisible(
          deepCleanFinder,
          200,
          scrollable: settingsScroll,
        );
        await tester.ensureVisible(deepCleanFinder);
        await tester.pumpAndSettle();
        await tester.tap(deepCleanFinder);
        await tester.pumpAndSettle();

        final tavilyFinder = find.text('Tavily');
        await tester.scrollUntilVisible(
          tavilyFinder,
          200,
          scrollable: settingsScroll,
        );
        await tester.ensureVisible(tavilyFinder);
        await tester.pumpAndSettle();
        await tester.tap(tavilyFinder);
        await tester.pumpAndSettle();

        final searchKeyField = find.widgetWithText(
          TextField,
          '輸入 Tavily API Key',
        );
        expect(searchKeyField, findsOneWidget);
        await tester.ensureVisible(searchKeyField);
        await tester.pumpAndSettle();
        await tester.enterText(searchKeyField, 'tvly-test-key');
        await tester.pumpAndSettle();

        final saveAiButton = find.text('儲存 AI 設定');
        await tester.scrollUntilVisible(
          saveAiButton,
          200,
          scrollable: settingsScroll,
        );
        await tester.ensureVisible(saveAiButton);
        await tester.pumpAndSettle();
        await tester.tap(saveAiButton);
        await _waitForRealAsync(
          tester,
          () =>
              container.settingsController.settings.aiDeepCleaningEnabled &&
              container.settingsController.settings.webSearchProvider ==
                  WebSearchProvider.tavily &&
              container.settingsController.hasSearchApiKey,
        );
        await tester.pumpAndSettle();

        expect(
          container.settingsController.settings.aiDeepCleaningEnabled,
          isTrue,
        );
        expect(
          container.settingsController.settings.webSearchProvider,
          WebSearchProvider.tavily,
        );
        expect(container.settingsController.hasSearchApiKey, isTrue);

        // Allow the Settings saved SnackBar to auto-dismiss before testing
        // DiscoverScreen interactions near the bottom of the 667px viewport.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // 2. DiscoverScreen @ 375x667 @ 2.0x: tap quick classic chip -> AI Consent Dialog.
        await tester.pumpWidget(
          _wrapScreen(container, const DiscoverScreen(), textScale: 2.0),
        );
        await tester.pumpAndSettle();

        final discoverScroll = find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        );

        final chipFinder = find.text('三國演義');
        await tester.scrollUntilVisible(
          chipFinder,
          200,
          scrollable: discoverScroll,
        );
        await tester.ensureVisible(chipFinder);
        await tester.pumpAndSettle();
        await tester.tap(chipFinder);
        await tester.pumpAndSettle();

        // Apple 5.1.2(i) AI Search Consent Dialog MUST appear.
        expect(find.text('第三方 AI 找書外傳同意'), findsOneWidget);
        expect(find.textContaining('api.deepseek.com'), findsOneWidget);

        await tester.tap(find.text('同意並傳送'));
        await _waitForRealAsync(
          tester,
          () =>
              !container.searchController.isSearching &&
              container.searchController.usedAiDiscovery &&
              container.searchController.results.length >= 3,
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('AI 推薦'),
          200,
          scrollable: discoverScroll,
        );
        expect(find.text('AI 推薦'), findsWidgets);

        // 3. Direct HTTPS URL paste -> public web card -> rights attestation -> import.
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, 1400),
        );
        await tester.pumpAndSettle();

        final searchField = find.byType(TextField).first;
        await tester.ensureVisible(searchField);
        await tester.pumpAndSettle();
        await tester.enterText(
          searchField,
          'https://classics.example.org/essay.html',
        );
        await tester.tap(find.text('搜尋'));
        await _waitForRealAsync(
          tester,
          () =>
              !container.searchController.isSearching &&
              container.searchController.results.length == 1 &&
              container.searchController.results.first.isWebDiscovery,
        );
        await tester.pumpAndSettle();

        final webImportBtn = find.text('純文字匯入');
        await tester.scrollUntilVisible(
          webImportBtn,
          200,
          scrollable: discoverScroll,
        );
        await tester.ensureVisible(webImportBtn);
        await tester.pumpAndSettle();
        await tester.tap(webImportBtn);
        await tester.pumpAndSettle();

        expect(find.text('公開網頁匯入權利聲明'), findsOneWidget);
        await tester.tap(find.text('確認合法並提取純文字'));
        await _waitForRealAsync(
          tester,
          () =>
              !container.libraryController.isImporting &&
              container.libraryController.books.isNotEmpty,
        );
        await tester.pumpAndSettle();

        expect(container.libraryController.books.length, 1);
        expect(
          container.libraryController.books.first.source,
          BookSource.webImport,
        );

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

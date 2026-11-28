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
      builder: (context, built) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: const Size(375, 667),
          textScaler: TextScaler.linear(textScale),
        ),
        child: built!,
      ),
      home: Scaffold(body: child),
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
          bookSourceRepository: BookSourceRepository(
            assetLoader: () async => '[]',
          ),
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

        // 1. SettingsScreen @ 375x667 @ 2.0x: enable deep cleaning in AI sub-page,
        //    then configure Tavily key in Web Search sub-page.
        await tester.pumpWidget(
          _wrapScreen(container, const SettingsScreen(), textScale: 2.0),
        );
        await tester.pumpAndSettle();

        final hubScroll = find.byType(Scrollable).first;
        final aiCategory = find.text('AI 模型與書本整理');
        await tester.scrollUntilVisible(aiCategory, 200, scrollable: hubScroll);
        await tester.ensureVisible(aiCategory);
        await tester.pumpAndSettle();
        await tester.tap(aiCategory);
        await tester.pumpAndSettle();

        final aiScroll = find.byType(Scrollable).last;
        final deepCleanFinder = find.text('深度 AI 網頁去廣告清洗');
        await tester.scrollUntilVisible(
          deepCleanFinder,
          200,
          scrollable: aiScroll,
        );
        await tester.ensureVisible(deepCleanFinder);
        await tester.pumpAndSettle();
        await tester.tap(deepCleanFinder);
        await tester.pumpAndSettle();

        final saveAiButton = find.text('儲存 AI 設定');
        await tester.scrollUntilVisible(
          saveAiButton,
          200,
          scrollable: aiScroll,
        );
        await tester.ensureVisible(saveAiButton);
        await tester.pumpAndSettle();
        await tester.tap(saveAiButton);
        await _waitForRealAsync(
          tester,
          () => container.settingsController.settings.aiDeepCleaningEnabled,
        );
        await tester.pumpAndSettle();

        // Pop back to Settings Hub (allow AI saved SnackBar to clear so it
        // doesn't cover the bottom Save button on the 667px viewport).
        await tester.tap(find.byType(BackButton));
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        final webSearchCategory = find.text('聯網搜尋 API');
        await tester.scrollUntilVisible(
          webSearchCategory,
          200,
          scrollable: hubScroll,
        );
        await tester.ensureVisible(webSearchCategory);
        await tester.pumpAndSettle();
        await tester.tap(webSearchCategory);
        await tester.pumpAndSettle();

        final webSearchScroll = find.byType(Scrollable).last;
        final tavilyFinder = find.text('Tavily');
        await tester.scrollUntilVisible(
          tavilyFinder,
          200,
          scrollable: webSearchScroll,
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

        final saveWebSearchBtn = find.text('儲存聯網搜尋設定');
        await tester.scrollUntilVisible(
          saveWebSearchBtn,
          200,
          scrollable: webSearchScroll,
        );
        await tester.ensureVisible(saveWebSearchBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveWebSearchBtn);
        await _waitForRealAsync(
          tester,
          () =>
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

        // Pop WebSearchSettingsScreen and allow the Settings saved SnackBar to
        // auto-dismiss before testing DiscoverScreen interactions.
        await tester.tap(find.byType(BackButton));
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
          find.text('AI 推薦').first,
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

  testWidgets(
    'SettingsScreen auto-enables AI on new key save, supports provider presets + Test Connection + Bocha, and DiscoverScreen warns when AI switch is OFF @ 375x667 2.0x',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({
          LocaleController.storageKey: AppLocalePreference.zhHant.storageCode,
          'settings.onboardingDone': true,
        });
        tempDir = await Directory.systemTemp.createTemp(
          'shutianxia_settings_ai_ux_',
        );

        final aiHttp = MockClient((request) async {
          expect(
            request.url.toString(),
            'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions',
          );
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'OK'},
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
          keyStore: InMemoryAiKeyStore(),
          catalogRegistry: CatalogRegistry([
            WikisourceCatalogClient(
              client: MockClient((_) async => http.Response('{}', 200)),
            ),
          ]),
          aiStructurer: AiStructurer(client: aiHttp),
          bookSourceRepository: BookSourceRepository(
            assetLoader: () async => '[]',
          ),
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

        await tester.pumpWidget(
          _wrapScreen(container, const SettingsScreen(), textScale: 2.0),
        );
        await tester.pumpAndSettle();

        final hubScroll = find.byType(Scrollable).first;
        final aiCategory = find.text('AI 模型與書本整理');
        await tester.scrollUntilVisible(aiCategory, 200, scrollable: hubScroll);
        await tester.ensureVisible(aiCategory);
        await tester.pumpAndSettle();
        await tester.tap(aiCategory);
        await tester.pumpAndSettle();

        final scroll = find.byType(Scrollable).last;

        // 1. Tap Qwen preset chip -> fills Base URL & Model cleanly.
        final qwenChip = find.text('通義千問');
        await tester.scrollUntilVisible(qwenChip, 200, scrollable: scroll);
        await tester.ensureVisible(qwenChip);
        await tester.pumpAndSettle();
        await tester.tap(qwenChip);
        await tester.pumpAndSettle();

        // 2. Enter API Key WITHOUT flipping switch manually -> Test/Save auto-enables AI!
        final keyField = find.widgetWithText(TextField, '輸入您的 API Key');
        await tester.scrollUntilVisible(keyField, 200, scrollable: scroll);
        await tester.ensureVisible(keyField);
        await tester.pumpAndSettle();
        await tester.enterText(keyField, 'sk-qwen-live-test');
        await tester.pumpAndSettle();

        // 3. Tap Test Connection -> auto-saves, auto-enables AI, shows consent dialog, runs ping.
        final testBtn = find.text('測試連線');
        await tester.scrollUntilVisible(testBtn, 200, scrollable: scroll);
        await tester.ensureVisible(testBtn);
        await tester.pumpAndSettle();
        await tester.tap(testBtn);
        await tester.pumpAndSettle();

        expect(container.settingsController.aiReady, isTrue);
        expect(
          container.settingsController.settings.aiBaseUrl,
          'https://dashscope.aliyuncs.com/compatible-mode/v1',
        );
        expect(container.settingsController.settings.aiModel, 'qwen-plus');
        expect(find.text('第三方 AI 找書外傳同意'), findsOneWidget);
        await tester.tap(find.text('同意並傳送'));
        await _waitForRealAsync(
          tester,
          () =>
              !container.settingsController.isTestingAi &&
              container.settingsController.aiTestSucceeded == true,
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('連線成功'), findsOneWidget);

        // 4. Pop back to Settings Hub and test Bocha search provider chip (Mainland option).
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        final webSearchCategory = find.text('聯網搜尋 API');
        await tester.scrollUntilVisible(
          webSearchCategory,
          200,
          scrollable: hubScroll,
        );
        await tester.ensureVisible(webSearchCategory);
        await tester.pumpAndSettle();
        await tester.tap(webSearchCategory);
        await tester.pumpAndSettle();

        final webSearchScroll = find.byType(Scrollable).last;
        final bochaChip = find.text('博查');
        await tester.scrollUntilVisible(
          bochaChip,
          200,
          scrollable: webSearchScroll,
        );
        await tester.ensureVisible(bochaChip);
        await tester.pumpAndSettle();
        await tester.tap(bochaChip);
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, '輸入 博查 API Key'), findsOneWidget);

        // Pop WebSearchSettingsScreen so Navigator returns to root before pumping DiscoverScreen.
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // 5. Flip AI switch OFF -> persists immediately -> DiscoverScreen shows AI-disabled banner + shortcut.
        await tester.runAsync(
          () => container.settingsController.updateAiEnabled(false),
        );
        var openedSettings = false;
        await tester.pumpWidget(
          _wrapScreen(
            container,
            DiscoverScreen(onOpenSettings: () => openedSettings = true),
            textScale: 2.0,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('尚未開啟「啟用 BYOK AI」開關'), findsOneWidget);
        final goSettingsBtn = find.text('前往設定');
        expect(goSettingsBtn, findsOneWidget);
        await tester.ensureVisible(goSettingsBtn);
        await tester.pumpAndSettle();
        await tester.tap(goSettingsBtn);
        await tester.pumpAndSettle();
        expect(openedSettings, isTrue);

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

import 'dart:io';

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
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/features/book_source/book_source_screen.dart';
import 'package:shutianxia/features/settings/ai_settings_screen.dart';
import 'package:shutianxia/features/settings/appearance_settings_screen.dart';
import 'package:shutianxia/features/settings/privacy_settings_screen.dart';
import 'package:shutianxia/features/settings/reading_settings_screen.dart';
import 'package:shutianxia/features/settings/settings_screen.dart';
import 'package:shutianxia/l10n/app_localizations.dart';
import 'package:shutianxia/state/locale_controller.dart';

Widget _wrapSettings(AppContainer container, {double textScale = 2.0}) {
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
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: const Size(375, 667),
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: const Scaffold(body: SettingsScreen()),
    ),
  );
}

void main() {
  testWidgets(
    'Categorized Settings Hub opens all 6 sub-pages, updates live summaries, and stays overflow-free at 375x667 @ 2.0x',
    (tester) async {
      late Directory tempDir;
      late AppContainer container;

      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({
          LocaleController.storageKey: AppLocalePreference.zhHant.storageCode,
          'settings.onboardingDone': true,
        });
        tempDir = await Directory.systemTemp.createTemp(
          'shutianxia_settings_hub_',
        );
        container = await AppContainer.create(
          storagePaths: StoragePaths.forTesting(tempDir),
          backupControl: const NoOpBackupExclusionControl(),
          keyStore: InMemoryAiKeyStore(),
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

        await tester.pumpWidget(_wrapSettings(container, textScale: 2.0));
        await tester.pumpAndSettle();

        final hubScroll = find.byType(Scrollable).first;

        Future<void> openCategory(String title) async {
          final target = find.text(title);
          await tester.scrollUntilVisible(target, 180, scrollable: hubScroll);
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        // Verify group headers exist.
        expect(find.text('一般與閱讀'), findsOneWidget);

        // 1. Appearance & Language sub-page.
        await openCategory('外觀與語言');
        expect(find.byType(AppearanceSettingsScreen), findsOneWidget);
        await tester.tap(find.text('淺色'));
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.themeMode,
          AppThemeMode.light,
        );
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.textContaining('淺色'), findsOneWidget);

        // 2. Reading & Page-Turn Settings sub-page.
        await openCategory('閱讀與翻頁設定');
        expect(find.byType(ReadingSettingsScreen), findsOneWidget);
        final readingScroll = find.byType(Scrollable).last;
        final fadeEffectChip = find.text('淡入');
        await tester.scrollUntilVisible(
          fadeEffectChip,
          180,
          scrollable: readingScroll,
        );
        await tester.ensureVisible(fadeEffectChip);
        await tester.pumpAndSettle();
        await tester.tap(fadeEffectChip);
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.readerPageTurnEffect,
          ReaderPageTurnEffect.fade,
        );
        final kaiChip = find.text('書卷楷體');
        await tester.scrollUntilVisible(
          kaiChip,
          180,
          scrollable: readingScroll,
        );
        await tester.ensureVisible(kaiChip);
        await tester.pumpAndSettle();
        await tester.tap(kaiChip);
        await tester.pumpAndSettle();
        expect(
          container.settingsController.settings.readerFont,
          ReaderFont.kai,
        );
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.textContaining('淡入'), findsOneWidget);

        // 3. Built-in Book Sources sub-page.
        await openCategory('內建書源管理');
        expect(find.byType(BookSourceScreen), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // 4. AI Model & Book Organization sub-page.
        await openCategory('AI 模型與書本整理');
        expect(find.byType(AiSettingsScreen), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // 5. Web Search API sub-page.
        await openCategory('聯網搜尋 API');
        expect(find.byType(WebSearchSettingsScreen), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // 6. Privacy, Legal & About sub-page.
        await openCategory('隱私、法務與關於');
        expect(find.byType(PrivacySettingsScreen), findsOneWidget);
        expect(find.text('檢視隱私權政策'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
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
}

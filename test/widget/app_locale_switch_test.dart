import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app.dart';
import 'package:shutianxia/app/app_container.dart';
import 'package:shutianxia/core/locale_preference.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';
import 'package:shutianxia/state/locale_controller.dart';

void main() {
  testWidgets('switches live between Traditional and Simplified Chinese UI', (
    tester,
  ) async {
    late Directory tempDir;
    late AppContainer container;

    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        LocaleController.storageKey: AppLocalePreference.zhHant.storageCode,
        'settings.onboardingDone': true,
      });
      tempDir = await Directory.systemTemp.createTemp('shutianxia_locale_');
      container = await AppContainer.create(
        storagePaths: StoragePaths.forTesting(tempDir),
        backupControl: const NoOpBackupExclusionControl(),
        keyStore: InMemoryAiKeyStore(),
      );
    });

    try {
      await tester.pumpWidget(
        MultiProvider(
          providers: container.providers,
          child: const ShuTianXiaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Starts in Traditional Chinese.
      expect(find.text('書天下'), findsOneWidget);
      expect(find.text('書架'), findsOneWidget);
      expect(find.text('聽書'), findsOneWidget);
      expect(find.text('設定'), findsOneWidget);

      // Navigate to Settings tab -> open Appearance & Language sub-page.
      await tester.tap(find.text('設定'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('外觀與語言'));
      await tester.pumpAndSettle();

      // Switch to Simplified Chinese inside AppearanceSettingsScreen.
      await tester.tap(find.text('简体中文'));
      await tester.pumpAndSettle();

      expect(find.text('外观与语言'), findsOneWidget);
      expect(find.text('语言与字体显示'), findsOneWidget);
      expect(find.text('浅色'), findsOneWidget);

      // Return to Settings hub and verify root chrome switched to Simplified Chinese.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.text('书天下'), findsOneWidget);
      expect(find.text('书架'), findsOneWidget);
      expect(find.text('听书'), findsOneWidget);
      expect(find.text('设置'), findsOneWidget);

      // Verify Discover tab also renders 100% Simplified Chinese.
      await tester.tap(find.text('找书'));
      await tester.pumpAndSettle();
      expect(find.text('AI 找书'), findsOneWidget);
      expect(find.text('导入本地文件'), findsOneWidget);

      // Switch back to Settings -> Appearance & Language -> Traditional Chinese.
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('外观与语言'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('繁體中文'));
      await tester.pumpAndSettle();

      expect(find.text('外觀與語言'), findsOneWidget);
      expect(find.text('語言與字體顯示'), findsOneWidget);
      expect(find.text('淺色'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.text('書天下'), findsOneWidget);
      expect(find.text('書架'), findsOneWidget);
    } finally {
      await tester.runAsync(() async {
        container.dispose();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    }
  });
}

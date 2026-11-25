import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/app/app.dart';
import 'package:shutianxia/core/locale_preference.dart';
import 'package:shutianxia/state/locale_controller.dart';

void main() {
  testWidgets('switches live between Traditional and Simplified Chinese UI', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LocaleController.storageKey: AppLocalePreference.zhHant.storageCode,
    });
    final localeController = LocaleController();
    await localeController.initialize();

    await tester.pumpWidget(
      ChangeNotifierProvider<LocaleController>.value(
        value: localeController,
        child: const ShuTianXiaApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Starts in Traditional Chinese.
    expect(find.text('書天下'), findsOneWidget);
    expect(find.text('書架'), findsOneWidget);
    expect(find.text('聽書'), findsOneWidget);
    expect(find.text('設定'), findsOneWidget);

    // Navigate to Settings tab.
    await tester.tap(find.text('設定'));
    await tester.pumpAndSettle();

    // Switch to Simplified Chinese inside the app.
    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();

    expect(find.text('书天下'), findsOneWidget);
    expect(find.text('书架'), findsOneWidget);
    expect(find.text('听书'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);

    // Switch back to Traditional Chinese.
    await tester.tap(find.text('繁體中文'));
    await tester.pumpAndSettle();

    expect(find.text('書天下'), findsOneWidget);
    expect(find.text('書架'), findsOneWidget);
  });
}

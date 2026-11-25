import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shutianxia/core/locale_preference.dart';
import 'package:shutianxia/state/locale_controller.dart';

void main() {
  group('LocaleController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('loads default system preference when unset', () async {
      final controller = LocaleController();
      await controller.initialize();

      expect(controller.isInitialized, isTrue);
      expect(controller.preference, AppLocalePreference.system);
    });

    test('persists and reloads Traditional/Simplified selection', () async {
      final controller = LocaleController();
      await controller.initialize();

      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.setPreference(AppLocalePreference.zhHans);
      expect(controller.preference, AppLocalePreference.zhHans);
      expect(notifications, 1);

      // Setting the same value does not redundantly notify.
      await controller.setPreference(AppLocalePreference.zhHans);
      expect(notifications, 1);

      // Re-initializing a fresh controller restores persisted preference.
      final reloaded = LocaleController();
      await reloaded.initialize();
      expect(reloaded.preference, AppLocalePreference.zhHans);
    });
  });
}

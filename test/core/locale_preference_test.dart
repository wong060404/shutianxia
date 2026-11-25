import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/core/locale_preference.dart';

void main() {
  group('AppLocalePreference', () {
    test('round-trips storage codes safely', () {
      expect(
        AppLocalePreference.fromStorageCode('zh_Hant'),
        AppLocalePreference.zhHant,
      );
      expect(
        AppLocalePreference.fromStorageCode('zh_Hans'),
        AppLocalePreference.zhHans,
      );
      expect(
        AppLocalePreference.fromStorageCode('system'),
        AppLocalePreference.system,
      );
      expect(
        AppLocalePreference.fromStorageCode(null),
        AppLocalePreference.system,
      );
      expect(
        AppLocalePreference.fromStorageCode('en'),
        AppLocalePreference.system,
      );
    });

    test('produces explicit override locale or null for system', () {
      expect(AppLocalePreference.system.toOverrideLocale(), isNull);
      expect(
        AppLocalePreference.zhHant.toOverrideLocale(),
        AppLocalePreference.localeZhHant,
      );
      expect(
        AppLocalePreference.zhHans.toOverrideLocale(),
        AppLocalePreference.localeZhHans,
      );
    });

    test('resolves regional Chinese device locales accurately', () {
      // Taiwan, Hong Kong, Macau -> Traditional Chinese
      expect(
        AppLocalePreference.resolveSystemLocale(const Locale('zh', 'TW')),
        AppLocalePreference.localeZhHant,
      );
      expect(
        AppLocalePreference.resolveSystemLocale(const Locale('zh', 'HK')),
        AppLocalePreference.localeZhHant,
      );
      expect(
        AppLocalePreference.resolveSystemLocale(const Locale('zh', 'MO')),
        AppLocalePreference.localeZhHant,
      );
      expect(
        AppLocalePreference.resolveSystemLocale(
          const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        ),
        AppLocalePreference.localeZhHant,
      );

      // Mainland China, Singapore -> Simplified Chinese
      expect(
        AppLocalePreference.resolveSystemLocale(const Locale('zh', 'CN')),
        AppLocalePreference.localeZhHans,
      );
      expect(
        AppLocalePreference.resolveSystemLocale(const Locale('zh', 'SG')),
        AppLocalePreference.localeZhHans,
      );
      expect(
        AppLocalePreference.resolveSystemLocale(
          const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
        ),
        AppLocalePreference.localeZhHans,
      );

      // Non-Chinese / null fallback -> Traditional Chinese default
      expect(
        AppLocalePreference.resolveSystemLocale(const Locale('en', 'US')),
        AppLocalePreference.localeZhHant,
      );
      expect(
        AppLocalePreference.resolveSystemLocale(null),
        AppLocalePreference.localeZhHant,
      );
    });
  });
}

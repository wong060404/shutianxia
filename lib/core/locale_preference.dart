import 'dart:ui' show Locale;

/// Supported in-app Chinese script preferences for ShuTianXia.
///
/// The app focuses exclusively on Traditional Chinese (zh-Hant) and
/// Simplified Chinese (zh-Hans), allowing instant in-app switching.
enum AppLocalePreference {
  system('system'),
  zhHant('zh_Hant'),
  zhHans('zh_Hans');

  const AppLocalePreference(this.storageCode);

  final String storageCode;

  static const Locale localeZhHant = Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hant',
  );

  static const Locale localeZhHans = Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hans',
  );

  static AppLocalePreference fromStorageCode(String? code) {
    return switch (code) {
      'zh_Hant' => AppLocalePreference.zhHant,
      'zh_Hans' => AppLocalePreference.zhHans,
      _ => AppLocalePreference.system,
    };
  }

  /// Explicit locale override passed to MaterialApp.locale.
  /// Returns null when following the device system locale.
  Locale? toOverrideLocale() {
    return switch (this) {
      AppLocalePreference.system => null,
      AppLocalePreference.zhHant => localeZhHant,
      AppLocalePreference.zhHans => localeZhHans,
    };
  }

  /// Resolves a system locale (e.g. zh-TW, zh-HK, zh-MO, zh-CN, zh-SG) to
  /// either Traditional or Simplified Chinese. Defaults to Traditional Chinese
  /// for non-Simplified or non-Chinese system locales.
  static Locale resolveSystemLocale(Locale? deviceLocale) {
    if (deviceLocale == null) {
      return localeZhHant;
    }
    if (deviceLocale.languageCode.toLowerCase() != 'zh') {
      return localeZhHant;
    }
    final script = deviceLocale.scriptCode?.toLowerCase();
    if (script == 'hans') {
      return localeZhHans;
    }
    if (script == 'hant') {
      return localeZhHant;
    }
    final country = deviceLocale.countryCode?.toUpperCase();
    if (country == 'CN' || country == 'SG') {
      return localeZhHans;
    }
    return localeZhHant;
  }
}

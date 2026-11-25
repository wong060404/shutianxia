import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/locale_preference.dart';

/// Manages the active Traditional / Simplified Chinese UI locale preference
/// and persists it locally via SharedPreferences.
class LocaleController extends ChangeNotifier {
  LocaleController({
    this._preferences,
    AppLocalePreference initialPreference = AppLocalePreference.system,
  }) : _preference = initialPreference;

  static const String storageKey = 'settings.localeCode';

  SharedPreferences? _preferences;
  AppLocalePreference _preference;
  bool _initialized = false;

  AppLocalePreference get preference => _preference;
  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    _preferences ??= await SharedPreferences.getInstance();
    final savedCode = _preferences!.getString(storageKey);
    _preference = AppLocalePreference.fromStorageCode(savedCode);
    _initialized = true;
    notifyListeners();
  }

  Future<void> setPreference(AppLocalePreference next) async {
    if (_preference == next) {
      return;
    }
    _preference = next;
    notifyListeners();
    _preferences ??= await SharedPreferences.getInstance();
    await _preferences!.setString(storageKey, next.storageCode);
  }
}

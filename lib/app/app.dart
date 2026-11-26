import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/locale_preference.dart';
import '../domain/models/app_settings.dart';
import '../features/home/home_shell.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../l10n/app_localizations.dart';
import '../state/locale_controller.dart';
import '../state/settings_controller.dart';
import 'theme.dart';

class ShuTianXiaApp extends StatelessWidget {
  const ShuTianXiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final localePref = context.select<LocaleController, AppLocalePreference>(
      (controller) => controller.preference,
    );
    final themeMode = context.select<SettingsController, AppThemeMode>(
      (controller) => controller.settings.themeMode,
    );
    final onboardingDone = context.select<SettingsController, bool>(
      (controller) => controller.settings.onboardingDone,
    );

    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: themeModeFor(themeMode),
      locale: localePref.toOverrideLocale(),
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
      localeResolutionCallback: (deviceLocale, _) {
        return AppLocalePreference.resolveSystemLocale(deviceLocale);
      },
      builder: (context, child) {
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: 2.0,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: onboardingDone ? const HomeShell() : const OnboardingScreen(),
    );
  }
}

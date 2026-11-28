import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/widgets/editorial_art.dart';
import '../../core/locale_preference.dart';
import '../../domain/models/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/locale_controller.dart';
import '../../state/settings_controller.dart';

/// Dedicated sub-page for App Language (Traditional/Simplified/System) and
/// Light/Dark/System appearance preferences.
class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final localePref = context.select<LocaleController, AppLocalePreference>(
      (c) => c.preference,
    );
    final themeMode = context.select<SettingsController, AppThemeMode>(
      (c) => c.settings.themeMode,
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsCatAppearanceTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const VermilionSealDot(size: 8),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.settingsLanguageSection,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.settingsLanguageLabel,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<AppLocalePreference>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: AppLocalePreference.system,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.languageSystem, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: AppLocalePreference.zhHant,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.languageZhHant, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: AppLocalePreference.zhHans,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.languageZhHans, maxLines: 1),
                          ),
                        ),
                      ],
                      selected: {localePref},
                      onSelectionChanged: (values) {
                        if (values.isNotEmpty) {
                          context.read<LocaleController>().setPreference(
                            values.first,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    l10n.settingsThemeLabel,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<AppThemeMode>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: AppThemeMode.system,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.themeSystem, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: AppThemeMode.light,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.themeLight, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: AppThemeMode.dark,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.themeDark, maxLines: 1),
                          ),
                        ),
                      ],
                      selected: {themeMode},
                      onSelectionChanged: (values) {
                        if (values.isNotEmpty) {
                          context.read<SettingsController>().updateThemeMode(
                            values.first,
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../app/widgets/editorial_art.dart';
import '../../l10n/app_localizations.dart';

/// Dedicated sub-page for Privacy Policy, External Data Disclosure, and
/// Open Source Licenses.
class PrivacySettingsScreen extends StatelessWidget {
  const PrivacySettingsScreen({super.key});

  void _showInAppPrivacySummary(BuildContext context, AppLocalizations l10n) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.settingsPrivacyPolicyButton),
          content: SingleChildScrollView(
            child: Text(
              '${l10n.settingsLegalNotice}\n\n${l10n.settingsDataDisclosure}',
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.actionClose),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsCatPrivacyTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const AppBrandIcon(size: 60),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.appTitle, style: theme.textTheme.titleLarge),
                        const SizedBox(height: 4),
                        Text(
                          l10n.settingsCatPrivacySubtitle,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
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
                          l10n.settingsLegalSection,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(l10n.settingsLegalNotice),
                  const SizedBox(height: 10),
                  Text(
                    l10n.settingsDataDisclosure,
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.55),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () =>
                            _showInAppPrivacySummary(context, l10n),
                        icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                        label: Text(l10n.settingsPrivacyPolicyButton),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          showLicensePage(
                            context: context,
                            applicationName: l10n.appTitle,
                            applicationVersion: '0.1.0',
                          );
                        },
                        icon: const Icon(Icons.description_outlined, size: 18),
                        label: Text(l10n.settingsOpenSourceLicensesButton),
                      ),
                    ],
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

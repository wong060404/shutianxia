import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../domain/models/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/locale_controller.dart';
import '../../state/settings_controller.dart';

/// Global Settings screen:
/// - Instant Traditional / Simplified Chinese switch
/// - Light / Dark / System theme mode
/// - Remote HTTPS-only BYOK AI configuration (no external payment links per
///   Apple Guideline 3.1.1; no local LLM per v1 scope)
/// - Transparent privacy & legal disclosures + open-source licenses
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _modelController;
  final TextEditingController _apiKeyController = TextEditingController();
  bool _aiEnabled = false;
  bool _syncedInitial = false;

  @override
  void initState() {
    super.initState();
    _baseUrlController = TextEditingController();
    _modelController = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncedInitial) {
      final s = context.read<SettingsController>().settings;
      _aiEnabled = s.aiEnabled;
      _baseUrlController.text = s.aiBaseUrl;
      _modelController.text = s.aiModel;
      _syncedInitial = true;
    }
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _modelController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _saveAi() async {
    final l10n = AppLocalizations.of(context);
    final ok = await context.read<SettingsController>().saveAiConfig(
      enabled: _aiEnabled,
      baseUrl: _baseUrlController.text,
      model: _modelController.text,
      newApiKey: _apiKeyController.text,
    );
    if (!mounted) return;
    if (ok) {
      _apiKeyController.clear();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.settingsAiSavedToast)));
    }
  }

  void _showInAppPrivacySummary(AppLocalizations l10n) {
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
    final localePref = context.select<LocaleController, AppLocalePreference>(
      (c) => c.preference,
    );
    final settings = context.select<SettingsController, AppSettings>(
      (c) => c.settings,
    );
    final hasApiKey = context.select<SettingsController, bool>(
      (c) => c.hasApiKey,
    );
    final error = context.select<SettingsController, String?>((c) => c.error);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null)
          StateBanner(
            message: error,
            isError: true,
            onDismiss: () => context.read<SettingsController>().clearError(),
          ),
        Text(
          l10n.settingsLanguageSection,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsLanguageLabel),
        const SizedBox(height: 10),
        SegmentedButton<AppLocalePreference>(
          segments: [
            ButtonSegment(
              value: AppLocalePreference.system,
              label: Text(l10n.languageSystem),
            ),
            ButtonSegment(
              value: AppLocalePreference.zhHant,
              label: Text(l10n.languageZhHant),
            ),
            ButtonSegment(
              value: AppLocalePreference.zhHans,
              label: Text(l10n.languageZhHans),
            ),
          ],
          selected: {localePref},
          onSelectionChanged: (values) {
            if (values.isNotEmpty) {
              context.read<LocaleController>().setPreference(values.first);
            }
          },
        ),
        const SizedBox(height: 16),
        Text(l10n.settingsThemeLabel),
        const SizedBox(height: 8),
        SegmentedButton<AppThemeMode>(
          segments: [
            ButtonSegment(
              value: AppThemeMode.system,
              label: Text(l10n.themeSystem),
            ),
            ButtonSegment(
              value: AppThemeMode.light,
              label: Text(l10n.themeLight),
            ),
            ButtonSegment(
              value: AppThemeMode.dark,
              label: Text(l10n.themeDark),
            ),
          ],
          selected: {settings.themeMode},
          onSelectionChanged: (values) {
            if (values.isNotEmpty) {
              context.read<SettingsController>().updateThemeMode(values.first);
            }
          },
        ),
        const Divider(height: 32),
        Text(
          l10n.settingsAiSection,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(l10n.settingsAiNotice, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.settingsAiEnableSwitch),
          value: _aiEnabled,
          onChanged: (value) => setState(() => _aiEnabled = value),
        ),
        TextField(
          controller: _baseUrlController,
          decoration: InputDecoration(
            labelText: l10n.settingsAiBaseUrlLabel,
            hintText: AppSettings.defaultAiBaseUrl,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _modelController,
          decoration: InputDecoration(
            labelText: l10n.settingsAiModelLabel,
            hintText: AppSettings.defaultAiModel,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _apiKeyController,
          obscureText: true,
          decoration: InputDecoration(
            labelText: hasApiKey
                ? l10n.settingsAiKeySavedLabel
                : l10n.settingsAiKeyInputLabel,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: _saveAi,
              child: Text(l10n.settingsAiSaveButton),
            ),
            if (hasApiKey)
              OutlinedButton(
                onPressed: () async {
                  await context.read<SettingsController>().clearApiKey();
                },
                child: Text(l10n.settingsAiClearKeyButton),
              ),
            if (settings.aiConsentedHost != null)
              OutlinedButton(
                onPressed: () async {
                  await context.read<SettingsController>().revokeAiConsent();
                },
                child: Text(
                  l10n.settingsAiRevokeConsent(settings.aiConsentedHost!),
                ),
              ),
          ],
        ),
        const Divider(height: 32),
        Text(
          l10n.settingsLegalSection,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsLegalNotice),
        const SizedBox(height: 8),
        Text(l10n.settingsDataDisclosure, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _showInAppPrivacySummary(l10n),
              icon: const Icon(Icons.privacy_tip_outlined),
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
              icon: const Icon(Icons.description_outlined),
              label: Text(l10n.settingsOpenSourceLicensesButton),
            ),
          ],
        ),
      ],
    );
  }
}

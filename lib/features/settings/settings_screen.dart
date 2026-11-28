import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../domain/models/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/locale_controller.dart';
import '../../state/settings_controller.dart';

/// Polished Settings screen arranged in clean Xuan-paper stationery cards.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _modelController;
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _searchApiKeyController = TextEditingController();
  bool _aiEnabled = false;
  bool _aiDeepCleaningEnabled = false;
  WebSearchProvider _webSearchProvider = WebSearchProvider.none;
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
      _aiDeepCleaningEnabled = s.aiDeepCleaningEnabled;
      _webSearchProvider = s.webSearchProvider;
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
    _searchApiKeyController.dispose();
    super.dispose();
  }

  Future<void> _saveAi() async {
    final l10n = AppLocalizations.of(context);
    final ok = await context.read<SettingsController>().saveAiConfig(
      enabled: _aiEnabled,
      baseUrl: _baseUrlController.text,
      model: _modelController.text,
      newApiKey: _apiKeyController.text,
      aiDeepCleaningEnabled: _aiDeepCleaningEnabled,
      webSearchProvider: _webSearchProvider,
      newSearchApiKey: _searchApiKeyController.text,
    );
    if (!mounted) return;
    if (ok) {
      _apiKeyController.clear();
      _searchApiKeyController.clear();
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

  Widget _sectionHeader(BuildContext context, String title) {
    return Row(
      children: [
        const VermilionSealDot(size: 8),
        const SizedBox(width: 8),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ],
    );
  }

  String _webSearchProviderLabel(
    AppLocalizations l10n,
    WebSearchProvider provider,
  ) {
    return switch (provider) {
      WebSearchProvider.tavily => l10n.settingsWebSearchTavily,
      WebSearchProvider.brave => l10n.settingsWebSearchBrave,
      WebSearchProvider.none => l10n.settingsWebSearchNone,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final localePref = context.select<LocaleController, AppLocalePreference>(
      (c) => c.preference,
    );
    final settings = context.select<SettingsController, AppSettings>(
      (c) => c.settings,
    );
    final hasApiKey = context.select<SettingsController, bool>(
      (c) => c.hasApiKey,
    );
    final hasSearchApiKey = context.select<SettingsController, bool>(
      (c) => c.hasSearchApiKey,
    );
    final error = context.select<SettingsController, String?>((c) => c.error);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (error != null)
          StateBanner(
            message: error,
            isError: true,
            onDismiss: () => context.read<SettingsController>().clearError(),
          ),
        // Card 1: Language & Theme
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(context, l10n.settingsLanguageSection),
                const SizedBox(height: 10),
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
                const SizedBox(height: 18),
                Text(l10n.settingsThemeLabel, style: theme.textTheme.bodySmall),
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
                    selected: {settings.themeMode},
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
        const SizedBox(height: 14),
        // Card 2: Remote BYOK AI + Deep Cleaning + Optional Web Search API
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(context, l10n.settingsAiSection),
                const SizedBox(height: 8),
                Text(l10n.settingsAiNotice, style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.settingsAiEnableSwitch),
                  value: _aiEnabled,
                  onChanged: (value) => setState(() => _aiEnabled = value),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _baseUrlController,
                  decoration: InputDecoration(
                    labelText: l10n.settingsAiBaseUrlLabel,
                    hintText: AppSettings.defaultAiBaseUrl,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _modelController,
                  decoration: InputDecoration(
                    labelText: l10n.settingsAiModelLabel,
                    hintText: AppSettings.defaultAiModel,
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
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.settingsAiDeepCleanSwitch),
                  subtitle: Text(
                    l10n.settingsAiDeepCleanSubtitle,
                    style: theme.textTheme.bodySmall,
                  ),
                  value: _aiDeepCleaningEnabled,
                  onChanged: (value) {
                    setState(() => _aiDeepCleaningEnabled = value);
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.settingsWebSearchSectionLabel,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<WebSearchProvider>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: WebSearchProvider.none,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(l10n.settingsWebSearchNone, maxLines: 1),
                        ),
                      ),
                      ButtonSegment(
                        value: WebSearchProvider.tavily,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            l10n.settingsWebSearchTavily,
                            maxLines: 1,
                          ),
                        ),
                      ),
                      ButtonSegment(
                        value: WebSearchProvider.brave,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(l10n.settingsWebSearchBrave, maxLines: 1),
                        ),
                      ),
                    ],
                    selected: {_webSearchProvider},
                    onSelectionChanged: (values) {
                      if (values.isNotEmpty) {
                        setState(() => _webSearchProvider = values.first);
                      }
                    },
                  ),
                ),
                if (_webSearchProvider != WebSearchProvider.none) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchApiKeyController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: hasSearchApiKey
                          ? l10n.settingsWebSearchKeySavedLabel
                          : l10n.settingsWebSearchKeyInputLabel(
                              _webSearchProviderLabel(l10n, _webSearchProvider),
                            ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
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
                          await context
                              .read<SettingsController>()
                              .clearApiKey();
                        },
                        child: Text(l10n.settingsAiClearKeyButton),
                      ),
                    if (hasSearchApiKey)
                      OutlinedButton(
                        onPressed: () async {
                          await context
                              .read<SettingsController>()
                              .clearSearchApiKey();
                        },
                        child: Text(l10n.settingsWebSearchClearKeyButton),
                      ),
                    if (settings.aiConsentedHost != null)
                      OutlinedButton(
                        onPressed: () async {
                          await context
                              .read<SettingsController>()
                              .revokeAiConsent();
                        },
                        child: Text(
                          l10n.settingsAiRevokeConsent(
                            settings.aiConsentedHost!,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Card 3: Privacy & Legal
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(context, l10n.settingsLegalSection),
                const SizedBox(height: 10),
                Text(l10n.settingsLegalNotice),
                const SizedBox(height: 8),
                Text(
                  l10n.settingsDataDisclosure,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _showInAppPrivacySummary(l10n),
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
    );
  }
}

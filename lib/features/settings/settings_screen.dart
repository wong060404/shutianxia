import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../data/remote/ai_client.dart';
import '../../domain/models/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/locale_controller.dart';
import '../../state/settings_controller.dart';

typedef _AiProviderPreset = ({
  String labelHant,
  String labelHans,
  String baseUrl,
  String model,
});

/// Polished Settings screen arranged in clean Xuan-paper stationery cards.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const List<_AiProviderPreset> _providerPresets = [
    (
      labelHant: 'DeepSeek',
      labelHans: 'DeepSeek',
      baseUrl: 'https://api.deepseek.com/v1',
      model: 'deepseek-chat',
    ),
    (
      labelHant: '通義千問',
      labelHans: '通义千问',
      baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
      model: 'qwen-plus',
    ),
    (
      labelHant: '智譜 GLM',
      labelHans: '智谱 GLM',
      baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
      model: 'glm-4-flash',
    ),
    (
      labelHant: 'Kimi',
      labelHans: 'Kimi',
      baseUrl: 'https://api.moonshot.cn/v1',
      model: 'moonshot-v1-8k',
    ),
    (
      labelHant: 'OpenAI',
      labelHans: 'OpenAI',
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4o-mini',
    ),
    (
      labelHant: 'OpenRouter',
      labelHans: 'OpenRouter',
      baseUrl: 'https://openrouter.ai/api/v1',
      model: 'openai/gpt-4o-mini:online',
    ),
    (
      labelHant: 'Perplexity',
      labelHans: 'Perplexity',
      baseUrl: 'https://api.perplexity.ai',
      model: 'sonar',
    ),
  ];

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

  bool _preferTraditional(BuildContext context) {
    final localePref = context.read<LocaleController>().preference;
    return localePref != AppLocalePreference.zhHans;
  }

  Future<bool> _saveAi({bool showToast = true}) async {
    final l10n = AppLocalizations.of(context);
    final controller = context.read<SettingsController>();
    final enteredNewKey = _apiKeyController.text.trim().isNotEmpty;

    // Auto-activate AI when the user enters a new API key and taps Save so
    // forgetting to flip the top toggle never leaves BYOK AI silently inactive.
    if (enteredNewKey && !_aiEnabled) {
      setState(() => _aiEnabled = true);
    }

    final ok = await controller.saveAiConfig(
      enabled: _aiEnabled,
      baseUrl: _baseUrlController.text,
      model: _modelController.text,
      newApiKey: _apiKeyController.text,
      aiDeepCleaningEnabled: _aiDeepCleaningEnabled,
      webSearchProvider: _webSearchProvider,
      newSearchApiKey: _searchApiKeyController.text,
    );
    if (!mounted) return false;
    if (ok) {
      _apiKeyController.clear();
      _searchApiKeyController.clear();
      if (showToast) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.settingsAiSavedToast)));
      }
      return true;
    }
    final err = controller.error;
    if (err != null && showToast) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
    return false;
  }

  Future<void> _toggleAiEnabled(bool value) async {
    setState(() => _aiEnabled = value);
    final controller = context.read<SettingsController>();
    final hasUnsavedEdits =
        _apiKeyController.text.trim().isNotEmpty ||
        _baseUrlController.text.trim() != controller.settings.aiBaseUrl ||
        _modelController.text.trim() != controller.settings.aiModel;
    if (hasUnsavedEdits) {
      final ok = await _saveAi(showToast: false);
      if (mounted && !ok) {
        setState(() => _aiEnabled = controller.settings.aiEnabled);
      }
    } else {
      await controller.updateAiEnabled(value);
    }
  }

  Future<void> _toggleDeepCleaning(bool value) async {
    setState(() => _aiDeepCleaningEnabled = value);
    await context.read<SettingsController>().updateAiDeepCleaning(value);
  }

  void _applyProviderPreset(_AiProviderPreset preset) {
    setState(() {
      _baseUrlController.text = preset.baseUrl;
      _modelController.text = preset.model;
    });
    context.read<SettingsController>().clearAiTestResult();
  }

  Future<bool> _confirmAiHostConsent(String host) async {
    final l10n = AppLocalizations.of(context);
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.aiSearchConsentTitle),
          content: SingleChildScrollView(
            child: Text(l10n.aiSearchConsentBody(host)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.aiConsentApprove),
            ),
          ],
        );
      },
    );
    return approved == true;
  }

  Future<void> _testAiConnection() async {
    final saved = await _saveAi(showToast: false);
    if (!mounted || !saved) return;

    final controller = context.read<SettingsController>();
    final preferTraditional = _preferTraditional(context);
    var outcome = await controller.testAiConnection(
      preferTraditional: preferTraditional,
    );
    if (!mounted) return;

    final consentHost = outcome.consentRequiredHost;
    if (consentHost != null) {
      final approved = await _confirmAiHostConsent(consentHost);
      if (!mounted || !approved) return;
      await controller.grantAiConsentForHost(consentHost);
      if (!mounted) return;
      outcome = await controller.testAiConnection(
        preferTraditional: preferTraditional,
      );
      if (!mounted) return;
    }

    if (outcome.ok && !_aiEnabled) {
      setState(() => _aiEnabled = true);
      await controller.updateAiEnabled(true);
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
      WebSearchProvider.bocha => l10n.settingsWebSearchBocha,
      WebSearchProvider.zhipu => l10n.settingsWebSearchZhipu,
      WebSearchProvider.tavily => l10n.settingsWebSearchTavily,
      WebSearchProvider.brave => l10n.settingsWebSearchBrave,
      WebSearchProvider.none => l10n.settingsWebSearchNone,
    };
  }

  Widget _buildAiStatusPill({
    required BuildContext context,
    required AppLocalizations l10n,
    required AppSettings settings,
    required bool hasApiKey,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bool aiReady = settings.aiEnabled && hasApiKey;
    final bool keyDisabled = !settings.aiEnabled && hasApiKey;
    final bool missingKey = settings.aiEnabled && !hasApiKey;
    final bool nativeWeb = AiStructurer.supportsNativeWebSearch(
      baseUrl: settings.aiBaseUrl,
      model: settings.aiModel,
    );

    final IconData icon;
    final Color bgColor;
    final Color fgColor;
    final String label;

    if (aiReady) {
      icon = Icons.check_circle_outline;
      bgColor = scheme.secondaryContainer;
      fgColor = scheme.onSecondaryContainer;
      label = nativeWeb
          ? l10n.settingsAiStatusReadyNativeWeb(settings.aiModel)
          : l10n.settingsAiStatusReady(settings.aiModel);
    } else if (keyDisabled) {
      icon = Icons.warning_amber_rounded;
      bgColor = scheme.errorContainer;
      fgColor = scheme.onErrorContainer;
      label = l10n.settingsAiStatusKeyDisabled;
    } else if (missingKey) {
      icon = Icons.info_outline;
      bgColor = scheme.tertiaryContainer;
      fgColor = scheme.onTertiaryContainer;
      label = l10n.settingsAiStatusMissingKey;
    } else {
      icon = Icons.auto_awesome_outlined;
      bgColor = scheme.surfaceContainerHighest;
      fgColor = scheme.onSurfaceVariant;
      label = l10n.settingsAiStatusNotConfigured;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: fgColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: fgColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final localePref = context.select<LocaleController, AppLocalePreference>(
      (c) => c.preference,
    );
    final preferTraditional = localePref != AppLocalePreference.zhHans;
    final settings = context.select<SettingsController, AppSettings>(
      (c) => c.settings,
    );
    final hasApiKey = context.select<SettingsController, bool>(
      (c) => c.hasApiKey,
    );
    final hasSearchApiKey = context.select<SettingsController, bool>(
      (c) => c.hasSearchApiKey,
    );
    final isTestingAi = context.select<SettingsController, bool>(
      (c) => c.isTestingAi,
    );
    final aiTestMessage = context.select<SettingsController, String?>(
      (c) => c.aiTestMessage,
    );
    final aiTestSucceeded = context.select<SettingsController, bool?>(
      (c) => c.aiTestSucceeded,
    );
    final error = context.select<SettingsController, String?>((c) => c.error);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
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
                const SizedBox(height: 10),
                _buildAiStatusPill(
                  context: context,
                  l10n: l10n,
                  settings: settings,
                  hasApiKey: hasApiKey,
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.settingsAiEnableSwitch),
                  value: _aiEnabled,
                  onChanged: _toggleAiEnabled,
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.settingsAiPresetsLabel,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in _providerPresets)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          preferTraditional
                              ? preset.labelHant
                              : preset.labelHans,
                        ),
                        onPressed: () => _applyProviderPreset(preset),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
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
                  onChanged: _toggleDeepCleaning,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.settingsWebSearchSectionLabel,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final provider in WebSearchProvider.values)
                      ChoiceChip(
                        label: Text(_webSearchProviderLabel(l10n, provider)),
                        selected: _webSearchProvider == provider,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _webSearchProvider = provider);
                          }
                        },
                      ),
                  ],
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
                if (error != null) ...[
                  const SizedBox(height: 12),
                  StateBanner(
                    message: error,
                    isError: true,
                    onDismiss: () =>
                        context.read<SettingsController>().clearError(),
                  ),
                ],
                if (aiTestMessage != null) ...[
                  const SizedBox(height: 10),
                  StateBanner(
                    message: aiTestMessage,
                    isError: aiTestSucceeded == false,
                    onDismiss: () =>
                        context.read<SettingsController>().clearAiTestResult(),
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: isTestingAi ? null : _saveAi,
                      child: Text(l10n.settingsAiSaveButton),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: isTestingAi ? null : _testAiConnection,
                      icon: isTestingAi
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.wifi_tethering, size: 18),
                      label: Text(
                        isTestingAi
                            ? l10n.settingsAiTestingButton
                            : l10n.settingsAiTestButton,
                      ),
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

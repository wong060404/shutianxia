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
          .showSnackBar(const SnackBar(content: Text('已儲存 BYOK AI 設定')));
    }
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
        // 1. Bilingual Traditional / Simplified Chinese switcher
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
        const Text('外觀主題'),
        const SizedBox(height: 8),
        SegmentedButton<AppThemeMode>(
          segments: const [
            ButtonSegment(value: AppThemeMode.system, label: Text('跟隨系統')),
            ButtonSegment(value: AppThemeMode.light, label: Text('淺色')),
            ButtonSegment(value: AppThemeMode.dark, label: Text('深色')),
          ],
          selected: {settings.themeMode},
          onSelectionChanged: (values) {
            if (values.isNotEmpty) {
              context.read<SettingsController>().updateThemeMode(values.first);
            }
          },
        ),
        const Divider(height: 32),

        // 2. Remote HTTPS-only BYOK AI configuration
        Text(
          l10n.settingsAiSection,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(l10n.settingsAiNotice, style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('啟用 BYOK AI 章節標題建議'),
          value: _aiEnabled,
          onChanged: (value) => setState(() => _aiEnabled = value),
        ),
        TextField(
          controller: _baseUrlController,
          decoration: const InputDecoration(
            labelText: '遠端 HTTPS API Base URL',
            hintText: 'https://api.openai.com/v1',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _modelController,
          decoration: const InputDecoration(
            labelText: '模型名稱',
            hintText: 'gpt-4o-mini',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _apiKeyController,
          obscureText: true,
          decoration: InputDecoration(
            labelText: hasApiKey ? 'API Key（已安全儲存，輸入新值可覆蓋）' : '輸入您的 API Key',
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(onPressed: _saveAi, child: const Text('儲存 AI 設定')),
            if (hasApiKey)
              OutlinedButton(
                onPressed: () async {
                  await context.read<SettingsController>().clearApiKey();
                },
                child: const Text('清除 API Key'),
              ),
            if (settings.aiConsentedHost != null)
              OutlinedButton(
                onPressed: () async {
                  await context.read<SettingsController>().revokeAiConsent();
                },
                child: Text('撤銷外傳同意（${settings.aiConsentedHost}）'),
              ),
          ],
        ),
        const Divider(height: 32),

        // 3. Privacy, Legal & Open Source Licenses
        Text(
          l10n.settingsLegalSection,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsLegalNotice),
        const SizedBox(height: 8),
        const Text(
          '外部請求揭露：\n'
          '1. 搜尋公版書時，會將搜尋關鍵字傳送至對應公版書目錄（預設 gutendex.com）。\n'
          '2. 僅當您手動啟用並點擊 AI 章節標題功能、且明確同意目標主機後，才會傳送前 24 章開頭片段至您指定的遠端 HTTPS 服務。\n'
          '3. 公版書狀態依來源法域（美國法）判定，請依您所在地之版權法規使用。',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () {
            showLicensePage(
              context: context,
              applicationName: l10n.appTitle,
              applicationVersion: '0.1.0',
            );
          },
          icon: const Icon(Icons.description_outlined),
          label: const Text('檢視開源授權條款'),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/widgets/state_banner.dart';
import '../../data/audio/kokoro_model_manager.dart';
import '../../domain/models/audio_models.dart';
import '../../domain/services/voice_preset_catalog.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/settings_controller.dart';
import '../audio/audio_sheets.dart';

typedef _CloudTtsPreset = ({String label, String baseUrl, String model});

/// Dedicated settings sub-page for selecting the TTS engine (iOS System,
/// Offline Kokoro Neural, Cloud BYOK), managing the 140 MB Kokoro download,
/// picking iOS system Chinese voices, testing 8 voice presets, and clearing
/// cached audiobook clips.
class AudioSettingsScreen extends StatefulWidget {
  const AudioSettingsScreen({super.key});

  @override
  State<AudioSettingsScreen> createState() => _AudioSettingsScreenState();
}

class _AudioSettingsScreenState extends State<AudioSettingsScreen> {
  static const List<_CloudTtsPreset> _cloudPresets = [
    (
      label: 'OpenAI TTS',
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4o-mini-tts',
    ),
    (
      label: 'SiliconFlow CosyVoice2',
      baseUrl: 'https://api.siliconflow.cn/v1',
      model: 'FunAudioLLM/CosyVoice2-0.5B',
    ),
    (
      label: 'SiliconFlow FishSpeech',
      baseUrl: 'https://api.siliconflow.cn/v1',
      model: 'fishaudio/fish-speech-1.5',
    ),
    (
      label: 'OpenAI TTS-1 HD',
      baseUrl: 'https://api.openai.com/v1',
      model: 'tts-1-hd',
    ),
  ];

  late final TextEditingController _baseUrlController;
  late final TextEditingController _modelController;
  final TextEditingController _apiKeyController = TextEditingController();
  bool _syncedInitial = false;
  bool _obscureKey = true;
  bool _testingCloud = false;
  String? _previewingPresetId;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsController>().settings;
    _baseUrlController = TextEditingController(
      text: settings.audioCloudBaseUrl,
    );
    _modelController = TextEditingController(text: settings.audioCloudModel);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AudioPlayerController>().refreshSystemState();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncedInitial) {
      _syncedInitial = true;
      final settings = context.read<SettingsController>().settings;
      _baseUrlController.text = settings.audioCloudBaseUrl;
      _modelController.text = settings.audioCloudModel;
    }
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _modelController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  static String _friendlyVoiceQuality(String quality, bool preferTraditional) {
    return switch (quality) {
      'premium' => preferTraditional ? '進階 Siri' : '进阶 Siri',
      'enhanced' => preferTraditional ? '增強版' : '增强版',
      _ => preferTraditional ? '標準' : '标准',
    };
  }

  Future<void> _previewPreset(VoicePreset preset) async {
    final audio = context.read<AudioPlayerController>();
    final preferTraditional =
        Localizations.localeOf(context).scriptCode != 'Hans';
    setState(() => _previewingPresetId = preset.id);
    final result = await audio.previewVoicePreset(
      preset,
      preferTraditional: preferTraditional,
    );
    if (!mounted) return;
    setState(() => _previewingPresetId = null);
    if (result.needsConsent && result.consentRequiredHost != null) {
      final consented = await showAudioThirdPartyConsentDialog(
        context,
        host: result.consentRequiredHost!,
        isCloudTts: true,
      );
      if (consented && mounted) {
        await audio.previewVoicePreset(
          preset,
          preferTraditional: preferTraditional,
        );
      }
      return;
    }
    if (!result.ok && result.errorMessage != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.errorMessage!)));
    }
  }

  Future<void> _saveAndTestCloud() async {
    final l10n = AppLocalizations.of(context);
    final preferTraditional =
        Localizations.localeOf(context).scriptCode != 'Hans';
    final settings = context.read<SettingsController>();
    final audio = context.read<AudioPlayerController>();

    setState(() => _testingCloud = true);
    final ok = await settings.saveAudioCloudConfig(
      baseUrl: _baseUrlController.text,
      model: _modelController.text,
      newTtsApiKey: _apiKeyController.text,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _testingCloud = false);
      final err = settings.error;
      if (err != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err)));
        settings.clearError();
      }
      return;
    }

    _apiKeyController.clear();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.audioCloudSavedToast)));

    await settings.updateAudioSettings(ttsEngine: TtsEngineType.cloudByok);
    final preset = VoicePresetCatalog.byId(
      settings.settings.audioDefaultNarratorPresetId,
    );
    var preview = await audio.previewVoicePreset(
      preset,
      preferTraditional: preferTraditional,
    );
    if (!mounted) return;
    if (preview.needsConsent && preview.consentRequiredHost != null) {
      final agreed = await showAudioThirdPartyConsentDialog(
        context,
        host: preview.consentRequiredHost!,
        isCloudTts: true,
      );
      if (agreed && mounted) {
        preview = await audio.previewVoicePreset(
          preset,
          preferTraditional: preferTraditional,
        );
      }
    }
    if (!mounted) return;
    setState(() => _testingCloud = false);
    if (!preview.ok && preview.errorMessage != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(preview.errorMessage!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settingsController = context.watch<SettingsController>();
    final audioController = context.watch<AudioPlayerController>();
    final settings = settingsController.settings;
    final kokoroStatus = audioController.kokoroStatus;
    final cantoneseStatus = audioController.cantoneseStatus;
    final cacheMb = (audioController.cacheBytes / (1024 * 1024))
        .toStringAsFixed(1);

    final sortedVoices = [...audioController.systemVoices]
      ..sort((a, b) {
        final aMatch = a.matchesDialect(settings.audioSpeechLanguage);
        final bMatch = b.matchesDialect(settings.audioSpeechLanguage);
        if (aMatch != bMatch) {
          return aMatch ? -1 : 1;
        }
        return 0;
      });
    final preferTraditional =
        Localizations.localeOf(context).scriptCode != 'Hans';

    final effectiveEngine = audioController.resolveEffectiveEngine();
    final activeEngineSummary = switch (effectiveEngine) {
      TtsEngineType.cloudByok =>
        preferTraditional
            ? '目前生效：雲端 BYOK 語音（${settings.audioCloudModel}）'
            : '当前生效：云端 BYOK 语音（${settings.audioCloudModel}）',
      TtsEngineType.localKokoro =>
        settings.audioSpeechLanguage == AudioSpeechLanguage.cantonese
            ? (preferTraditional
                  ? '目前生效：廣東話離線 AI 模型（VITS Xiaomai · 獨立於系統語言）'
                  : '当前生效：广东话离线 AI 模型（VITS Xiaomai · 独立于系统语言）')
            : (kokoroStatus.isInstalled
                  ? (preferTraditional
                        ? '目前生效：普通話多角色離線 AI（Kokoro v1.1 · 獨立於系統語言）'
                        : '当前生效：普通话多角色离线 AI（Kokoro v1.1 · 独立于系统语言）')
                  : (preferTraditional
                        ? '目前生效：App 內置離線普通話 AI（Chaowen · 獨立於系統語言）'
                        : '当前生效：App 内置离线普通话 AI（Chaowen · 独立于系统语言）')),
      TtsEngineType.iosSystem =>
        settings.audioSpeechLanguage == AudioSpeechLanguage.cantonese
            ? (preferTraditional
                  ? '目前生效：內建廣東話語音（zh-HK）'
                  : '当前生效：内建广东话语音（zh-HK）')
            : (preferTraditional
                  ? '目前生效：內建普通話語音（zh-CN）'
                  : '当前生效：内建普通话语音（zh-CN）'),
    };

    return Scaffold(
      appBar: AppBar(title: Text(l10n.audioSettingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          _SectionTitle(title: l10n.audioLanguageSectionTitle),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.translate_rounded, size: 18),
                        label: Text(l10n.audioLanguageMandarin),
                        selected:
                            settings.audioSpeechLanguage ==
                            AudioSpeechLanguage.mandarin,
                        onSelected: (_) => audioController.setSpeechLanguage(
                          AudioSpeechLanguage.mandarin,
                        ),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.translate_rounded, size: 18),
                        label: Text(l10n.audioLanguageCantonese),
                        selected:
                            settings.audioSpeechLanguage ==
                            AudioSpeechLanguage.cantonese,
                        onSelected: (_) => audioController.setSpeechLanguage(
                          AudioSpeechLanguage.cantonese,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.verified_outlined,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          activeEngineSummary,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (settings.audioSpeechLanguage ==
                          AudioSpeechLanguage.cantonese &&
                      settings.audioTtsEngine == TtsEngineType.localKokoro &&
                      !cantoneseStatus.isInstalled) ...[
                    const SizedBox(height: 12),
                    StateBanner(message: l10n.audioLanguageCantoneseKokoroHint),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionTitle(title: l10n.audioDramaSectionTitle),
          const SizedBox(height: 8),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  secondary: Icon(
                    Icons.theater_comedy_outlined,
                    color: scheme.primary,
                  ),
                  title: Text(l10n.audioDramaModeTitle),
                  subtitle: Text(l10n.audioDramaModeSubtitle),
                  value: settings.audioDramaMode,
                  onChanged: (value) => audioController.setDramaMode(value),
                ),
                if (settings.audioDramaMode &&
                    settings.audioSpeechLanguage ==
                        AudioSpeechLanguage.mandarin &&
                    !kokoroStatus.isInstalled &&
                    settings.audioTtsEngine != TtsEngineType.cloudByok) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer.withValues(
                          alpha: 0.45,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                size: 18,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  l10n.audioDramaKokoroHintTitle,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            l10n.audioDramaKokoroHintDesc,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (kokoroStatus.state ==
                              KokoroInstallState.downloading) ...[
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                              value: kokoroStatus.progress.clamp(0.0, 1.0),
                            ),
                          ] else if (kokoroStatus.state ==
                              KokoroInstallState.extracting) ...[
                            const SizedBox(height: 10),
                            const LinearProgressIndicator(),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (kokoroStatus.isBusy)
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      audioController.cancelKokoroDownload(),
                                  icon: const Icon(Icons.close_rounded),
                                  label: Text(l10n.audioKokoroCancelButton),
                                )
                              else
                                FilledButton.tonalIcon(
                                  onPressed: () =>
                                      audioController.downloadKokoroModel(),
                                  icon: const Icon(Icons.download_rounded),
                                  label: Text(
                                    l10n.audioDramaKokoroDownloadAction,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionTitle(title: l10n.audioEngineSectionTitle),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                _EngineOptionTile(
                  icon: Icons.record_voice_over_outlined,
                  title: l10n.audioEngineIosSystemTitle,
                  subtitle: l10n.audioEngineIosSystemDesc,
                  selected: settings.audioTtsEngine == TtsEngineType.iosSystem,
                  onTap: () =>
                      audioController.setTtsEngine(TtsEngineType.iosSystem),
                ),
                const Divider(height: 1),
                _EngineOptionTile(
                  icon: Icons.memory_outlined,
                  title: l10n.audioEngineLocalKokoroTitle,
                  subtitle: l10n.audioEngineLocalKokoroDesc,
                  selected:
                      settings.audioTtsEngine == TtsEngineType.localKokoro,
                  onTap: () =>
                      audioController.setTtsEngine(TtsEngineType.localKokoro),
                ),
                const Divider(height: 1),
                _EngineOptionTile(
                  icon: Icons.cloud_outlined,
                  title: l10n.audioEngineCloudByokTitle,
                  subtitle: l10n.audioEngineCloudByokDesc,
                  selected: settings.audioTtsEngine == TtsEngineType.cloudByok,
                  onTap: () =>
                      audioController.setTtsEngine(TtsEngineType.cloudByok),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionTitle(title: l10n.audioKokoroCardTitle),
          const SizedBox(height: 8),
          _OfflinePackCard(
            title: l10n.audioMandarinPackTitle,
            installState: kokoroStatus.state,
            progress: kokoroStatus.progress,
            totalBytes: kokoroStatus.totalBytes,
            notInstalledText: l10n.audioKokoroStatusNotInstalled,
            errorMessage: kokoroStatus.errorMessage,
            onDownload: () => audioController.downloadKokoroModel(),
            onCancel: () => audioController.cancelKokoroDownload(),
            onDelete: () => audioController.deleteKokoroModel(),
          ),
          const SizedBox(height: 10),
          _OfflinePackCard(
            title: l10n.audioCantonesePackTitle,
            installState: cantoneseStatus.state,
            progress: cantoneseStatus.progress,
            totalBytes: cantoneseStatus.totalBytes,
            notInstalledText: l10n.audioCantonesePackNotInstalled,
            errorMessage: cantoneseStatus.errorMessage,
            onDownload: () => audioController.downloadCantoneseModel(),
            onCancel: () => audioController.cancelCantoneseDownload(),
            onDelete: () => audioController.deleteCantoneseModel(),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.audioCastNarratorLabel,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in VoicePresetCatalog.presets)
                        InputChip(
                          avatar: Icon(
                            _previewingPresetId == preset.id
                                ? Icons.graphic_eq_rounded
                                : Icons.volume_up_outlined,
                            size: 18,
                          ),
                          label: Text(preset.displayName(preferTraditional)),
                          selected:
                              settings.audioDefaultNarratorPresetId ==
                              preset.id,
                          onPressed: () async {
                            await settingsController.updateAudioSettings(
                              defaultNarratorPresetId: preset.id,
                            );
                            if (mounted) {
                              await _previewPreset(preset);
                            }
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionTitle(title: l10n.audioSystemVoiceSectionTitle),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StateBanner(message: l10n.audioLanguageHintSystem),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    selected: settings.audioSystemVoiceId == null,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: const Icon(Icons.auto_awesome_outlined),
                    title: Text(l10n.audioSystemVoiceAuto),
                    trailing: settings.audioSystemVoiceId == null
                        ? const Icon(Icons.check_circle_rounded)
                        : null,
                    onTap: () => audioController.setSystemVoiceOverride(null),
                  ),
                  for (final voice in sortedVoices)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      selected: settings.audioSystemVoiceId == voice.identifier,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      leading: const Icon(Icons.record_voice_over_outlined),
                      title: Text(voice.name),
                      subtitle: Text(
                        '${voice.isCantonese ? l10n.audioLanguageCantonese : l10n.audioLanguageMandarin} · '
                        '${voice.language} · ${_friendlyVoiceQuality(voice.quality, preferTraditional)}',
                      ),
                      trailing: settings.audioSystemVoiceId == voice.identifier
                          ? const Icon(Icons.check_circle_rounded)
                          : null,
                      onTap: () {
                        final targetLang = voice.isCantonese
                            ? AudioSpeechLanguage.cantonese
                            : AudioSpeechLanguage.mandarin;
                        audioController.setSystemVoiceOverride(
                          voice.identifier,
                          language: targetLang,
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionTitle(title: l10n.audioCloudSectionTitle),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.audioCloudPresetLabel,
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in _cloudPresets)
                        ActionChip(
                          label: Text(preset.label),
                          onPressed: () {
                            _baseUrlController.text = preset.baseUrl;
                            _modelController.text = preset.model;
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _baseUrlController,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: l10n.audioCloudBaseUrlLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _modelController,
                    decoration: InputDecoration(
                      labelText: l10n.audioCloudModelLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _apiKeyController,
                    obscureText: _obscureKey,
                    decoration: InputDecoration(
                      labelText: l10n.audioCloudApiKeyLabel,
                      hintText: settingsController.hasTtsApiKey
                          ? l10n.settingsAiKeySavedLabel
                          : l10n.settingsAiKeyInputLabel,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() => _obscureKey = !_obscureKey);
                        },
                        icon: Icon(
                          _obscureKey
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  if (settings.audioCloudConsentedHost != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.settingsAiRevokeConsent(
                              settings.audioCloudConsentedHost!,
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              settingsController.revokeAudioCloudConsent(),
                          child: Text(l10n.actionCancel),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _testingCloud ? null : _saveAndTestCloud,
                      icon: _testingCloud
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined),
                      label: Text(l10n.audioCloudSaveAndTestButton),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionTitle(title: l10n.audioCacheSectionTitle),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.audioCacheCurrentUsage(cacheMb),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: audioController.cacheBytes == 0
                        ? null
                        : () async {
                            await audioController.clearAudioCache();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(l10n.audioCacheClearedToast),
                              ),
                            );
                          },
                    icon: const Icon(Icons.cleaning_services_outlined),
                    label: Text(l10n.audioCacheClearButton),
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EngineOptionTile extends StatelessWidget {
  const _EngineOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: selected
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        foregroundColor: selected
            ? scheme.onPrimaryContainer
            : scheme.onSurface,
        child: Icon(icon),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? scheme.primary : scheme.onSurfaceVariant,
      ),
    );
  }
}

class _OfflinePackCard extends StatelessWidget {
  const _OfflinePackCard({
    required this.title,
    required this.installState,
    required this.progress,
    required this.totalBytes,
    required this.notInstalledText,
    required this.errorMessage,
    required this.onDownload,
    required this.onCancel,
    required this.onDelete,
  });

  final String title;
  final KokoroInstallState installState;
  final double progress;
  final int totalBytes;
  final String notInstalledText;
  final String? errorMessage;
  final VoidCallback onDownload;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final installedMb = (totalBytes / (1024 * 1024)).toStringAsFixed(0);
    final isInstalled = installState == KokoroInstallState.installed;
    final isBusy =
        installState == KokoroInstallState.downloading ||
        installState == KokoroInstallState.extracting;

    final statusText = switch (installState) {
      KokoroInstallState.installed => l10n.audioKokoroStatusInstalled(
        installedMb,
      ),
      KokoroInstallState.downloading => l10n.audioKokoroStatusDownloading(
        (progress * 100).round().clamp(0, 100),
      ),
      KokoroInstallState.extracting => l10n.audioKokoroStatusExtracting,
      KokoroInstallState.error => errorMessage ?? notInstalledText,
      KokoroInstallState.notInstalled => notInstalledText,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  isInstalled
                      ? Icons.check_circle_outline_rounded
                      : Icons.download_for_offline_outlined,
                  color: isInstalled ? scheme.primary : scheme.secondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(statusText, style: theme.textTheme.bodyMedium),
                ),
              ],
            ),
            if (installState == KokoroInstallState.downloading) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: progress.clamp(0.0, 1.0)),
            ] else if (installState == KokoroInstallState.extracting) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (isBusy)
                  OutlinedButton.icon(
                    onPressed: onCancel,
                    icon: const Icon(Icons.close_rounded),
                    label: Text(l10n.audioKokoroCancelButton),
                  )
                else if (isInstalled)
                  OutlinedButton.icon(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(l10n.audioKokoroDeleteButton),
                  )
                else
                  FilledButton.icon(
                    onPressed: onDownload,
                    icon: const Icon(Icons.download_rounded),
                    label: Text(l10n.audioKokoroDownloadButton),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

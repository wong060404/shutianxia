import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../domain/models/audio_models.dart';
import '../../domain/models/book.dart';
import '../../domain/services/voice_preset_catalog.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/settings_controller.dart';

/// Prompts the user for explicit third-party transmission consent
/// (Apple Guideline 5.1.2(i)) before sending dialogue context or TTS text to
/// [host]. Returns `true` if the user consented and persisted approval.
Future<bool> showAudioThirdPartyConsentDialog(
  BuildContext context, {
  required String host,
  required bool isCloudTts,
}) async {
  final l10n = AppLocalizations.of(context);
  final preferTraditional =
      Localizations.localeOf(context).scriptCode != 'Hans';
  final approved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(l10n.aiConsentTitle),
        content: Text(
          isCloudTts
              ? (preferTraditional
                    ? '即將把目前朗讀文字片段傳送至您自行設定的第三方語音服務（$host）以合成音訊。\n\n確認即代表您同意傳送必要文字內容，本 App 不會紀錄或上傳您的整本書籍。'
                    : '即将把当前朗读文字片段传送至您自行设置的第三方语音服务（$host）以合成音频。\n\n确认即代表您同意传送必要文字内容，本 App 不会记录或上传您的整本书籍。')
              : l10n.aiConsentBody(host),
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
  if (approved == true && context.mounted) {
    final settings = context.read<SettingsController>();
    if (isCloudTts) {
      await settings.grantAudioCloudConsentForHost(host);
    } else {
      await settings.grantAiConsentForHost(host);
    }
    return true;
  }
  return false;
}

/// Shows the Dynamic-Island-friendly playback speed picker modal sheet.
Future<void> showAudioSpeedSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const AudioSpeedSheet(),
  );
}

class AudioSpeedSheet extends StatelessWidget {
  const AudioSpeedSheet({super.key});

  static const List<double> _presets = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final currentRate = context.select<AudioPlayerController, double>(
      (c) => c.state.playbackRate,
    );
    final clampedRate = currentRate.clamp(0.5, 2.0);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PinnedSheetHeader(
                title: l10n.audioSpeedSheetTitle,
                trailing: Text(
                  '${clampedRate.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '').replaceFirst(RegExp(r'\.$'), '.0')}x',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Slider(
                value: clampedRate,
                min: 0.5,
                max: 2.0,
                divisions: 15,
                label: '${clampedRate.toStringAsFixed(2)}x',
                onChanged: (value) {
                  context.read<AudioPlayerController>().setPlaybackRate(value);
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final rate in _presets)
                    ChoiceChip(
                      label: Text('${rate}x'),
                      selected: (clampedRate - rate).abs() < 0.05,
                      onSelected: (_) {
                        context.read<AudioPlayerController>().setPlaybackRate(
                          rate,
                        );
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the Dynamic-Island-friendly sleep timer picker modal sheet.
Future<void> showAudioSleepTimerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const AudioSleepTimerSheet(),
  );
}

class AudioSleepTimerSheet extends StatelessWidget {
  const AudioSleepTimerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = context.watch<AudioPlayerController>();
    final state = controller.state;

    final options = <(SleepTimerMode mode, String label, IconData icon)>[
      (SleepTimerMode.off, l10n.audioSleepOff, Icons.timer_off_outlined),
      (
        SleepTimerMode.minutes15,
        l10n.audioSleepMinutes(15),
        Icons.timer_outlined,
      ),
      (
        SleepTimerMode.minutes30,
        l10n.audioSleepMinutes(30),
        Icons.timer_outlined,
      ),
      (
        SleepTimerMode.minutes45,
        l10n.audioSleepMinutes(45),
        Icons.timer_outlined,
      ),
      (
        SleepTimerMode.minutes60,
        l10n.audioSleepMinutes(60),
        Icons.timer_outlined,
      ),
      (
        SleepTimerMode.endOfChapter,
        l10n.audioSleepEndOfChapter,
        Icons.auto_stories_outlined,
      ),
      (
        SleepTimerMode.endOfTwoChapters,
        l10n.audioSleepEndOfTwoChapters,
        Icons.menu_book_outlined,
      ),
    ];

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PinnedSheetHeader(
                title: l10n.audioSleepSheetTitle,
                trailing: state.sleepRemainingSeconds > 0
                    ? Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          formatRemainingDuration(state.sleepRemainingSeconds),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: options.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final item = options[index];
                    final selected = state.sleepTimerMode == item.$1;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      selected: selected,
                      leading: Icon(item.$3),
                      title: Text(item.$2),
                      trailing: selected
                          ? const Icon(Icons.check_circle_rounded)
                          : null,
                      onTap: () {
                        controller.setSleepTimer(item.$1);
                        Navigator.of(context).pop();
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Formats seconds into `mm:ss`.
String formatRemainingDuration(int totalSeconds) {
  final clamped = totalSeconds.clamp(0, 86400);
  final mins = (clamped ~/ 60).toString().padLeft(2, '0');
  final secs = (clamped % 60).toString().padLeft(2, '0');
  return '$mins:$secs';
}

/// Shows the narration mode + multi-role voice preset configuration sheet.
Future<void> showAudioVoiceCastSheet(
  BuildContext context, {
  Book? book,
  int? chapterIndex,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => AudioVoiceCastSheet(book: book, chapterIndex: chapterIndex),
  );
}

class AudioVoiceCastSheet extends StatefulWidget {
  const AudioVoiceCastSheet({super.key, this.book, this.chapterIndex});

  final Book? book;
  final int? chapterIndex;

  @override
  State<AudioVoiceCastSheet> createState() => _AudioVoiceCastSheetState();
}

class _AudioVoiceCastSheetState extends State<AudioVoiceCastSheet> {
  String? _previewingPresetId;

  Future<void> _previewPreset(VoicePreset preset) async {
    final controller = context.read<AudioPlayerController>();
    final preferTraditional =
        Localizations.localeOf(context).scriptCode != 'Hans';
    setState(() => _previewingPresetId = preset.id);
    final result = await controller.previewVoicePreset(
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
        await controller.previewVoicePreset(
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

  Future<void> _pickPresetForRole({
    required Book? book,
    required VoiceRole role,
    required AudiobookCast cast,
  }) async {
    final l10n = AppLocalizations.of(context);
    final preferTraditional =
        Localizations.localeOf(context).scriptCode != 'Hans';
    final controller = context.read<AudioPlayerController>();
    final settings = context.read<SettingsController>();

    final chosen = await showModalBottomSheet<VoicePreset>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (pickerContext) {
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(pickerContext).height * 0.72,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PinnedSheetHeader(
                    title: l10n.audioCastSelectPresetTitle(role.name),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: VoicePresetCatalog.presets.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (ctx, idx) {
                        final preset = VoicePresetCatalog.presets[idx];
                        final isSelected = preset.id == role.providerVoiceId;
                        return Card(
                          elevation: 0,
                          color: isSelected
                              ? Theme.of(ctx).colorScheme.primaryContainer
                                    .withValues(alpha: 0.45)
                              : Theme.of(ctx).colorScheme.surfaceContainerLow,
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            leading: CircleAvatar(
                              child: Icon(
                                preset.gender == VoiceGender.female
                                    ? Icons.face_3_outlined
                                    : Icons.face_6_outlined,
                              ),
                            ),
                            title: Text(preset.displayName(preferTraditional)),
                            subtitle: Text(
                              preset.description(preferTraditional),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: l10n.audioCastPreviewTooltip,
                                  onPressed: () => _previewPreset(preset),
                                  icon: Icon(
                                    _previewingPresetId == preset.id
                                        ? Icons.graphic_eq_rounded
                                        : Icons.volume_up_outlined,
                                  ),
                                ),
                                if (isSelected)
                                  const Icon(Icons.check_circle_rounded),
                              ],
                            ),
                            onTap: () =>
                                Navigator.of(pickerContext).pop(preset),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (chosen == null || !mounted) return;

    if (book != null) {
      final updatedRole = role.copyWith(
        providerVoiceId: chosen.id,
        gender: chosen.gender,
        tone: chosen.description(preferTraditional),
      );
      final nextCast = cast.upsertRole(updatedRole);
      await controller.updateBookCast(book, nextCast);
    }

    if (role.id == cast.narratorRoleId) {
      await settings.updateAudioSettings(defaultNarratorPresetId: chosen.id);
    } else if (role.id == 'dialogue_character' ||
        role.id == 'dialogue_default') {
      await settings.updateAudioSettings(defaultDialoguePresetId: chosen.id);
    }
  }

  Future<void> _runAiAttribution(Book book, int chapterIndex) async {
    final controller = context.read<AudioPlayerController>();
    final preferTraditional =
        Localizations.localeOf(context).scriptCode != 'Hans';
    var result = await controller.runAiSpeakerAttribution(
      book: book,
      chapterIndex: chapterIndex,
    );
    if (!mounted) return;
    if (result.needsConsent && result.consentRequiredHost != null) {
      final agreed = await showAudioThirdPartyConsentDialog(
        context,
        host: result.consentRequiredHost!,
        isCloudTts: false,
      );
      if (agreed && mounted) {
        result = await controller.runAiSpeakerAttribution(
          book: book,
          chapterIndex: chapterIndex,
        );
      } else {
        return;
      }
    }
    if (!mounted) return;
    if (result.errorMessage != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.errorMessage!)));
    } else if (result.ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            preferTraditional
                ? '已完成本章對話角色辨識（共 ${result.discoveredSpeakersCount} 個說話角色）'
                : '已完成本章对话角色识别（共 ${result.discoveredSpeakersCount} 个说话角色）',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final preferTraditional =
        Localizations.localeOf(context).scriptCode != 'Hans';
    final controller = context.watch<AudioPlayerController>();
    final appSettings = context.watch<SettingsController>().settings;
    final effectiveBook = widget.book ?? controller.activeBook;
    final effectiveChapter =
        widget.chapterIndex ?? controller.state.chapterIndex;
    final cast =
        (effectiveBook != null && controller.activeBook?.id == effectiveBook.id)
        ? controller.activeCast
        : (effectiveBook?.audiobookCast ?? controller.activeCast);
    final mode = controller.state.narrationMode;

    final narratorRole = cast.roleById(cast.narratorRoleId);
    final defaultDialogueRole = cast.roles.firstWhere(
      (r) => r.id == 'dialogue_character' || r.id == 'dialogue_default',
      orElse: () => VoicePresetCatalog.byId(
        appSettings.audioDefaultDialoguePresetId,
      ).toVoiceRole(
        roleId: 'dialogue_character',
        roleName: preferTraditional ? '角色對話' : '角色对话',
        type: VoiceRoleType.character,
      ),
    );
    final characterRoles = cast.roles
        .where(
          (r) =>
              r.type == VoiceRoleType.character &&
              r.id != defaultDialogueRole.id &&
              r.id != 'dialogue_character' &&
              r.id != 'dialogue_default',
        )
        .toList(growable: false);

    final modeDesc = switch (mode) {
      AudioNarrationMode.singleVoice => l10n.audioNarrationModeSingleDesc,
      AudioNarrationMode.multiRoleRule => l10n.audioNarrationModeMultiRuleDesc,
      AudioNarrationMode.multiRoleAi => l10n.audioNarrationModeMultiAiDesc,
    };

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PinnedSheetHeader(title: l10n.audioVoiceCastSheetTitle),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.audioLanguageSectionTitle,
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text(l10n.audioLanguageMandarin),
                            selected:
                                controller.state.speechLanguage ==
                                AudioSpeechLanguage.mandarin,
                            onSelected: (_) => controller.setSpeechLanguage(
                              AudioSpeechLanguage.mandarin,
                            ),
                          ),
                          ChoiceChip(
                            label: Text(l10n.audioLanguageCantonese),
                            selected:
                                controller.state.speechLanguage ==
                                AudioSpeechLanguage.cantonese,
                            onSelected: (_) => controller.setSpeechLanguage(
                              AudioSpeechLanguage.cantonese,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n.audioNarrationModeLabel,
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text(l10n.audioNarrationModeSingle),
                            selected: mode == AudioNarrationMode.singleVoice,
                            onSelected: (_) => controller.setNarrationMode(
                              AudioNarrationMode.singleVoice,
                            ),
                          ),
                          ChoiceChip(
                            label: Text(l10n.audioNarrationModeMultiRule),
                            selected: mode == AudioNarrationMode.multiRoleRule,
                            onSelected: (_) => controller.setNarrationMode(
                              AudioNarrationMode.multiRoleRule,
                            ),
                          ),
                          ChoiceChip(
                            label: Text(l10n.audioNarrationModeMultiAi),
                            selected: mode == AudioNarrationMode.multiRoleAi,
                            onSelected: (_) => controller.setNarrationMode(
                              AudioNarrationMode.multiRoleAi,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        modeDesc,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _VoiceRoleTile(
                        role: narratorRole,
                        badgeLabel: l10n.audioCastNarratorLabel,
                        isPreviewing:
                            _previewingPresetId ==
                            VoicePresetCatalog.resolveForRole(narratorRole).id,
                        onPreview: () => _previewPreset(
                          VoicePresetCatalog.resolveForRole(narratorRole),
                        ),
                        onTap: () => _pickPresetForRole(
                          book: effectiveBook,
                          role: narratorRole,
                          cast: cast,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _VoiceRoleTile(
                        role: defaultDialogueRole,
                        badgeLabel: l10n.audioCastDialogueDefaultLabel,
                        isPreviewing:
                            _previewingPresetId ==
                            VoicePresetCatalog.resolveForRole(
                              defaultDialogueRole,
                            ).id,
                        onPreview: () => _previewPreset(
                          VoicePresetCatalog.resolveForRole(
                            defaultDialogueRole,
                          ),
                        ),
                        onTap: () => _pickPresetForRole(
                          book: effectiveBook,
                          role: defaultDialogueRole,
                          cast: cast,
                        ),
                      ),
                      if (effectiveBook != null) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.audioCastCharactersHeader(
                                  characterRoles.length,
                                ),
                                style: theme.textTheme.labelLarge,
                              ),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: controller.isBusyAttributing
                                  ? null
                                  : () => _runAiAttribution(
                                      effectiveBook,
                                      effectiveChapter,
                                    ),
                              icon: controller.isBusyAttributing
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.auto_awesome_outlined),
                              label: Text(
                                controller.isBusyAttributing
                                    ? l10n.audioCastAiAnalyzing
                                    : l10n.audioCastAiAnalyzeButton,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final charRole in characterRoles) ...[
                          _VoiceRoleTile(
                            role: charRole,
                            isPreviewing:
                                _previewingPresetId ==
                                VoicePresetCatalog.resolveForRole(charRole).id,
                            onPreview: () => _previewPreset(
                              VoicePresetCatalog.resolveForRole(charRole),
                            ),
                            onTap: () => _pickPresetForRole(
                              book: effectiveBook,
                              role: charRole,
                              cast: cast,
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PinnedSheetHeader extends StatelessWidget {
  const _PinnedSheetHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        const SizedBox(width: 4),
        IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }
}

class _VoiceRoleTile extends StatelessWidget {
  const _VoiceRoleTile({
    required this.role,
    required this.isPreviewing,
    required this.onPreview,
    required this.onTap,
    this.badgeLabel,
  });

  final VoiceRole role;
  final String? badgeLabel;
  final bool isPreviewing;
  final VoidCallback onPreview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final preset = VoicePresetCatalog.resolveForRole(role);

    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: ListTile(
        onTap: onTap,
        title: Row(
          children: [
            Flexible(
              child: Text(
                role.name,
                style: theme.textTheme.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (badgeLabel != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badgeLabel!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          '${preset.displayName(Localizations.localeOf(context).scriptCode != 'Hans')} · '
          '${preset.description(Localizations.localeOf(context).scriptCode != 'Hans')}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: l10n.audioCastPreviewTooltip,
              onPressed: onPreview,
              icon: Icon(
                isPreviewing
                    ? Icons.graphic_eq_rounded
                    : Icons.volume_up_outlined,
                color: scheme.primary,
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}

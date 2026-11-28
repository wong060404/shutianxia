import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/art_assets.dart';
import '../../app/design_tokens.dart';
import '../../app/theme.dart';
import '../../app/widgets/editorial_art.dart';
import '../../core/locale_preference.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/services/chinese_script_converter.dart';
import '../../l10n/app_localizations.dart';
import '../../state/locale_controller.dart';
import '../../state/settings_controller.dart';
import '../reader/reader_font_picker.dart';

/// Dedicated full-page Reading & Page-Turn settings screen with a live paper
/// typography preview card so users can tune reading defaults outside the reader.
class ReadingSettingsScreen extends StatelessWidget {
  const ReadingSettingsScreen({super.key});

  Widget _themeSwatch(ReaderTheme theme, Color borderColor) {
    final palette = readerPaletteFor(theme);
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: palette.background,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 1.2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = context.select<SettingsController, AppSettings>(
      (c) => c.settings,
    );
    final preferTraditional =
        context.select<LocaleController, AppLocalePreference>(
          (c) => c.preference,
        ) !=
        AppLocalePreference.zhHans;
    final controller = context.read<SettingsController>();
    final palette = readerPaletteFor(settings.readerTheme);
    final rawPara1 = preferTraditional
        ? '滾滾長江東逝水，浪花淘盡英雄。是非成敗轉頭空，青山依舊在，幾度夕陽紅。'
        : '滚滚长江东逝水，浪花淘尽英雄。是非成败转头空，青山依旧在，几度夕阳红。';
    final rawPara2 = preferTraditional
        ? '一壺濁酒喜相逢，古今多少事，都付笑談中。'
        : '一壶浊酒喜相逢，古今多少事，都付笑谈中。';
    final para1 = ChineseScriptConverter.convert(
      rawPara1,
      settings.readerScriptMode,
    );
    final para2 = ChineseScriptConverter.convert(
      rawPara2,
      settings.readerScriptMode,
    );
    final sample1 = settings.readerFirstLineIndent
        ? '\u3000\u3000$para1'
        : para1;
    final sample2 = settings.readerFirstLineIndent
        ? '\u3000\u3000$para2'
        : para2;
    final previewAlign = settings.readerTextAlign == ReaderTextAlign.justify
        ? TextAlign.justify
        : TextAlign.start;

    final paperTexture = ArtAssets.paperTextureFor(settings.readerTheme);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsCatReadingTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          // Live typography & paper preview card
          Container(
            decoration: BoxDecoration(
              color: palette.background,
              image: paperTexture == null
                  ? null
                  : DecorationImage(
                      image: AssetImage(paperTexture),
                      repeat: ImageRepeat.repeat,
                      opacity: 0.26,
                      filterQuality: FilterQuality.low,
                    ),
              borderRadius: BorderRadius.circular(DesignTokens.radiusCard),
              border: Border.all(color: palette.border),
            ),
            padding: EdgeInsets.symmetric(
              horizontal: settings.readerMarginPreset.horizontalPadding,
              vertical: 18,
            ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    sample1,
                    textAlign: previewAlign,
                    style: readerTextStyleFor(settings, palette),
                  ),
                  SizedBox(height: settings.readerParagraphSpacing),
                  Text(
                    sample2,
                    textAlign: previewAlign,
                    style: readerTextStyleFor(settings, palette),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Card 1: Paper Palette, Flow & Page-Turn Effects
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
                          l10n.readerPageTurnEffectLabel,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.readerThemeLabel,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ReaderTheme>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: ReaderTheme.paper,
                          icon: _themeSwatch(ReaderTheme.paper, scheme.outline),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerThemePaper, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: ReaderTheme.sepia,
                          icon: _themeSwatch(ReaderTheme.sepia, scheme.outline),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerThemeSepia, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: ReaderTheme.sage,
                          icon: _themeSwatch(ReaderTheme.sage, scheme.outline),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerThemeSage, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: ReaderTheme.night,
                          icon: _themeSwatch(ReaderTheme.night, scheme.outline),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerThemeNight, maxLines: 1),
                          ),
                        ),
                      ],
                      selected: {settings.readerTheme},
                      onSelectionChanged: (values) {
                        if (values.isNotEmpty) {
                          controller.updateReaderSettings(
                            readerTheme: values.first,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.readerFlowModeLabel,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ReaderFlowMode>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: ReaderFlowMode.paginated,
                          icon: const Icon(
                            Icons.auto_stories_outlined,
                            size: 16,
                          ),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerFlowPaginated, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: ReaderFlowMode.scrolled,
                          icon: const Icon(Icons.swap_vert, size: 16),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerFlowScrolled, maxLines: 1),
                          ),
                        ),
                      ],
                      selected: {settings.readerFlowMode},
                      onSelectionChanged: (values) {
                        if (values.isNotEmpty) {
                          controller.updateReaderSettings(
                            readerFlowMode: values.first,
                          );
                        }
                      },
                    ),
                  ),
                  if (settings.readerFlowMode == ReaderFlowMode.paginated) ...[
                    const SizedBox(height: 14),
                    Text(
                      l10n.readerPageTurnEffectLabel,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final entry in [
                          (
                            ReaderPageTurnEffect.simulation,
                            l10n.readerEffectSimulation,
                          ),
                          (ReaderPageTurnEffect.cover, l10n.readerEffectCover),
                          (ReaderPageTurnEffect.slide, l10n.readerEffectSlide),
                          (ReaderPageTurnEffect.fade, l10n.readerEffectFade),
                          (ReaderPageTurnEffect.none, l10n.readerEffectNone),
                        ])
                          ChoiceChip(
                            label: Text(entry.$2),
                            selected: settings.readerPageTurnEffect == entry.$1,
                            onSelected: (_) => controller.updateReaderSettings(
                              readerPageTurnEffect: entry.$1,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.readerTapTurnModeLabel,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ReaderTapTurnMode>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: [
                          ButtonSegment(
                            value: ReaderTapTurnMode.standard,
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(l10n.readerTapStandard, maxLines: 1),
                            ),
                          ),
                          ButtonSegment(
                            value: ReaderTapTurnMode.oneHandNext,
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                l10n.readerTapOneHandNext,
                                maxLines: 1,
                              ),
                            ),
                          ),
                        ],
                        selected: {settings.readerTapTurnMode},
                        onSelectionChanged: (values) {
                          if (values.isNotEmpty) {
                            controller.updateReaderSettings(
                              readerTapTurnMode: values.first,
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Card 2: Typography, Margins, Dimming & Auto-Read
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
                          l10n.readerSettingsTitle,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(l10n.readerFontLabel, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  const ReaderFontPicker(
                    allowDeleteCustomFonts: true,
                    showImportHint: true,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.readerMarginLabel,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ReaderMarginPreset>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: ReaderMarginPreset.compact,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerMarginCompact, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: ReaderMarginPreset.standard,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerMarginStandard, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: ReaderMarginPreset.generous,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerMarginGenerous, maxLines: 1),
                          ),
                        ),
                      ],
                      selected: {settings.readerMarginPreset},
                      onSelectionChanged: (values) {
                        if (values.isNotEmpty) {
                          controller.updateReaderSettings(
                            readerMarginPreset: values.first,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.readerScriptModeLabel,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ReaderScriptMode>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: ReaderScriptMode.original,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerScriptOriginal, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: ReaderScriptMode.traditional,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              l10n.readerScriptTraditional,
                              maxLines: 1,
                            ),
                          ),
                        ),
                        ButtonSegment(
                          value: ReaderScriptMode.simplified,
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              l10n.readerScriptSimplified,
                              maxLines: 1,
                            ),
                          ),
                        ),
                      ],
                      selected: {settings.readerScriptMode},
                      onSelectionChanged: (values) {
                        if (values.isNotEmpty) {
                          controller.updateReaderSettings(
                            readerScriptMode: values.first,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.readerTextAlignLabel,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ReaderTextAlign>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: ReaderTextAlign.start,
                          icon: const Icon(
                            Icons.format_align_left_rounded,
                            size: 16,
                          ),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(l10n.readerTextAlignStart, maxLines: 1),
                          ),
                        ),
                        ButtonSegment(
                          value: ReaderTextAlign.justify,
                          icon: const Icon(
                            Icons.format_align_justify_rounded,
                            size: 16,
                          ),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              l10n.readerTextAlignJustify,
                              maxLines: 1,
                            ),
                          ),
                        ),
                      ],
                      selected: {settings.readerTextAlign},
                      onSelectionChanged: (values) {
                        if (values.isNotEmpty) {
                          controller.updateReaderSettings(
                            readerTextAlign: values.first,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  _SliderHeader(
                    label: l10n.readerFontSizeLabel,
                    valueText: '${settings.readerFontSize.round()} pt',
                  ),
                  Slider(
                    value: settings.readerFontSize,
                    min: 14,
                    max: 28,
                    divisions: 14,
                    onChanged: (v) =>
                        controller.updateReaderSettings(readerFontSize: v),
                  ),
                  _SliderHeader(
                    label: l10n.readerLineHeightLabel,
                    valueText: settings.readerLineHeight.toStringAsFixed(2),
                  ),
                  Slider(
                    value: settings.readerLineHeight,
                    min: 1.3,
                    max: 2.1,
                    divisions: 16,
                    onChanged: (v) =>
                        controller.updateReaderSettings(readerLineHeight: v),
                  ),
                  _SliderHeader(
                    label: l10n.readerLetterSpacingLabel,
                    valueText: settings.readerLetterSpacing.toStringAsFixed(1),
                  ),
                  Slider(
                    value: settings.readerLetterSpacing,
                    min: 0.0,
                    max: 3.0,
                    divisions: 15,
                    onChanged: (v) =>
                        controller.updateReaderSettings(readerLetterSpacing: v),
                  ),
                  _SliderHeader(
                    label: l10n.readerParagraphSpacingLabel,
                    valueText: '${settings.readerParagraphSpacing.round()} pt',
                  ),
                  Slider(
                    value: settings.readerParagraphSpacing,
                    min: 0.0,
                    max: 24.0,
                    divisions: 12,
                    onChanged: (v) => controller.updateReaderSettings(
                      readerParagraphSpacing: v,
                    ),
                  ),
                  _SliderHeader(
                    label: l10n.readerDimLabel,
                    valueText:
                        '${(settings.readerBrightnessDim * 100).round()}%',
                  ),
                  Slider(
                    value: settings.readerBrightnessDim,
                    min: 0.0,
                    max: 0.6,
                    divisions: 12,
                    onChanged: (v) =>
                        controller.updateReaderSettings(readerBrightnessDim: v),
                  ),
                  const Divider(height: 16),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.readerFirstLineIndentTitle,
                      style: theme.textTheme.bodyMedium,
                    ),
                    value: settings.readerFirstLineIndent,
                    onChanged: (v) => controller.updateReaderSettings(
                      readerFirstLineIndent: v,
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.readerShowStatusBarTitle,
                      style: theme.textTheme.bodyMedium,
                    ),
                    value: settings.readerShowStatusBar,
                    onChanged: (v) =>
                        controller.updateReaderSettings(readerShowStatusBar: v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.readerAutoReadEnableTitle,
                      style: theme.textTheme.bodyMedium,
                    ),
                    subtitle: Text(
                      l10n.readerAutoReadEnableSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    value: settings.readerAutoReadEnabled,
                    onChanged: (v) => controller.updateReaderSettings(
                      readerAutoReadEnabled: v,
                    ),
                  ),
                  if (settings.readerAutoReadEnabled) ...[
                    const SizedBox(height: 8),
                    _SliderHeader(
                      label: l10n.readerAutoReadSpeedLabel,
                      valueText:
                          '${settings.readerAutoReadSpeed.toStringAsFixed(1)}x',
                    ),
                    Slider(
                      value: settings.readerAutoReadSpeed,
                      min: 0.5,
                      max: 3.0,
                      divisions: 10,
                      onChanged: (v) => controller.updateReaderSettings(
                        readerAutoReadSpeed: v,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SliderHeader extends StatelessWidget {
  const _SliderHeader({required this.label, required this.valueText});

  final String label;
  final String valueText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(label, style: theme.textTheme.titleSmall)),
        Text(
          valueText,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

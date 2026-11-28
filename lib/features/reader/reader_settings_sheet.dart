import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../app/widgets/editorial_art.dart';
import '../../domain/models/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/settings_controller.dart';
import 'reader_font_picker.dart';

/// Modal bottom sheet adjusting reader paper theme (4 Eastern palettes),
/// reading flow (paginated vs vertical scroll), font family, page margins,
/// font size, line height, and eye-care night dimming in real time.
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({super.key, this.onDisableAutoRead});

  final VoidCallback? onDisableAutoRead;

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
      (controller) => controller.settings,
    );
    final controller = context.read<SettingsController>();

    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.62;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Pinned header bar (never scrolls away; avoids Dynamic Island
            // swipe conflicts by providing explicit one-tap close + tap-outside
            // dismiss on the live reading area above).
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  const VermilionSealDot(size: 8),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.readerSettingsTitle,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: l10n.actionClose,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Four Eastern paper palettes (宣紙 / 古籍 / 竹青 / 松煙)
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
                            icon: _themeSwatch(
                              ReaderTheme.paper,
                              scheme.outline,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(l10n.readerThemePaper, maxLines: 1),
                            ),
                          ),
                          ButtonSegment(
                            value: ReaderTheme.sepia,
                            icon: _themeSwatch(
                              ReaderTheme.sepia,
                              scheme.outline,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(l10n.readerThemeSepia, maxLines: 1),
                            ),
                          ),
                          ButtonSegment(
                            value: ReaderTheme.sage,
                            icon: _themeSwatch(
                              ReaderTheme.sage,
                              scheme.outline,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(l10n.readerThemeSage, maxLines: 1),
                            ),
                          ),
                          ButtonSegment(
                            value: ReaderTheme.night,
                            icon: _themeSwatch(
                              ReaderTheme.night,
                              scheme.outline,
                            ),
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
                    // 2. Reading flow mode (Paginated vs Vertical Scroll)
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
                              child: Text(
                                l10n.readerFlowPaginated,
                                maxLines: 1,
                              ),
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
                    const SizedBox(height: 14),
                    // 2b. Page-turn visual effect (仿真 / 覆蓋 / 平移 / 淡入 / 無動畫)
                    if (settings.readerFlowMode ==
                        ReaderFlowMode.paginated) ...[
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
                            (
                              ReaderPageTurnEffect.cover,
                              l10n.readerEffectCover,
                            ),
                            (
                              ReaderPageTurnEffect.slide,
                              l10n.readerEffectSlide,
                            ),
                            (ReaderPageTurnEffect.fade, l10n.readerEffectFade),
                            (ReaderPageTurnEffect.none, l10n.readerEffectNone),
                          ])
                            ChoiceChip(
                              label: Text(entry.$2),
                              selected:
                                  settings.readerPageTurnEffect == entry.$1,
                              onSelected: (_) =>
                                  controller.updateReaderSettings(
                                    readerPageTurnEffect: entry.$1,
                                  ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // 2c. Tap-zone mode (左退右進 / 單手皆進)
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
                                child: Text(
                                  l10n.readerTapStandard,
                                  maxLines: 1,
                                ),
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
                      const SizedBox(height: 14),
                    ],
                    // 3. Font style (7 curated CJK fonts + custom local .ttf/.otf import)
                    Text(
                      l10n.readerFontLabel,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    const ReaderFontPicker(),
                    const SizedBox(height: 14),
                    // 4. Page margin presets (窄 / 標準 / 寬)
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
                              child: Text(
                                l10n.readerMarginCompact,
                                maxLines: 1,
                              ),
                            ),
                          ),
                          ButtonSegment(
                            value: ReaderMarginPreset.standard,
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                l10n.readerMarginStandard,
                                maxLines: 1,
                              ),
                            ),
                          ),
                          ButtonSegment(
                            value: ReaderMarginPreset.generous,
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                l10n.readerMarginGenerous,
                                maxLines: 1,
                              ),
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
                    // 4b. Live non-destructive Traditional ↔ Simplified conversion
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
                              child: Text(
                                l10n.readerScriptOriginal,
                                maxLines: 1,
                              ),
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
                    // 4c. Text alignment (靠左 / 兩端對齊)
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
                              child: Text(
                                l10n.readerTextAlignStart,
                                maxLines: 1,
                              ),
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
                    // 5. Font size
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.readerFontSizeLabel,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          '${settings.readerFontSize.round()} pt',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: settings.readerFontSize,
                      min: 14,
                      max: 28,
                      divisions: 14,
                      label: '${settings.readerFontSize.round()}',
                      onChanged: (value) {
                        controller.updateReaderSettings(readerFontSize: value);
                      },
                    ),
                    // 6. Line height
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.readerLineHeightLabel,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          settings.readerLineHeight.toStringAsFixed(2),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: settings.readerLineHeight,
                      min: 1.3,
                      max: 2.1,
                      divisions: 16,
                      label: settings.readerLineHeight.toStringAsFixed(2),
                      onChanged: (value) {
                        controller.updateReaderSettings(
                          readerLineHeight: value,
                        );
                      },
                    ),
                    // 6b. Letter spacing
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.readerLetterSpacingLabel,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          settings.readerLetterSpacing.toStringAsFixed(1),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: settings.readerLetterSpacing,
                      min: 0.0,
                      max: 3.0,
                      divisions: 15,
                      label: settings.readerLetterSpacing.toStringAsFixed(1),
                      onChanged: (value) {
                        controller.updateReaderSettings(
                          readerLetterSpacing: value,
                        );
                      },
                    ),
                    // 6c. Paragraph spacing
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.readerParagraphSpacingLabel,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          '${settings.readerParagraphSpacing.round()} pt',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: settings.readerParagraphSpacing,
                      min: 0.0,
                      max: 24.0,
                      divisions: 12,
                      label: '${settings.readerParagraphSpacing.round()}',
                      onChanged: (value) {
                        controller.updateReaderSettings(
                          readerParagraphSpacing: value,
                        );
                      },
                    ),
                    // 7. Eye-care night dimming overlay
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.readerDimLabel,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          '${(settings.readerBrightnessDim * 100).round()}%',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: settings.readerBrightnessDim,
                      min: 0.0,
                      max: 0.6,
                      divisions: 12,
                      label: '${(settings.readerBrightnessDim * 100).round()}%',
                      onChanged: (value) {
                        controller.updateReaderSettings(
                          readerBrightnessDim: value,
                        );
                      },
                    ),
                    const Divider(height: 18),
                    // 8. Typography, Ambient Status Bar & Opt-in Auto-Read switches
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l10n.readerFirstLineIndentTitle,
                        style: theme.textTheme.bodyMedium,
                      ),
                      value: settings.readerFirstLineIndent,
                      onChanged: (value) => controller.updateReaderSettings(
                        readerFirstLineIndent: value,
                      ),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l10n.readerShowStatusBarTitle,
                        style: theme.textTheme.bodyMedium,
                      ),
                      value: settings.readerShowStatusBar,
                      onChanged: (value) => controller.updateReaderSettings(
                        readerShowStatusBar: value,
                      ),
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
                      onChanged: (value) {
                        if (!value) {
                          onDisableAutoRead?.call();
                        }
                        controller.updateReaderSettings(
                          readerAutoReadEnabled: value,
                        );
                      },
                    ),
                    if (settings.readerAutoReadEnabled) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              l10n.readerAutoReadSpeedLabel,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          Text(
                            '${settings.readerAutoReadSpeed.toStringAsFixed(1)}x',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: settings.readerAutoReadSpeed,
                        min: 0.5,
                        max: 3.0,
                        divisions: 10,
                        label:
                            '${settings.readerAutoReadSpeed.toStringAsFixed(1)}x',
                        onChanged: (value) {
                          controller.updateReaderSettings(
                            readerAutoReadSpeed: value,
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

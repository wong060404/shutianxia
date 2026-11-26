import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../app/widgets/editorial_art.dart';
import '../../domain/models/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/settings_controller.dart';

/// Modal bottom sheet adjusting reader theme, font family, font size, and line
/// height in real time, styled in ShuTianXia's Eastern stationery aesthetic.
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({super.key});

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

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: scheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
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
            const SizedBox(height: 18),
            Text(l10n.readerThemeLabel, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ReaderTheme>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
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
                    controller.updateReaderSettings(readerTheme: values.first);
                  }
                },
              ),
            ),
            const SizedBox(height: 16),
            Text(l10n.readerFontLabel, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ReaderFont>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(
                    value: ReaderFont.serif,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(l10n.readerFontSerif, maxLines: 1),
                    ),
                  ),
                  ButtonSegment(
                    value: ReaderFont.sans,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(l10n.readerFontSans, maxLines: 1),
                    ),
                  ),
                ],
                selected: {settings.readerFont},
                onSelectionChanged: (values) {
                  if (values.isNotEmpty) {
                    controller.updateReaderSettings(readerFont: values.first);
                  }
                },
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.readerFontSizeLabel,
                  style: theme.textTheme.titleSmall,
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.readerLineHeightLabel,
                  style: theme.textTheme.titleSmall,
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
                controller.updateReaderSettings(readerLineHeight: value);
              },
            ),
          ],
        ),
      ),
    );
  }
}

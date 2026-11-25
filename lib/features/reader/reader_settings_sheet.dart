import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/models/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/settings_controller.dart';

/// Modal bottom sheet adjusting reader theme, font family, font size, and line
/// height in real time.
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = context.select<SettingsController, AppSettings>(
      (controller) => controller.settings,
    );
    final controller = context.read<SettingsController>();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.readerSettingsTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            Text(l10n.readerThemeLabel),
            const SizedBox(height: 8),
            SegmentedButton<ReaderTheme>(
              segments: [
                ButtonSegment(
                  value: ReaderTheme.paper,
                  label: Text(l10n.readerThemePaper),
                ),
                ButtonSegment(
                  value: ReaderTheme.sepia,
                  label: Text(l10n.readerThemeSepia),
                ),
                ButtonSegment(
                  value: ReaderTheme.night,
                  label: Text(l10n.readerThemeNight),
                ),
              ],
              selected: {settings.readerTheme},
              onSelectionChanged: (values) {
                if (values.isNotEmpty) {
                  controller.updateReaderSettings(readerTheme: values.first);
                }
              },
            ),
            const SizedBox(height: 16),
            Text(l10n.readerFontLabel),
            const SizedBox(height: 8),
            SegmentedButton<ReaderFont>(
              segments: [
                ButtonSegment(
                  value: ReaderFont.serif,
                  label: Text(l10n.readerFontSerif),
                ),
                ButtonSegment(
                  value: ReaderFont.sans,
                  label: Text(l10n.readerFontSans),
                ),
              ],
              selected: {settings.readerFont},
              onSelectionChanged: (values) {
                if (values.isNotEmpty) {
                  controller.updateReaderSettings(readerFont: values.first);
                }
              },
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(l10n.readerFontSizeLabel),
                Text('${settings.readerFontSize.round()} pt'),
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
                Text(l10n.readerLineHeightLabel),
                Text(settings.readerLineHeight.toStringAsFixed(2)),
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

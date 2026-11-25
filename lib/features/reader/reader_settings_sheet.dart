import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/models/app_settings.dart';
import '../../state/settings_controller.dart';

/// Modal bottom sheet adjusting reader theme, font family, font size, and line
/// height in real time.
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({super.key});

  @override
  Widget build(BuildContext context) {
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
            Text('閱讀排版設定', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            const Text('閱讀背景'),
            const SizedBox(height: 8),
            SegmentedButton<ReaderTheme>(
              segments: const [
                ButtonSegment(value: ReaderTheme.paper, label: Text('紙張')),
                ButtonSegment(value: ReaderTheme.sepia, label: Text('護眼')),
                ButtonSegment(value: ReaderTheme.night, label: Text('夜間')),
              ],
              selected: {settings.readerTheme},
              onSelectionChanged: (values) {
                if (values.isNotEmpty) {
                  controller.updateReaderSettings(readerTheme: values.first);
                }
              },
            ),
            const SizedBox(height: 16),
            const Text('字體風格'),
            const SizedBox(height: 8),
            SegmentedButton<ReaderFont>(
              segments: const [
                ButtonSegment(value: ReaderFont.serif, label: Text('明體 / 襯線')),
                ButtonSegment(value: ReaderFont.sans, label: Text('黑體 / 無襯線')),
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
                const Text('字級大小'),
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
                const Text('行距倍數'),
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

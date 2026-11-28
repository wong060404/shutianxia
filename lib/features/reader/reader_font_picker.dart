import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../data/local/custom_font_store.dart';
import '../../domain/models/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../state/settings_controller.dart';

/// Shared responsive font picker for both [ReaderSettingsSheet] and
/// [ReadingSettingsScreen], displaying 7 curated Chinese reading fonts (each
/// previewed in its actual typeface) plus unlimited user-imported `.ttf`/`.otf`
/// custom font files.
class ReaderFontPicker extends StatefulWidget {
  const ReaderFontPicker({
    super.key,
    this.allowDeleteCustomFonts = false,
    this.showImportHint = false,
  });

  final bool allowDeleteCustomFonts;
  final bool showImportHint;

  @override
  State<ReaderFontPicker> createState() => _ReaderFontPickerState();
}

class _ReaderFontPickerState extends State<ReaderFontPicker> {
  bool _importing = false;

  Future<void> _handleImportFont() async {
    if (_importing) return;
    final l10n = AppLocalizations.of(context);
    final controller = context.read<SettingsController>();
    final messenger = ScaffoldMessenger.maybeOf(context);

    setState(() => _importing = true);
    try {
      final isIos = Theme.of(context).platform == TargetPlatform.iOS;
      final picked = await FilePicker.pickFile(
        type: isIos ? FileType.any : FileType.custom,
        allowedExtensions: isIos ? null : const ['ttf', 'otf', 'ttc'],
      );
      if (!mounted || picked == null) {
        return;
      }

      final builder = BytesBuilder(copy: false);
      var totalBytes = 0;
      await for (final chunk in picked.readAsByteStream()) {
        totalBytes += chunk.length;
        if (totalBytes > CustomFontStore.maxFontFileBytes) {
          if (mounted) {
            messenger?.showSnackBar(
              const SnackBar(content: Text('字體檔案過大（上限 40 MB）。')),
            );
          }
          return;
        }
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (!mounted || bytes.isEmpty) {
        return;
      }
      final imported = await controller.importCustomFont(
        fileName: picked.name,
        bytes: bytes,
      );
      if (!mounted) return;
      if (imported != null) {
        messenger?.showSnackBar(
          SnackBar(
            content: Text(l10n.readerFontImportedToast(imported.displayName)),
          ),
        );
      } else if (controller.error != null) {
        messenger?.showSnackBar(SnackBar(content: Text(controller.error!)));
      }
    } finally {
      if (mounted) {
        setState(() => _importing = false);
      }
    }
  }

  Future<void> _handleDeleteFont(CustomReaderFont font) async {
    final l10n = AppLocalizations.of(context);
    final controller = context.read<SettingsController>();
    final messenger = ScaffoldMessenger.maybeOf(context);
    await controller.deleteCustomFont(font.id);
    if (!mounted) return;
    messenger?.showSnackBar(
      SnackBar(content: Text(l10n.readerFontDeletedToast(font.displayName))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final fontState = context
        .select<
          SettingsController,
          ({
            ReaderFont builtIn,
            String? customFamily,
            List<CustomReaderFont> customFonts,
          })
        >(
          (c) => (
            builtIn: c.settings.readerFont,
            customFamily: c.settings.customFontFamily,
            customFonts: c.customFonts,
          ),
        );
    final controller = context.read<SettingsController>();

    final builtInEntries = <(ReaderFont, String)>[
      (ReaderFont.serif, l10n.readerFontSerif),
      (ReaderFont.sans, l10n.readerFontSans),
      (ReaderFont.kai, l10n.readerFontKai),
      (ReaderFont.rounded, l10n.readerFontRounded),
      (ReaderFont.fangsong, l10n.readerFontFangsong),
      (ReaderFont.heiti, l10n.readerFontHeiti),
      (ReaderFont.system, l10n.readerFontSystem),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final entry in builtInEntries)
              ChoiceChip(
                label: Text(
                  entry.$2,
                  style: readerFontPreviewStyleFor(entry.$1),
                ),
                selected:
                    fontState.customFamily == null &&
                    fontState.builtIn == entry.$1,
                onSelected: (_) =>
                    controller.updateReaderSettings(readerFont: entry.$1),
              ),
            for (final custom in fontState.customFonts)
              InputChip(
                label: Text(
                  custom.displayName,
                  style: readerFontPreviewStyleFor(
                    ReaderFont.system,
                    customFontFamily: custom.familyName,
                  ),
                ),
                selected: fontState.customFamily == custom.familyName,
                onSelected: (_) => controller.updateReaderSettings(
                  customFontFamily: custom.familyName,
                ),
                onDeleted: widget.allowDeleteCustomFonts
                    ? () => _handleDeleteFont(custom)
                    : null,
              ),
            ActionChip(
              avatar: _importing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.add_rounded, size: 17, color: scheme.primary),
              label: Text(l10n.readerFontImportButton),
              onPressed: _importing ? null : _handleImportFont,
            ),
          ],
        ),
        if (widget.showImportHint) ...[
          const SizedBox(height: 6),
          Text(
            l10n.readerFontImportHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

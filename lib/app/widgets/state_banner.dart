import 'package:material_ui/material_ui.dart';

import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';

/// Dismissible banner for surfacing errors or success status cleanly without
/// truncating long messages inside SnackBars.
class StateBanner extends StatelessWidget {
  const StateBanner({
    super.key,
    required this.message,
    this.isError = false,
    this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final bg = isError ? scheme.errorContainer : scheme.secondaryContainer;
    final fg = isError ? scheme.onErrorContainer : scheme.onSecondaryContainer;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            color: fg,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: fg)),
          ),
          if (onDismiss != null)
            IconButton(
              icon: Icon(Icons.close, color: fg, size: 18),
              tooltip: l10n.actionDismissNotice,
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}

/// Compact pill badge communicating the deterministic license class of a book.
class LicensePill extends StatelessWidget {
  const LicensePill({super.key, required this.license});

  final LicenseClass license;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (label, icon) = switch (license) {
      LicenseClass.publicDomain => (l10n.licensePublicDomain, Icons.public),
      LicenseClass.userOwned => (l10n.licenseUserOwned, Icons.folder_outlined),
      LicenseClass.officialSample => (
        l10n.licenseOfficialSample,
        Icons.menu_book_outlined,
      ),
      LicenseClass.metadataOnly => (
        l10n.licenseMetadataOnly,
        Icons.info_outline,
      ),
      LicenseClass.blocked => (l10n.licenseBlocked, Icons.block),
    };

    return Chip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }
}

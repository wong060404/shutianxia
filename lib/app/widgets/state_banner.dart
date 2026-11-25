import 'package:material_ui/material_ui.dart';

import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';
import '../design_tokens.dart';

/// Dismissible banner styled in ShuTianXia's warm stationery aesthetic.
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
        borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
        border: Border.all(color: fg.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            color: fg,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: fg, fontSize: 13, height: 1.4),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              icon: Icon(Icons.close, color: fg, size: 18),
              tooltip: l10n.actionDismissNotice,
              visualDensity: VisualDensity.compact,
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}

/// Compact pill badge communicating the deterministic license class of a book
/// using antique bronze (公版書) and celadon ink (自帶書籍).
class LicensePill extends StatelessWidget {
  const LicensePill({super.key, required this.license});

  final LicenseClass license;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (label, icon, bg, fg) = switch (license) {
      LicenseClass.publicDomain => (
        l10n.licensePublicDomain,
        Icons.public,
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      LicenseClass.userOwned => (
        l10n.licenseUserOwned,
        Icons.folder_outlined,
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      LicenseClass.officialSample => (
        l10n.licenseOfficialSample,
        Icons.menu_book_outlined,
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      LicenseClass.metadataOnly => (
        l10n.licenseMetadataOnly,
        Icons.info_outline,
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      LicenseClass.blocked => (
        l10n.licenseBlocked,
        Icons.block,
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

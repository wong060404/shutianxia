import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/book_cover.dart';
import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../data/parsers/text_file_parser.dart' show maxPlainTextImportBytes;
import '../../domain/models/catalog_book.dart';
import '../../domain/services/license_gate.dart';
import '../../l10n/app_localizations.dart';
import '../../state/library_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/search_controller.dart';
import '../book/book_detail_screen.dart';

/// Polished Discover & Local Import screen in ShuTianXia's cohesive visual style.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, this.onImported});

  final VoidCallback? onImported;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final TextEditingController _queryController = TextEditingController();
  static const LicenseGate _gate = LicenseGate();

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<bool> _confirmAttestation(String fileName) async {
    final l10n = AppLocalizations.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.attestationTitle),
          content: Text(l10n.attestationBody(fileName)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.attestationConfirm),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  Future<bool?> _askDuplicateAction(String existingTitle, String existingId) {
    final l10n = AppLocalizations.of(context);
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.duplicateTitle),
          content: Text(l10n.duplicateBody(existingTitle)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(null),
              child: Text(l10n.actionCancel),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.duplicateOpenExisting),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.duplicateImportCopy),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleCatalogImport(CatalogBook candidate) async {
    final library = context.read<LibraryController>();
    var outcome = await library.importCatalogBook(candidate);
    if (!mounted) return;

    if (outcome.isDuplicate) {
      final dup = outcome.duplicateOf!;
      final importCopy = await _askDuplicateAction(dup.title, dup.id);
      if (!mounted || importCopy == null) return;
      if (!importCopy) {
        await Navigator.of(context).push(
          FadeSlidePageRoute<void>(
            builder: (_) => BookDetailScreen(bookId: dup.id),
          ),
        );
        return;
      }
      outcome = await library.importCatalogBook(
        candidate,
        allowDuplicate: true,
      );
    }

    if (mounted && outcome.isSuccess) {
      widget.onImported?.call();
    }
  }

  Future<Uint8List?> _readBoundedFileBytes(
    PlatformFile picked,
    int maxBytes,
  ) async {
    final builder = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in picked.readAsByteStream()) {
      total += chunk.length;
      if (total > maxBytes) {
        return null;
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Future<void> _handlePickLocalFile() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['epub', 'txt', 'zip'],
    );
    if (!mounted || picked == null) {
      return;
    }

    // Enforce the 50 MB memory safety ceiling BEFORE loading file bytes.
    final knownLength = picked.lengthSync() ?? await picked.length();
    if (!mounted) {
      return;
    }
    if (knownLength != null && knownLength > maxPlainTextImportBytes) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.discoverFileTooLarge)));
      return;
    }

    final attested = await _confirmAttestation(picked.name);
    if (!mounted || !attested) {
      return;
    }

    final bytes = await _readBoundedFileBytes(picked, maxPlainTextImportBytes);
    if (!mounted) {
      return;
    }
    if (bytes == null) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.discoverFileTooLarge)));
      return;
    }

    final localePref = context.read<LocaleController>().preference;
    final preferTraditional = localePref != AppLocalePreference.zhHans;
    final library = context.read<LibraryController>();

    var outcome = await library.importLocalBytes(
      bytes: bytes,
      fileName: picked.name,
      attested: true,
      preferTraditional: preferTraditional,
    );
    if (!mounted) return;

    if (outcome.isDuplicate) {
      final dup = outcome.duplicateOf!;
      final importCopy = await _askDuplicateAction(dup.title, dup.id);
      if (!mounted || importCopy == null) return;
      if (!importCopy) {
        await Navigator.of(context).push(
          FadeSlidePageRoute<void>(
            builder: (_) => BookDetailScreen(bookId: dup.id),
          ),
        );
        return;
      }
      outcome = await library.importLocalBytes(
        bytes: bytes,
        fileName: picked.name,
        attested: true,
        preferTraditional: preferTraditional,
        allowDuplicate: true,
      );
    }

    if (mounted && outcome.isSuccess) {
      widget.onImported?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(
                icon: const Icon(Icons.public, size: 19),
                text: l10n.discoverTabCatalog,
              ),
              Tab(
                icon: const Icon(Icons.upload_file_outlined, size: 19),
                text: l10n.discoverTabLocal,
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildCatalogTab(context, l10n),
                _buildLocalImportTab(context, l10n),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogTab(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final search = context.watch<CatalogSearchController>();
    final isImporting = context.select<LibraryController, bool>(
      (c) => c.isImporting,
    );
    final libraryError = context.select<LibraryController, String?>(
      (c) => c.error,
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _queryController,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l10n.discoverSearchHint,
                    prefixIcon: const Icon(Icons.search, size: 20),
                  ),
                  onSubmitted: (value) {
                    context.read<CatalogSearchController>().search(value);
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: search.isSearching
                    ? null
                    : () => context.read<CatalogSearchController>().search(
                        _queryController.text,
                      ),
                child: Text(l10n.discoverSearchButton),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: Text(l10n.discoverFilterChinese),
                  selected: search.languageFilter == 'zh',
                  onSelected: (_) => context
                      .read<CatalogSearchController>()
                      .setLanguageFilter('zh'),
                ),
                ChoiceChip(
                  label: Text(l10n.discoverFilterAllLanguages),
                  selected: search.languageFilter == null,
                  onSelected: (_) => context
                      .read<CatalogSearchController>()
                      .setLanguageFilter(null),
                ),
              ],
            ),
          ),
        ),
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
          ),
          child: Text(
            l10n.discoverRegionDisclaimer,
            style: theme.textTheme.bodySmall,
          ),
        ),
        if (search.error != null)
          StateBanner(
            message: search.error!,
            isError: true,
            onDismiss: () =>
                context.read<CatalogSearchController>().clearError(),
          ),
        if (libraryError != null)
          StateBanner(
            message: libraryError,
            isError: true,
            onDismiss: () => context.read<LibraryController>().clearError(),
          ),
        if (search.isSearching || isImporting) const LinearProgressIndicator(),
        Expanded(
          child: search.results.isEmpty
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 48).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const BrandEmblem(size: 88),
                              const SizedBox(height: 16),
                              Text(
                                l10n.discoverEmptyPrompt,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  itemCount: search.results.length + (search.hasMore ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    if (index == search.results.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Center(
                          child: OutlinedButton(
                            onPressed: search.isLoadingMore
                                ? null
                                : () => context
                                      .read<CatalogSearchController>()
                                      .loadMore(),
                            child: Text(
                              search.isLoadingMore
                                  ? l10n.discoverLoadingMore
                                  : l10n.discoverLoadMore,
                            ),
                          ),
                        ),
                      );
                    }

                    final book = search.results[index];
                    final decision = _gate.evaluateCatalogBook(book);
                    final canDownload =
                        decision.canImportFullText &&
                        book.hasDownloadableFormat;

                    return StaggeredEntrance(
                      index: index,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              BookCover(
                                bookKey: book.sourceKey,
                                title: book.title,
                                width: 48,
                                height: 68,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      book.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${book.displayAuthor} · ${book.sourceName}'
                                      '${decision.canImportFullText ? '' : l10n.discoverUnverifiedSuffix}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.tonal(
                                onPressed: (!canDownload || isImporting)
                                    ? null
                                    : () => _handleCatalogImport(book),
                                child: Text(
                                  canDownload
                                      ? l10n.discoverImportAction
                                      : l10n.discoverRestrictedAction,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildLocalImportTab(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final isImporting = context.select<LibraryController, bool>(
      (c) => c.isImporting,
    );
    final error = context.select<LibraryController, String?>((c) => c.error);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null)
          StateBanner(
            message: error,
            isError: true,
            onDismiss: () => context.read<LibraryController>().clearError(),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const VermilionSealDot(size: 8),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.discoverLocalCardTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.discoverLocalCardBody,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: isImporting ? null : _handlePickLocalFile,
                    icon: const Icon(Icons.folder_open),
                    label: Text(
                      isImporting
                          ? l10n.discoverImporting
                          : l10n.discoverPickLocalFile,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

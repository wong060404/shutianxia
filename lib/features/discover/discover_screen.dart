import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../domain/models/catalog_book.dart';
import '../../domain/services/license_gate.dart';
import '../../l10n/app_localizations.dart';
import '../../state/library_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/search_controller.dart';
import '../book/book_detail_screen.dart';

/// Discover & Import screen supporting:
/// 1. Extensible public-domain catalog search (with copyright == false badge &
///    regional public-domain disclaimer).
/// 2. Local `.epub` / `.txt` / `.wbook.zip` import strictly gated behind user
///    rights attestation before parsing any full-text bytes.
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
          MaterialPageRoute<void>(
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

  Future<void> _handlePickLocalFile() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['epub', 'txt', 'zip'],
    );
    if (!mounted || picked == null) {
      return;
    }

    // Legal invariant: ask user attestation BEFORE reading/parsing full text.
    final attested = await _confirmAttestation(picked.name);
    if (!mounted || !attested) {
      return;
    }

    final bytes = await picked.readAsBytes();
    if (!mounted) {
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
          MaterialPageRoute<void>(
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
                icon: const Icon(Icons.public),
                text: l10n.discoverTabCatalog,
              ),
              Tab(
                icon: const Icon(Icons.upload_file_outlined),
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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _queryController,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l10n.discoverSearchHint,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (value) {
                    if (value.trim().isNotEmpty) {
                      context.read<CatalogSearchController>().search(value);
                    }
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
          child: Row(
            children: [
              ChoiceChip(
                label: Text(l10n.discoverFilterChinese),
                selected: search.languageFilter == 'zh',
                onSelected: (_) => context
                    .read<CatalogSearchController>()
                    .setLanguageFilter('zh'),
              ),
              const SizedBox(width: 8),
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text(
            l10n.discoverRegionDisclaimer,
            style: const TextStyle(fontSize: 12),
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
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(l10n.discoverEmptyPrompt),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: search.results.length + (search.hasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == search.results.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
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

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(book.title),
                        subtitle: Text(
                          '${book.displayAuthor} · ${book.sourceName}'
                          '${decision.canImportFullText ? '' : l10n.discoverUnverifiedSuffix}',
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: (!canDownload || isImporting)
                              ? null
                              : () => _handleCatalogImport(book),
                          child: Text(
                            canDownload
                                ? l10n.discoverImportAction
                                : l10n.discoverRestrictedAction,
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
    final isImporting = context.select<LibraryController, bool>(
      (c) => c.isImporting,
    );
    final error = context.select<LibraryController, String?>((c) => c.error);

    return ListView(
      padding: const EdgeInsets.all(20),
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
                Text(
                  l10n.discoverLocalCardTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(l10n.discoverLocalCardBody),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: isImporting ? null : _handlePickLocalFile,
                  icon: const Icon(Icons.folder_open),
                  label: Text(
                    isImporting
                        ? l10n.discoverImporting
                        : l10n.discoverPickLocalFile,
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

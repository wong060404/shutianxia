import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/art_assets.dart';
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
import '../../state/book_source_controller.dart';
import '../../state/library_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/reader_session_controller.dart';
import '../../state/search_controller.dart';
import '../../state/settings_controller.dart';
import '../book/book_detail_screen.dart';
import '../book_source/book_source_screen.dart';
import 'discover_book_preview_screen.dart';

/// Polished Book-Source-First, AI Discovery, Multi-Catalog & Local Import
/// screen in ShuTianXia's cohesive 「宣紙墨韻 · 現代東方書房」 visual style
/// (zero WebView).
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, this.onImported, this.onOpenSettings});

  final VoidCallback? onImported;
  final VoidCallback? onOpenSettings;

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

  bool _preferTraditional(BuildContext context) {
    final localePref = context.read<LocaleController>().preference;
    return localePref != AppLocalePreference.zhHans;
  }

  Future<void> _runSearch(String rawQuery) async {
    final search = context.read<CatalogSearchController>();
    final settings = context.read<SettingsController>();
    final preferTraditional = _preferTraditional(context);

    await search.searchWithAi(
      query: rawQuery,
      settingsController: settings,
      preferTraditional: preferTraditional,
    );
    if (!mounted) {
      return;
    }

    await _maybeHandleAiConsentPrompt(query: rawQuery, skipBookSources: false);
  }

  Future<void> _runOnlineFallback() async {
    final search = context.read<CatalogSearchController>();
    final settings = context.read<SettingsController>();
    final preferTraditional = _preferTraditional(context);

    await search.searchOnlineFallback(
      settingsController: settings,
      preferTraditional: preferTraditional,
    );
    if (!mounted) {
      return;
    }

    await _maybeHandleAiConsentPrompt(
      query: search.query,
      skipBookSources: true,
    );
  }

  Future<void> _maybeHandleAiConsentPrompt({
    required String query,
    required bool skipBookSources,
  }) async {
    final search = context.read<CatalogSearchController>();
    final settings = context.read<SettingsController>();
    final preferTraditional = _preferTraditional(context);
    final host = search.aiConsentRequiredHost;
    if (host == null) {
      return;
    }
    final approved = await _confirmAiSearchConsent(host);
    if (!mounted) {
      return;
    }
    if (approved) {
      await settings.grantAiConsentForHost(host);
      if (!mounted) {
        return;
      }
      await search.searchWithAi(
        query: query,
        settingsController: settings,
        preferTraditional: preferTraditional,
        skipBookSources: skipBookSources,
      );
    } else {
      search.clearAiConsentPrompt();
    }
  }

  Future<bool> _confirmAiSearchConsent(String host) async {
    final l10n = AppLocalizations.of(context);
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.aiSearchConsentTitle),
          content: SingleChildScrollView(
            child: Text(l10n.aiSearchConsentBody(host)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.aiConsentApprove),
            ),
          ],
        );
      },
    );
    return approved == true;
  }

  Future<bool> _confirmAttestation(String fileName) async {
    final l10n = AppLocalizations.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.attestationTitle),
          content: SingleChildScrollView(
            child: Text(l10n.attestationBody(fileName)),
          ),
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

  Future<bool> _confirmPublicWebAttestation(String url) async {
    final l10n = AppLocalizations.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.discoverWebAttestationTitle),
          content: SingleChildScrollView(
            child: Text(l10n.discoverWebAttestationBody(url)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.discoverWebAttestationConfirm),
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
    final preferTraditional = _preferTraditional(context);

    if (candidate.isBookSource) {
      final sourceController = context.read<BookSourceController>();
      final source = sourceController.findById(candidate.sourceUrl);
      if (source == null) {
        return;
      }
      final settings = context.read<SettingsController>();
      var outcome = await library.importBookSourceBook(
        candidate: candidate,
        source: source,
        preferTraditional: preferTraditional,
        settingsController: settings,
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
        outcome = await library.importBookSourceBook(
          candidate: candidate,
          source: source,
          preferTraditional: preferTraditional,
          settingsController: settings,
          allowDuplicate: true,
        );
      }

      if (mounted && outcome.isSuccess) {
        widget.onImported?.call();
      }
      return;
    }

    if (candidate.isWebDiscovery) {
      final url = candidate.webUrl ?? candidate.sourceUrl;
      final attested = await _confirmPublicWebAttestation(url);
      if (!mounted || !attested) {
        return;
      }
      final settings = context.read<SettingsController>();
      var outcome = await library.importPublicWebBook(
        candidate: candidate,
        attested: true,
        preferTraditional: preferTraditional,
        settingsController: settings,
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
        outcome = await library.importPublicWebBook(
          candidate: candidate,
          attested: true,
          preferTraditional: preferTraditional,
          settingsController: settings,
          allowDuplicate: true,
        );
      }

      if (mounted && outcome.isSuccess) {
        widget.onImported?.call();
      }
      return;
    }

    var outcome = await library.importCatalogBook(
      candidate,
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
      outcome = await library.importCatalogBook(
        candidate,
        allowDuplicate: true,
        preferTraditional: preferTraditional,
      );
    }

    if (mounted && outcome.isSuccess) {
      widget.onImported?.call();
    }
  }

  static bool _isSupportedLocalBookFile(String fileName) {
    final lower = fileName.toLowerCase().trim();
    return lower.endsWith('.epub') ||
        lower.endsWith('.txt') ||
        lower.endsWith('.wbook.zip') ||
        lower.endsWith('.zip');
  }

  Future<void> _handlePickLocalFile() async {
    final l10n = AppLocalizations.of(context);
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;

    final PlatformFile? picked;
    try {
      // On iOS, third-party downloads (WeChat/QQ/Safari/cloud drives) often
      // save .epub/.txt/.wbook.zip with generic `public.data` UTIs, which
      // causes UIDocumentPickerViewController with custom UTType filters to
      // gray them out. Allow picking any file on iOS and validate the
      // extension immediately before reading any bytes.
      picked = await FilePicker.pickFile(
        type: isIos ? FileType.any : FileType.custom,
        allowedExtensions: isIos ? null : const ['epub', 'txt', 'zip'],
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.discoverLocalReadFailed)));
      }
      return;
    }

    if (!mounted || picked == null) {
      return;
    }

    if (!_isSupportedLocalBookFile(picked.name)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.discoverUnsupportedFileType)));
      return;
    }

    // Enforce the 200 MB memory safety ceiling BEFORE loading file bytes.
    int? knownLength;
    try {
      knownLength = picked.lengthSync() ?? await picked.length();
    } catch (_) {
      knownLength = null;
    }
    if (!mounted) {
      return;
    }
    if (knownLength != null && knownLength > maxPlainTextImportBytes) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.discoverFileTooLarge)));
      return;
    }

    final attested = await _confirmAttestation(picked.name);
    if (!mounted || !attested) {
      return;
    }

    final preferTraditional = _preferTraditional(context);
    final library = context.read<LibraryController>();
    final reader = context.read<ReaderSessionController>();

    var outcome = await library.importLocalByteStream(
      byteStream: picked.readAsByteStream(),
      fileName: picked.name,
      knownLength: knownLength,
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
      outcome = await library.importLocalByteStream(
        byteStream: picked.readAsByteStream(),
        fileName: picked.name,
        knownLength: knownLength,
        attested: true,
        preferTraditional: preferTraditional,
        allowDuplicate: true,
      );
    }

    if (mounted && outcome.isSuccess) {
      // Ensure the imported book is hydrated in ReaderSessionController before
      // switching to the bookshelf so tapping it opens instantaneously.
      await reader.openBookById(outcome.importedBook!.id);
      if (mounted) {
        widget.onImported?.call();
      }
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
                icon: const Icon(Icons.auto_awesome_outlined, size: 19),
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
                _buildDiscoveryTab(context, l10n),
                _buildLocalImportTab(context, l10n),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiscoveryTab(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final search = context.watch<CatalogSearchController>();
    final settings = context.watch<SettingsController>();
    final bookSources = context.watch<BookSourceController>();
    final isImporting = context.select<LibraryController, bool>(
      (c) => c.isImporting,
    );
    final importProgressLabel = context.select<LibraryController, String?>(
      (c) => c.importProgressLabel,
    );
    final importProgress = context.select<LibraryController, double?>(
      (c) => c.importProgress,
    );
    final libraryError = context.select<LibraryController, String?>(
      (c) => c.error,
    );

    final aiReady = settings.aiReady;
    final hasKeyButDisabled = settings.hasApiKeyButDisabled;
    final visibleResults = search.filteredResults;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _queryController,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: l10n.discoverSearchHint,
                      prefixIcon: Icon(
                        aiReady ? Icons.auto_awesome : Icons.search,
                        size: 20,
                      ),
                    ),
                    onSubmitted: _runSearch,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: search.isSearching
                      ? null
                      : () => _runSearch(_queryController.text),
                  child: Text(l10n.discoverSearchButton),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.menu_book_outlined, size: 16),
                  label: Text(
                    l10n.discoverBookSourcesChip(
                      bookSources.enabledExecutableCount,
                      bookSources.totalCount,
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      FadeSlidePageRoute<void>(
                        builder: (_) => const BookSourceScreen(),
                      ),
                    );
                  },
                ),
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
                if (search.results.isNotEmpty) ...[
                  ChoiceChip(
                    label: Text(l10n.discoverSourceAll),
                    selected: search.sourceFilter == null,
                    onSelected: (_) => context
                        .read<CatalogSearchController>()
                        .setSourceFilter(null),
                  ),
                  if (search.results.any((b) => b.isBookSource))
                    ChoiceChip(
                      label: Text(l10n.discoverSourceBookSource),
                      selected: search.sourceFilter == 'book_source',
                      onSelected: (_) => context
                          .read<CatalogSearchController>()
                          .setSourceFilter('book_source'),
                    ),
                  if (search.results.any((b) => b.catalogId == 'wikisource'))
                    ChoiceChip(
                      label: Text(l10n.discoverSourceWikisource),
                      selected: search.sourceFilter == 'wikisource',
                      onSelected: (_) => context
                          .read<CatalogSearchController>()
                          .setSourceFilter('wikisource'),
                    ),
                  if (search.results.any(
                    (b) =>
                        b.catalogId == 'internet_archive' ||
                        b.catalogId == 'gutenberg',
                  ))
                    ChoiceChip(
                      label: Text(l10n.discoverSourceArchive),
                      selected: search.sourceFilter == 'archive_group',
                      onSelected: (_) => context
                          .read<CatalogSearchController>()
                          .setSourceFilter('archive_group'),
                    ),
                  if (search.results.any((b) => b.isWebDiscovery))
                    ChoiceChip(
                      label: Text(l10n.discoverSourceWeb),
                      selected: search.sourceFilter == 'web_discovery',
                      onSelected: (_) => context
                          .read<CatalogSearchController>()
                          .setSourceFilter('web_discovery'),
                    ),
                ],
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: hasKeyButDisabled
                  ? scheme.errorContainer
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: VermilionSealDot(size: aiReady ? 7 : 5),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        search.aiSummaryHint ??
                            (aiReady
                                ? l10n.discoverAiSearchActiveHint
                                : (hasKeyButDisabled
                                      ? l10n.discoverAiDisabledBanner
                                      : l10n.discoverAiSearchSetupHint)),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: hasKeyButDisabled
                              ? scheme.onErrorContainer
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                if (search.searchStage == SearchSourceStage.bookSource &&
                    search.query.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: search.isSearching
                            ? null
                            : _runOnlineFallback,
                        icon: const Icon(Icons.public, size: 16),
                        label: Text(l10n.discoverFallbackOnlineButton),
                      ),
                    ],
                  ),
                ],
                if (!aiReady && widget.onOpenSettings != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: widget.onOpenSettings,
                      icon: const Icon(Icons.tune, size: 16),
                      label: Text(l10n.discoverGoSettingsButton),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  l10n.discoverRegionDisclaimer,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: hasKeyButDisabled
                        ? scheme.onErrorContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (search.error != null)
          SliverToBoxAdapter(
            child: StateBanner(
              message: search.error!,
              isError: true,
              onDismiss: () =>
                  context.read<CatalogSearchController>().clearError(),
            ),
          ),
        if (search.error == null && search.partialWarning != null)
          SliverToBoxAdapter(
            child: StateBanner(
              message: search.partialWarning!,
              isError: false,
              onDismiss: () =>
                  context.read<CatalogSearchController>().clearError(),
            ),
          ),
        if (libraryError != null)
          SliverToBoxAdapter(
            child: StateBanner(
              message: libraryError,
              isError: true,
              onDismiss: () => context.read<LibraryController>().clearError(),
            ),
          ),
        if (search.isSearching || isImporting)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: isImporting ? importProgress : null,
                  ),
                  if (isImporting && importProgressLabel != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      importProgressLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ] else if (search.isSearching &&
                      search.searchStatusLabel != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      search.searchStatusLabel!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (visibleResults.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const EditorialIllustration(
                      assetPath: ArtAssets.emptyDiscover,
                      maxWidth: 210,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.discoverEmptyPrompt,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    Text(
                      l10n.discoverQuickPicksTitle,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final title in [
                          l10n.discoverQuickPick1,
                          l10n.discoverQuickPick2,
                          l10n.discoverQuickPick3,
                          l10n.discoverQuickPick4,
                          l10n.discoverQuickPick5,
                        ])
                          ActionChip(
                            label: Text(title),
                            onPressed: search.isSearching
                                ? null
                                : () {
                                    _queryController.text = title;
                                    _runSearch(title);
                                  },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            sliver: SliverList.separated(
              itemCount: visibleResults.length + (search.hasMore ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                if (index == visibleResults.length) {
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

                final book = visibleResults[index];
                return _buildResultCard(
                  context: context,
                  l10n: l10n,
                  book: book,
                  index: index,
                  isImporting: isImporting,
                );
              },
            ),
          ),
      ],
    );
  }

  Future<void> _openCandidatePreview(CatalogBook book) async {
    await Navigator.of(context).push(
      FadeSlidePageRoute<void>(
        builder: (_) => DiscoverBookPreviewScreen(
          candidate: book,
          onImported: widget.onImported,
        ),
      ),
    );
  }

  Widget _buildResultCard({
    required BuildContext context,
    required AppLocalizations l10n,
    required CatalogBook book,
    required int index,
    required bool isImporting,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isBookSource = book.isBookSource;
    final isWeb = book.isWebDiscovery;
    final decision = (isWeb || isBookSource)
        ? null
        : _gate.evaluateCatalogBook(book);
    final canDownload = (isWeb || isBookSource)
        ? book.hasDownloadableFormat
        : (decision!.canImportFullText && book.hasDownloadableFormat);

    final actionLabel = !canDownload
        ? l10n.discoverRestrictedAction
        : (isBookSource
              ? l10n.discoverImportBookSourceAction
              : (isWeb
                    ? l10n.discoverImportWebAction
                    : l10n.discoverImportAction));

    return StaggeredEntrance(
      index: index,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openCandidatePreview(book),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              book.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${book.displayAuthor} · ${book.sourceName}'
                        '${(!isWeb && !isBookSource && !decision!.canImportFullText) ? l10n.discoverUnverifiedSuffix : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (book.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          book.description.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (isBookSource)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(
                                  DesignTokens.radiusPill,
                                ),
                              ),
                              child: Text(
                                l10n.discoverBookSourceBadge,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                          if (book.discoveredByAi)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(
                                  DesignTokens.radiusPill,
                                ),
                              ),
                              child: Text(
                                l10n.discoverAiBadge,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          OutlinedButton.icon(
                            onPressed: () => _openCandidatePreview(book),
                            icon: const Icon(Icons.list_alt_outlined, size: 16),
                            label: Text(l10n.discoverPreviewViewDetailAction),
                          ),
                          FilledButton.tonal(
                            onPressed: (!canDownload || isImporting)
                                ? null
                                : () => _handleCatalogImport(book),
                            child: Text(actionLabel),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLocalImportTab(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isImporting = context.select<LibraryController, bool>(
      (c) => c.isImporting,
    );
    final importProgress = context.select<LibraryController, double?>(
      (c) => c.importProgress,
    );
    final importProgressLabel = context.select<LibraryController, String?>(
      (c) => c.importProgressLabel,
    );
    final status = context.select<LibraryController, String?>(
      (c) => c.statusMessage,
    );
    final error = context.select<LibraryController, String?>((c) => c.error);
    final percentText = importProgress == null
        ? null
        : '${(importProgress * 100).round().clamp(0, 100)}%';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null)
          StateBanner(
            message: error,
            isError: true,
            onDismiss: () => context.read<LibraryController>().clearError(),
          ),
        if (!isImporting && status != null)
          StateBanner(
            message: status,
            onDismiss: () => context.read<LibraryController>().clearStatus(),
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
                if (isImporting) ...[
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(
                        DesignTokens.radiusButton,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                importProgressLabel ?? l10n.discoverImporting,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (percentText != null) ...[
                              const SizedBox(width: 8),
                              Text(
                                percentText,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            DesignTokens.radiusPill,
                          ),
                          child: LinearProgressIndicator(
                            value: importProgress,
                            minHeight: 7,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.discoverImportWaitNotice,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: isImporting ? null : _handlePickLocalFile,
                    icon: const Icon(Icons.folder_open),
                    label: Text(
                      isImporting
                          ? (percentText != null
                                ? '${l10n.discoverImporting} $percentText'
                                : l10n.discoverImporting)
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

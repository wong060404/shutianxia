import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/book_cover.dart';
import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../data/booksource/book_source_client.dart';
import '../../data/local/library_store.dart';
import '../../data/remote/web_book_extractor.dart';
import '../../domain/models/catalog_book.dart';
import '../../domain/models/catalog_book_preview.dart';
import '../../domain/services/catalog_client.dart';
import '../../domain/services/license_gate.dart';
import '../../l10n/app_localizations.dart';
import '../../state/book_source_controller.dart';
import '../../state/library_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import '../book/book_detail_screen.dart';
import '../reader/reader_screen.dart';

/// Pre-import book detail and full searchable chapter directory preview screen
/// so readers can inspect every chapter title and full metadata before
/// downloading and importing a search result.
class DiscoverBookPreviewScreen extends StatefulWidget {
  const DiscoverBookPreviewScreen({
    super.key,
    required this.candidate,
    this.onImported,
  });

  final CatalogBook candidate;
  final VoidCallback? onImported;

  @override
  State<DiscoverBookPreviewScreen> createState() =>
      _DiscoverBookPreviewScreenState();
}

class _DiscoverBookPreviewScreenState extends State<DiscoverBookPreviewScreen> {
  static const LicenseGate _gate = LicenseGate();

  final TextEditingController _chapterSearchController =
      TextEditingController();

  CatalogBookPreview? _preview;
  bool _isLoadingPreview = true;
  String? _previewError;
  bool _reverseChapters = false;
  String _chapterQuery = '';
  String? _importedBookId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadPreview();
      }
    });
  }

  @override
  void dispose() {
    _chapterSearchController.dispose();
    super.dispose();
  }

  bool _preferTraditional(BuildContext context) {
    final localePref = context.read<LocaleController>().preference;
    return localePref != AppLocalePreference.zhHans;
  }

  Future<void> _loadPreview() async {
    setState(() {
      _isLoadingPreview = true;
      _previewError = null;
    });

    final library = context.read<LibraryController>();
    final preferTraditional = _preferTraditional(context);
    final source = widget.candidate.isBookSource
        ? context.read<BookSourceController>().findById(
            widget.candidate.sourceUrl,
          )
        : null;

    try {
      final fetched = await library.fetchCandidatePreview(
        candidate: widget.candidate,
        bookSource: source,
        preferTraditional: preferTraditional,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _preview = fetched;
        _isLoadingPreview = false;
      });
    } on BookSourceException catch (err) {
      if (!mounted) return;
      setState(() {
        _previewError = err.message;
        _isLoadingPreview = false;
      });
    } on WebAccessRestrictedException catch (err) {
      if (!mounted) return;
      setState(() {
        _previewError = err.message;
        _isLoadingPreview = false;
      });
    } on WebBookExtractionException catch (err) {
      if (!mounted) return;
      setState(() {
        _previewError = err.message;
        _isLoadingPreview = false;
      });
    } on CatalogException catch (err) {
      if (!mounted) return;
      setState(() {
        _previewError = err.message;
        _isLoadingPreview = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _previewError = preferTraditional
            ? '暫時無法載入詳細資訊與章節目錄，您仍可重試或改選其他搜尋結果。'
            : '暂时无法加载详细信息与章节目录，您仍可重试或改选其他搜索结果。';
        _isLoadingPreview = false;
      });
    }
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

  Future<bool?> _askDuplicateAction(String existingTitle) {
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

  Future<void> _openBookReader(String bookId) async {
    final reader = context.read<ReaderSessionController>();
    await reader.openBookById(bookId);
    if (!mounted) return;
    await Navigator.of(context).push(
      FadeSlidePageRoute<void>(builder: (_) => ReaderScreen(bookId: bookId)),
    );
  }

  Future<void> _openBookDetail(String bookId) async {
    await Navigator.of(context).push(
      FadeSlidePageRoute<void>(
        builder: (_) => BookDetailScreen(bookId: bookId),
      ),
    );
  }

  Future<void> _handleImport({bool allowDuplicate = false}) async {
    final candidate = widget.candidate;
    final library = context.read<LibraryController>();
    final reader = context.read<ReaderSessionController>();
    final preferTraditional = _preferTraditional(context);

    BookImportOutcome outcome;

    if (candidate.isBookSource) {
      final source = context.read<BookSourceController>().findById(
        candidate.sourceUrl,
      );
      if (source == null) {
        return;
      }
      final settings = context.read<SettingsController>();
      outcome = await library.importBookSourceBook(
        candidate: candidate,
        source: source,
        preferTraditional: preferTraditional,
        settingsController: settings,
        allowDuplicate: allowDuplicate,
      );
      if (!mounted) return;
      if (outcome.isDuplicate) {
        final dup = outcome.duplicateOf!;
        final importCopy = await _askDuplicateAction(dup.title);
        if (!mounted || importCopy == null) return;
        if (!importCopy) {
          await _openBookDetail(dup.id);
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
    } else if (candidate.isWebDiscovery) {
      final url = candidate.webUrl ?? candidate.sourceUrl;
      final attested = await _confirmPublicWebAttestation(url);
      if (!mounted || !attested) {
        return;
      }
      final settings = context.read<SettingsController>();
      outcome = await library.importPublicWebBook(
        candidate: candidate,
        attested: true,
        preferTraditional: preferTraditional,
        settingsController: settings,
        allowDuplicate: allowDuplicate,
      );
      if (!mounted) return;
      if (outcome.isDuplicate) {
        final dup = outcome.duplicateOf!;
        final importCopy = await _askDuplicateAction(dup.title);
        if (!mounted || importCopy == null) return;
        if (!importCopy) {
          await _openBookDetail(dup.id);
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
    } else {
      outcome = await library.importCatalogBook(
        candidate,
        allowDuplicate: allowDuplicate,
        preferTraditional: preferTraditional,
      );
      if (!mounted) return;
      if (outcome.isDuplicate) {
        final dup = outcome.duplicateOf!;
        final importCopy = await _askDuplicateAction(dup.title);
        if (!mounted || importCopy == null) return;
        if (!importCopy) {
          await _openBookDetail(dup.id);
          return;
        }
        outcome = await library.importCatalogBook(
          candidate,
          allowDuplicate: true,
          preferTraditional: preferTraditional,
        );
      }
    }

    if (!mounted) return;
    if (outcome.isSuccess) {
      final bookId = outcome.importedBook!.id;
      await reader.openBookById(bookId);
      if (!mounted) return;
      setState(() {
        _importedBookId = bookId;
      });
      widget.onImported?.call();
    }
  }

  List<({int number, PreviewChapterItem item})> _filteredChapters(
    List<PreviewChapterItem> chapters,
  ) {
    final indexed = <({int number, PreviewChapterItem item})>[
      for (var i = 0; i < chapters.length; i++)
        (number: i + 1, item: chapters[i]),
    ];
    final ordered = _reverseChapters ? indexed.reversed.toList() : indexed;
    final query = _chapterQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return ordered;
    }
    return ordered.where((entry) {
      return entry.item.title.toLowerCase().contains(query) ||
          '${entry.number}'.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final candidate = widget.candidate;

    final library = context.watch<LibraryController>();
    final existingSummary =
        (_importedBookId != null
            ? library.summaryById(_importedBookId!)
            : null) ??
        LibraryStore.findDuplicate(
          library.books,
          sourceKey: candidate.sourceKey,
        );

    final preview = _preview;
    final displayTitle = (preview?.title.trim().isNotEmpty ?? false)
        ? preview!.title.trim()
        : candidate.title;
    final displayAuthor = (preview?.author.trim().isNotEmpty ?? false)
        ? preview!.author.trim()
        : candidate.displayAuthor;
    final displaySourceName = (preview?.sourceName.trim().isNotEmpty ?? false)
        ? preview!.sourceName.trim()
        : candidate.sourceName;
    final displayDescription = (preview?.description.trim().isNotEmpty ?? false)
        ? preview!.description.trim()
        : candidate.description.trim();
    final displaySourceUrl = (preview?.sourceUrl.trim().isNotEmpty ?? false)
        ? preview!.sourceUrl.trim()
        : (candidate.webUrl ?? candidate.sourceUrl);
    final displayLanguages = (preview?.languages.isNotEmpty ?? false)
        ? preview!.languages
        : candidate.languages;
    final chapters = preview?.chapters ?? const <PreviewChapterItem>[];
    final filteredChapters = _filteredChapters(chapters);

    final isBookSource = candidate.isBookSource;
    final isWeb = candidate.isWebDiscovery;
    final decision = (isWeb || isBookSource)
        ? null
        : _gate.evaluateCatalogBook(candidate);
    final canDownload = (isWeb || isBookSource)
        ? candidate.hasDownloadableFormat
        : (decision!.canImportFullText && candidate.hasDownloadableFormat);

    final percentText = library.importProgress == null
        ? null
        : '${(library.importProgress! * 100).round().clamp(0, 100)}%';

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.discoverPreviewScreenTitle),
        actions: [
          IconButton(
            tooltip: l10n.discoverPreviewRetry,
            onPressed: _isLoadingPreview ? null : _loadPreview,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          if (library.error != null)
            SliverToBoxAdapter(
              child: StateBanner(
                message: library.error!,
                isError: true,
                onDismiss: () => context.read<LibraryController>().clearError(),
              ),
            ),
          if (!library.isImporting && library.statusMessage != null)
            SliverToBoxAdapter(
              child: StateBanner(
                message: library.statusMessage!,
                onDismiss: () =>
                    context.read<LibraryController>().clearStatus(),
              ),
            ),
          // 1. Hero Book Header & Actions Card
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BookCover(
                            bookKey: candidate.sourceKey,
                            title: displayTitle,
                            width: 72,
                            height: 102,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayTitle,
                                  style: theme.textTheme.titleLarge,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  displayAuthor,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    _BadgePill(
                                      label: displaySourceName,
                                      background: isBookSource
                                          ? scheme.primaryContainer
                                          : scheme.surfaceContainerHighest,
                                      foreground: isBookSource
                                          ? scheme.onPrimaryContainer
                                          : scheme.onSurface,
                                    ),
                                    if (candidate.discoveredByAi)
                                      _BadgePill(
                                        label: l10n.discoverAiBadge,
                                        background: scheme.secondaryContainer,
                                        foreground: scheme.onSecondaryContainer,
                                      ),
                                    if (existingSummary != null)
                                      _BadgePill(
                                        label: l10n
                                            .discoverPreviewAlreadyInLibrary,
                                        background: scheme.tertiaryContainer,
                                        foreground: scheme.onTertiaryContainer,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (library.isImporting) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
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
                                      library.importProgressLabel ??
                                          l10n.discoverImporting,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: scheme.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  if (percentText != null) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      percentText,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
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
                                  value: library.importProgress,
                                  minHeight: 7,
                                ),
                              ),
                              const SizedBox(height: 6),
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
                      const SizedBox(height: 16),
                      if (existingSummary != null)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: library.isImporting
                                  ? null
                                  : () => _openBookReader(existingSummary.id),
                              icon: const Icon(Icons.menu_book_outlined),
                              label: Text(l10n.discoverPreviewOpenReaderButton),
                            ),
                            OutlinedButton(
                              onPressed: library.isImporting
                                  ? null
                                  : () => _openBookDetail(existingSummary.id),
                              child: Text(l10n.discoverPreviewOpenDetailButton),
                            ),
                            if (canDownload)
                              TextButton(
                                onPressed: library.isImporting
                                    ? null
                                    : () => _handleImport(allowDuplicate: true),
                                child: Text(
                                  l10n.discoverPreviewImportCopyButton,
                                ),
                              ),
                          ],
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: (!canDownload || library.isImporting)
                                ? null
                                : () => _handleImport(),
                            icon: const Icon(Icons.download_outlined),
                            label: Text(
                              !canDownload
                                  ? l10n.discoverRestrictedAction
                                  : (library.isImporting
                                        ? (percentText != null
                                              ? '${l10n.discoverImporting} $percentText'
                                              : l10n.discoverImporting)
                                        : l10n.discoverPreviewImportButton),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 2. Book Detailed Metadata & Synopsis Card
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const VermilionSealDot(size: 7),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.discoverPreviewSynopsisTitle,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        displayDescription.isNotEmpty
                            ? displayDescription
                            : l10n.discoverPreviewNoSynopsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: displayDescription.isNotEmpty
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Divider(color: scheme.outlineVariant, height: 1),
                      const SizedBox(height: 12),
                      Text(
                        l10n.discoverPreviewMetaSectionTitle,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      _MetaRow(
                        label: l10n.discoverPreviewMetaSource,
                        value: displaySourceName,
                      ),
                      if (preview != null && preview.kind.trim().isNotEmpty)
                        _MetaRow(
                          label: l10n.discoverPreviewMetaCategory,
                          value: preview.kind.trim(),
                        ),
                      if (preview != null &&
                          preview.wordCount.trim().isNotEmpty)
                        _MetaRow(
                          label: l10n.discoverPreviewMetaWordCount,
                          value: preview.wordCount.trim(),
                        ),
                      if (preview != null &&
                          preview.lastChapter.trim().isNotEmpty)
                        _MetaRow(
                          label: l10n.discoverPreviewMetaLatest,
                          value: preview.lastChapter.trim(),
                        ),
                      if (preview != null &&
                          preview.formatsSummary.trim().isNotEmpty)
                        _MetaRow(
                          label: l10n.discoverPreviewMetaFormat,
                          value: preview.formatsSummary.trim(),
                        ),
                      if (displayLanguages.isNotEmpty)
                        _MetaRow(
                          label: l10n.discoverPreviewMetaLanguage,
                          value: displayLanguages.join(' · '),
                        ),
                      if (displaySourceUrl.trim().isNotEmpty)
                        _MetaRow(
                          label: l10n.discoverPreviewMetaUrl,
                          value: displaySourceUrl.trim(),
                          isUrl: true,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 3. Chapter Directory Header & Controls
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const VermilionSealDot(size: 8),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              l10n.discoverPreviewChaptersTitle(
                                chapters.length,
                              ),
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      if (chapters.length > 1)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () {
                            setState(() {
                              _reverseChapters = !_reverseChapters;
                            });
                          },
                          icon: Icon(
                            _reverseChapters
                                ? Icons.arrow_upward
                                : Icons.arrow_downward,
                            size: 16,
                          ),
                          label: Text(
                            _reverseChapters
                                ? l10n.discoverPreviewOrderDesc
                                : l10n.discoverPreviewOrderAsc,
                          ),
                        ),
                    ],
                  ),
                  if (chapters.length > 5) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _chapterSearchController,
                      decoration: InputDecoration(
                        hintText: l10n.discoverPreviewChapterSearchHint,
                        prefixIcon: const Icon(Icons.search, size: 19),
                        suffixIcon: _chapterQuery.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _chapterSearchController.clear();
                                  setState(() {
                                    _chapterQuery = '';
                                  });
                                },
                                icon: const Icon(Icons.close, size: 18),
                              ),
                        isDense: true,
                      ),
                      onChanged: (value) {
                        setState(() {
                          _chapterQuery = value;
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 4. Chapter Directory Body (Loading / Error / Note / Virtualized List)
          if (_isLoadingPreview)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const LinearProgressIndicator(),
                        const SizedBox(height: 12),
                        Text(
                          l10n.discoverPreviewLoading,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else if (_previewError != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StateBanner(message: _previewError!, isError: true),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: OutlinedButton.icon(
                        onPressed: _loadPreview,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(l10n.discoverPreviewRetry),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (chapters.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      (preview?.note?.trim().isNotEmpty ?? false)
                          ? preview!.note!.trim()
                          : l10n.discoverPreviewNoChaptersHint,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.55,
                      ),
                    ),
                  ),
                ),
              ),
            )
          else if (filteredChapters.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                child: Center(
                  child: Text(
                    l10n.discoverPreviewChapterSearchNoMatches,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 32),
              sliver: SliverList.separated(
                itemCount: filteredChapters.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: scheme.outlineVariant),
                itemBuilder: (context, index) {
                  final entry = filteredChapters[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 11,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 36),
                          child: Text(
                            '${entry.number}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.item.title,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: foreground),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.label,
    required this.value,
    this.isUrl = false,
  });

  final String label;
  final String value;
  final bool isUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 68),
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isUrl ? scheme.primary : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/art_assets.dart';
import '../../app/design_tokens.dart';
import '../../app/widgets/book_cover.dart';
import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/state_banner.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/book.dart';
import '../../domain/models/reading_stats.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/library_controller.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import '../book/book_detail_screen.dart';
import '../reader/reader_screen.dart';

/// Flagship bookshelf showcasing:
/// - Offline daily reading time & streak summary capsule
/// - Top "Continue Reading" hero card with estimated remaining reading minutes
/// - Instant bookshelf search, sort selector, and List / Cover-Grid toggle
/// - Tactile hardcover [BookCover] cards with Hero transitions & long-press quick menu
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, this.onGoDiscover});

  final VoidCallback? onGoDiscover;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _blockIfImporting() {
    if (!context.read<LibraryController>().isImporting) {
      return false;
    }
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.libraryImportingWaitToast)));
    return true;
  }

  Future<void> _openDirectReader(BookSummary summary) async {
    if (_blockIfImporting()) {
      return;
    }
    final reader = context.read<ReaderSessionController>();
    final progress = context.read<LibraryController>().progressFor(summary.id);
    final loaded = await reader.openBookById(summary.id);
    if (!mounted || loaded == null) {
      return;
    }
    await Navigator.of(context).push(
      FadeSlidePageRoute<void>(
        builder: (_) => ReaderScreen(
          bookId: summary.id,
          initialChapterIndex: progress?.chapterIndex ?? 0,
          initialCharOffset: progress?.charOffset ?? 0,
        ),
      ),
    );
  }

  void _openBookDetail(BookSummary summary) {
    if (_blockIfImporting()) {
      return;
    }
    Navigator.of(context).push(
      FadeSlidePageRoute<void>(
        builder: (_) => BookDetailScreen(bookId: summary.id),
      ),
    );
  }

  Future<void> _confirmAndDelete(BookSummary summary) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.deleteDialogTitle),
          content: Text(l10n.deleteDialogBody(summary.title)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.actionConfirmDelete),
            ),
          ],
        );
      },
    );
    if (!mounted || confirmed != true) return;

    final reader = context.read<ReaderSessionController>();
    final library = context.read<LibraryController>();
    final audio = context.read<AudioPlayerController>();
    if (reader.openBook?.id == summary.id) {
      await reader.closeBook();
    }
    await reader.deleteAnnotationsForBook(summary.id);
    audio.clearPreviewForBook(summary.id);
    await library.deleteBook(summary.id);
  }

  void _showQuickActions(BookSummary summary) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.chrome_reader_mode_outlined),
                title: Text(l10n.libraryContinueReadingButton),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _openDirectReader(summary);
                },
              ),
              ListTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(l10n.libraryQuickDetails),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _openBookDetail(summary);
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.delete_outline, color: scheme.error),
                title: Text(
                  l10n.bookDetailDeleteBook,
                  style: TextStyle(color: scheme.error),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _confirmAndDelete(summary);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  int _estimatedRemainingMinutes(BookSummary summary) {
    final remainingWords = (summary.wordCount * (1.0 - summary.progress))
        .round()
        .clamp(0, summary.wordCount);
    if (remainingWords <= 0) {
      return 0;
    }
    // Comfortable Chinese reading speed ~400 chars/minute.
    return (remainingWords / 400).ceil().clamp(1, 9999);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final library = context.watch<LibraryController>();
    final allBooks = library.books;
    final error = library.error;
    final status = library.statusMessage;
    final settings = context.select<SettingsController, AppSettings>(
      (c) => c.settings,
    );
    final stats = context.select<ReaderSessionController, ReadingStats>(
      (c) => c.readingStats,
    );

    if (allBooks.isEmpty) {
      return Column(
        children: [
          if (library.isImporting)
            _buildImportProgressBanner(context, l10n, library),
          if (error != null)
            StateBanner(
              message: error,
              isError: true,
              onDismiss: () => context.read<LibraryController>().clearError(),
            ),
          if (status != null)
            StateBanner(
              message: status,
              onDismiss: () => context.read<LibraryController>().clearStatus(),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 64).clamp(
                        0.0,
                        double.infinity,
                      ),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const EditorialIllustration(
                            assetPath: ArtAssets.emptyLibrary,
                            maxWidth: 236,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            l10n.libraryEmptyTitle,
                            style: theme.textTheme.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l10n.libraryEmptySubtitle,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          if (widget.onGoDiscover != null) ...[
                            const SizedBox(height: 24),
                            FilledButton.icon(
                              onPressed: widget.onGoDiscover,
                              icon: const Icon(Icons.explore_outlined),
                              label: Text(l10n.tabDiscover),
                            ),
                          ],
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

    final visibleBooks = library.sortedAndFilteredBooks(
      query: _searchQuery,
      sortOrder: settings.librarySortOrder,
    );
    final heroBook = _searchQuery.trim().isEmpty ? allBooks.first : null;
    final now = DateTime.now();
    final todayMinutes = stats.todayMinutes(now);
    final streakDays = stats.currentStreakDays(now);
    final goalProgress = stats.todayGoalProgress(now);

    final isGrid = settings.libraryViewMode == LibraryViewMode.grid;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final gridColumns = screenWidth >= 700
        ? 4
        : (screenWidth < 400 && textScale >= 1.5 ? 2 : 3);
    final gridChildAspect = textScale >= 1.5 ? 0.50 : 0.58;

    return CustomScrollView(
      slivers: [
        if (library.isImporting)
          SliverToBoxAdapter(
            child: _buildImportProgressBanner(context, l10n, library),
          ),
        if (error != null)
          SliverToBoxAdapter(
            child: StateBanner(
              message: error,
              isError: true,
              onDismiss: () => context.read<LibraryController>().clearError(),
            ),
          ),
        if (status != null)
          SliverToBoxAdapter(
            child: StateBanner(
              message: status,
              onDismiss: () => context.read<LibraryController>().clearStatus(),
            ),
          ),
        // 1. Offline daily reading goal & streak pill
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border.all(color: scheme.outline),
                borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const VermilionSealDot(size: 7),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.libraryStatsSummary(todayMinutes, streakDays),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: goalProgress,
                      minHeight: 3.5,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // 2. Hero Continue Reading Card
        if (heroBook != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: _buildContinueReadingCard(
                context: context,
                l10n: l10n,
                book: heroBook,
              ),
            ),
          ),
        // 3. Bookshelf Search, Sort & View Toggle Bar
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: l10n.librarySearchHint,
                      prefixIcon: const Icon(Icons.search, size: 19),
                      isDense: true,
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                    ),
                    onChanged: (value) => setState(() => _searchQuery = value),
                  ),
                ),
                const SizedBox(width: 4),
                PopupMenuButton<LibrarySortOrder>(
                  tooltip: l10n.librarySortRecent,
                  initialValue: settings.librarySortOrder,
                  icon: const Icon(Icons.sort, size: 22),
                  onSelected: (order) {
                    context.read<SettingsController>().updateLibraryLayout(
                      sortOrder: order,
                    );
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: LibrarySortOrder.recent,
                      child: Text(l10n.librarySortRecent),
                    ),
                    PopupMenuItem(
                      value: LibrarySortOrder.title,
                      child: Text(l10n.librarySortTitle),
                    ),
                    PopupMenuItem(
                      value: LibrarySortOrder.progress,
                      child: Text(l10n.librarySortProgress),
                    ),
                    PopupMenuItem(
                      value: LibrarySortOrder.added,
                      child: Text(l10n.librarySortAdded),
                    ),
                  ],
                ),
                IconButton(
                  tooltip: isGrid
                      ? l10n.libraryViewListTooltip
                      : l10n.libraryViewGridTooltip,
                  icon: Icon(
                    isGrid
                        ? Icons.view_list_outlined
                        : Icons.grid_view_outlined,
                    size: 22,
                  ),
                  onPressed: () {
                    context.read<SettingsController>().updateLibraryLayout(
                      viewMode: isGrid
                          ? LibraryViewMode.list
                          : LibraryViewMode.grid,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        // 4. Empty Filter State or Book List/Grid
        if (visibleBooks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  l10n.librarySearchNoMatches,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          )
        else if (isGrid)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            sliver: SliverGrid.builder(
              itemCount: visibleBooks.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: gridColumns,
                mainAxisSpacing: 14,
                crossAxisSpacing: 12,
                childAspectRatio: gridChildAspect,
              ),
              itemBuilder: (context, index) {
                return _buildGridBookTile(
                  context: context,
                  l10n: l10n,
                  book: visibleBooks[index],
                  index: index,
                );
              },
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            sliver: SliverList.separated(
              itemCount: visibleBooks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                return _buildListBookCard(
                  context: context,
                  l10n: l10n,
                  book: visibleBooks[index],
                  index: index,
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildContinueReadingCard({
    required BuildContext context,
    required AppLocalizations l10n,
    required BookSummary book,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final percent = (book.progress * 100).round();
    final remaining = _estimatedRemainingMinutes(book);

    return Card(
      color: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Intentionally omit heroTag here so the main shelf card holds the
            // unique Hero tag for BookDetailScreen transitions.
            BookCover(
              bookKey: book.id,
              title: book.title,
              author: book.author,
              width: 56,
              height: 80,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.libraryContinueReadingTitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: book.progress,
                      minHeight: 4.5,
                      backgroundColor: scheme.surface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        remaining > 0
                            ? '${l10n.libraryReadPercent(percent)} · ${l10n.libraryRemainingMinutes(remaining)}'
                            : l10n.libraryReadPercent(percent),
                        style: theme.textTheme.bodySmall,
                      ),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _openDirectReader(book),
                        child: Text(l10n.libraryContinueReadingButton),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListBookCard({
    required BuildContext context,
    required AppLocalizations l10n,
    required BookSummary book,
    required int index,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final percent = (book.progress * 100).round();

    return StaggeredEntrance(
      index: index,
      child: GestureDetector(
        onLongPress: () => _showQuickActions(book),
        child: PressScaleCard(
          onTap: () => _openBookDetail(book),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BookCover(
                    bookKey: book.id,
                    title: book.title,
                    author: book.author,
                    width: 64,
                    height: 92,
                    heroTag: 'book-cover-${book.id}',
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.libraryBookMeta(
                            book.author,
                            book.chapterCount,
                            book.wordCount,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: book.progress,
                            minHeight: 5,
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              LicensePill(license: book.license),
                              Text(
                                l10n.libraryReadPercent(percent),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: book.progress > 0
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridBookTile({
    required BuildContext context,
    required AppLocalizations l10n,
    required BookSummary book,
    required int index,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final percent = (book.progress * 100).round();

    return StaggeredEntrance(
      index: index,
      child: GestureDetector(
        onLongPress: () => _showQuickActions(book),
        child: PressScaleCard(
          onTap: () => _openBookDetail(book),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (_, box) {
                    return BookCover(
                      bookKey: book.id,
                      title: book.title,
                      author: book.author,
                      width: box.maxWidth,
                      height: box.maxHeight,
                      heroTag: 'book-cover-${book.id}',
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              Text(
                book.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: book.progress,
                  minHeight: 3,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$percent%',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImportProgressBanner(
    BuildContext context,
    AppLocalizations l10n,
    LibraryController library,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final progress = library.importProgress;
    final percentText = progress == null
        ? null
        : '${(progress * 100).round().clamp(0, 100)}%';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const VermilionSealDot(size: 7),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      library.importProgressLabel ?? l10n.discoverImporting,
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
                borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
                child: LinearProgressIndicator(value: progress, minHeight: 6),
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
      ),
    );
  }
}

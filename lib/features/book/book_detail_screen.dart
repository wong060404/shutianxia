import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/art_assets.dart';
import '../../app/design_tokens.dart';
import '../../app/widgets/book_cover.dart';
import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../data/bookpack/bookpack_service.dart';
import '../../domain/models/annotation.dart';
import '../../domain/models/audio_models.dart';
import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/book_organize_controller.dart';
import '../../state/library_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import '../audio/audio_sheets.dart';
import '../reader/reader_screen.dart';
import '../reader/reader_sheets.dart';

/// Polished editorial Book Details screen featuring Hero cloth-bound BookCover,
/// metadata editing, bookmarks & reading notes summary + Markdown export,
/// Consent-gated BYOK AI book text organization & chapter labeling with one-tap
/// restore, multi-role audiobook wave preview, compliant BookPack export, full
/// searchable TOC, and deletion.
class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({super.key, required this.bookId});

  final String bookId;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ReaderSessionController>().openBookById(widget.bookId);
      }
    });
  }

  @override
  void didUpdateWidget(covariant BookDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookId != widget.bookId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<ReaderSessionController>().openBookById(widget.bookId);
        }
      });
    }
  }

  Future<void> _handleEditMetadata(Book book) async {
    final l10n = AppLocalizations.of(context);
    final updated = await showDialog<({String title, String author})>(
      context: context,
      builder: (_) => _EditBookMetadataDialog(
        initialTitle: book.title,
        initialAuthor: book.author,
      ),
    );

    if (!mounted || updated == null) return;
    final ok = await context.read<ReaderSessionController>().updateBookMetadata(
      title: updated.title,
      author: updated.author,
    );
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.bookDetailMetadataSavedToast)),
      );
    }
  }

  void _openNavigationSheet(
    Book book, {
    required int currentChapterIndex,
    int initialTabIndex = 0,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ReaderNavigationSheet(
        book: book,
        currentChapterIndex: currentChapterIndex,
        initialTabIndex: initialTabIndex,
        onJumpToLocation: (chapterIndex, charOffset) {
          Navigator.of(context).push(
            FadeSlidePageRoute<void>(
              builder: (_) => ReaderScreen(
                bookId: book.id,
                initialChapterIndex: chapterIndex,
                initialCharOffset: charOffset,
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _exportNotesMarkdown(
    Book book,
    BookAnnotations annotations,
  ) async {
    final preferTraditional =
        context.read<LocaleController>().preference !=
        AppLocalePreference.zhHans;
    final markdown = annotations.exportAsMarkdown(
      book,
      preferTraditional: preferTraditional,
    );
    final renderBox = context.findRenderObject() as RenderBox?;
    final origin = renderBox == null
        ? const Rect.fromLTWH(0, 0, 1, 1)
        : renderBox.localToGlobal(Offset.zero) & renderBox.size;

    await SharePlus.instance.share(
      ShareParams(
        text: markdown,
        subject: '《${book.title}》讀書筆記',
        sharePositionOrigin: origin,
      ),
    );
  }

  Future<bool> _showAiConsentDialog(String targetHost) async {
    final l10n = AppLocalizations.of(context);
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.aiConsentTitle),
          content: Text(l10n.aiConsentBody(targetHost)),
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

  Future<bool> _showOrganizeConsentDialog(String targetHost) async {
    final l10n = AppLocalizations.of(context);
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.organizeConsentTitle),
          content: SingleChildScrollView(
            child: Text(l10n.organizeConsentBody(targetHost)),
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

  Future<void> _handleOrganizeBook(
    Book book, {
    required int currentChapterIndex,
  }) async {
    final settings = context.read<SettingsController>();
    final aiReady = settings.aiReady;

    final chosen =
        await showModalBottomSheet<
          ({BookOrganizeScope scope, bool useAi, BookOrganizeMode mode})
        >(
          context: context,
          isScrollControlled: true,
          builder: (_) => _OrganizeOptionsSheet(aiReady: aiReady),
        );
    if (!mounted || chosen == null) {
      return;
    }

    final organize = context.read<BookOrganizeController>();
    final preferTraditional =
        context.read<LocaleController>().preference !=
        AppLocalePreference.zhHans;

    var outcome = await organize.organizeBook(
      bookId: book.id,
      scope: chosen.scope,
      settingsController: settings,
      preferTraditional: preferTraditional,
      useAi: chosen.useAi,
      mode: chosen.mode,
      currentChapterIndex: currentChapterIndex,
    );
    if (!mounted) return;

    if (outcome.needsConsent) {
      final host = outcome.consentRequiredHost!;
      final agreed = await _showOrganizeConsentDialog(host);
      if (!mounted || !agreed) return;
      await settings.grantAiConsentForHost(host);
      if (!mounted) return;

      outcome = await organize.organizeBook(
        bookId: book.id,
        scope: chosen.scope,
        settingsController: settings,
        preferTraditional: preferTraditional,
        useAi: chosen.useAi,
        mode: chosen.mode,
        currentChapterIndex: currentChapterIndex,
      );
    }

    if (mounted && outcome.errorMessage != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(outcome.errorMessage!)));
    }
  }

  Future<void> _handleRestoreOriginalContent(Book book) async {
    final l10n = AppLocalizations.of(context);
    final preferTraditional =
        context.read<LocaleController>().preference !=
        AppLocalePreference.zhHans;
    final restored = await context
        .read<BookOrganizeController>()
        .restoreOriginalBookContent(
          book.id,
          preferTraditional: preferTraditional,
        );
    if (mounted && restored > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.organizeRestoredToast(restored))),
      );
    }
  }

  Future<void> _handleSuggestAiTitles() async {
    final reader = context.read<ReaderSessionController>();
    final settings = context.read<SettingsController>();
    final preferTraditional =
        context.read<LocaleController>().preference !=
        AppLocalePreference.zhHans;

    var result = await reader.suggestChapterTitles(
      settingsController: settings,
      preferTraditionalChinese: preferTraditional,
    );
    if (!mounted) return;

    if (result.needsConsent) {
      final host = result.consentRequiredHost!;
      final agreed = await _showAiConsentDialog(host);
      if (!mounted || !agreed) return;
      await settings.grantAiConsentForHost(host);
      if (!mounted) return;

      result = await reader.suggestChapterTitles(
        settingsController: settings,
        preferTraditionalChinese: preferTraditional,
      );
    }

    if (mounted && result.errorMessage != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.errorMessage!)));
    }
  }

  Future<void> _handleExportBookPack(Book book) async {
    final l10n = AppLocalizations.of(context);
    var mode = BookPackGutenbergMode.includeLicenseNotice;
    if (book.source == BookSource.gutenberg) {
      final chosen = await showDialog<BookPackGutenbergMode>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: Text(l10n.bookPackPgDialogTitle),
            content: Text(l10n.bookPackPgDialogBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(null),
                child: Text(l10n.actionCancel),
              ),
              OutlinedButton(
                onPressed: () =>
                    Navigator.of(dialogContext)
                        .pop(BookPackGutenbergMode.stripTrademark),
                child: Text(l10n.bookPackPgStripTrademark),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.of(dialogContext)
                        .pop(BookPackGutenbergMode.includeLicenseNotice),
                child: Text(l10n.bookPackPgIncludeLicense),
              ),
            ],
          );
        },
      );
      if (!mounted || chosen == null) return;
      mode = chosen;
    }

    final file = await context.read<LibraryController>().exportBookPack(
      book.id,
      gutenbergMode: mode,
    );
    if (!mounted || file == null) return;

    final renderBox = context.findRenderObject() as RenderBox?;
    final origin = renderBox == null
        ? const Rect.fromLTWH(0, 0, 1, 1)
        : renderBox.localToGlobal(Offset.zero) & renderBox.size;

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: '${book.title} (BookPack)',
        sharePositionOrigin: origin,
      ),
    );
  }

  Future<void> _handleDelete(Book book) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n.deleteDialogTitle),
          content: Text(l10n.deleteDialogBody(book.title)),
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
    await reader.closeBook();
    await reader.deleteAnnotationsForBook(book.id);
    audio.clearPreviewForBook(book.id);
    await library.deleteBook(book.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final isLoading = context.select<ReaderSessionController, bool>(
      (c) => c.isLoadingBook,
    );
    final book = context.select<ReaderSessionController, Book?>(
      (c) => c.openBook,
    );
    final progress = context.select<ReaderSessionController, ReadingProgress?>(
      (c) => c.openProgress,
    );
    final annotations = context
        .select<ReaderSessionController, BookAnnotations>(
          (c) => c.annotationsFor(widget.bookId),
        );
    final isAiBusy = context.select<ReaderSessionController, bool>(
      (c) => c.isAiBusy,
    );
    final aiStatus = context.select<ReaderSessionController, String?>(
      (c) => c.aiStatus,
    );
    final error = context.select<ReaderSessionController, String?>(
      (c) => c.error,
    );
    final isExporting = context.select<LibraryController, bool>(
      (c) => c.isExporting,
    );
    final audioPreview = context
        .select<AudioPlayerController, (String?, ChapterAudioScript?)>(
          (c) => (c.state.bookId, c.previewScript),
        );
    final audioBookId = audioPreview.$1;
    final audioScript = audioPreview.$2;

    final activeBook = (book != null && book.id == widget.bookId) ? book : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(activeBook?.title ?? l10n.bookDetailTitle),
        actions: [
          if (activeBook != null)
            IconButton(
              tooltip: l10n.bookDetailEditMetadataTooltip,
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: () => _handleEditMetadata(activeBook),
            ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : activeBook == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(error ?? l10n.bookDetailLoadFailed),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                // Editorial Hero Header Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            BookCover(
                              bookKey: activeBook.id,
                              title: activeBook.title,
                              author: activeBook.author,
                              width: 96,
                              height: 138,
                              heroTag: 'book-cover-${activeBook.id}',
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    activeBook.title,
                                    style: theme.textTheme.headlineSmall,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    l10n.libraryBookMeta(
                                      activeBook.author,
                                      activeBook.chapters.length,
                                      activeBook.wordCount,
                                    ),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      LicensePill(license: activeBook.license),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: scheme.surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Text(
                                          activeBook.sourceName,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (activeBook.description.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            activeBook.description,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                FadeSlidePageRoute<void>(
                                  builder: (_) => ReaderScreen(
                                    bookId: activeBook.id,
                                    initialChapterIndex:
                                        progress?.chapterIndex ?? 0,
                                    initialCharOffset:
                                        progress?.charOffset ?? 0,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.chrome_reader_mode_outlined),
                            label: Text(
                              (progress != null && progress.percent > 0)
                                  ? l10n.bookDetailContinueReading(
                                      (progress.percent * 100).round(),
                                    )
                                  : l10n.bookDetailStartReading,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Builder(
                          builder: (ctx) {
                            final audioCtrl = ctx
                                .watch<AudioPlayerController>();
                            final audioState = audioCtrl.state;
                            final isThisBookSession =
                                audioState.bookId == activeBook.id &&
                                audioState.hasActiveSession;
                            final chapterIdx = progress?.chapterIndex ?? 0;
                            final chapterTitle =
                                (chapterIdx >= 0 &&
                                    chapterIdx < activeBook.chapters.length)
                                ? activeBook.chapters[chapterIdx].title
                                : '';
                            return SizedBox(
                              width: double.infinity,
                              child: FilledButton.tonalIcon(
                                onPressed: () async {
                                  if (isThisBookSession) {
                                    await audioCtrl.togglePlayPause();
                                    return;
                                  }
                                  var res = await audioCtrl.startListening(
                                    book: activeBook,
                                    chapterIndex: chapterIdx,
                                    charOffset: progress?.charOffset ?? 0,
                                  );
                                  if (!ctx.mounted) return;
                                  if (res.needsConsent &&
                                      res.consentRequiredHost != null) {
                                    final agreed =
                                        await showAudioThirdPartyConsentDialog(
                                          ctx,
                                          host: res.consentRequiredHost!,
                                          isCloudTts: true,
                                        );
                                    if (agreed && ctx.mounted) {
                                      res = await audioCtrl.startListening(
                                        book: activeBook,
                                        chapterIndex: chapterIdx,
                                        charOffset: progress?.charOffset ?? 0,
                                      );
                                    }
                                    return;
                                  }
                                  if (!res.ok &&
                                      res.errorMessage != null &&
                                      ctx.mounted) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                        content: Text(res.errorMessage!),
                                      ),
                                    );
                                  }
                                },
                                icon: Icon(
                                  isThisBookSession && audioState.isPlaying
                                      ? Icons.pause_circle_outline_rounded
                                      : Icons.headphones_rounded,
                                ),
                                label: Text(
                                  isThisBookSession
                                      ? (audioState.isPlaying
                                            ? l10n.audioMiniPauseTooltip
                                            : l10n.audioMiniPlayTooltip)
                                      : (progress != null &&
                                            progress.percent > 0 &&
                                            chapterTitle.isNotEmpty)
                                      ? l10n.bookDetailContinueListeningButton(
                                          chapterTitle,
                                        )
                                      : l10n.bookDetailStartListeningButton,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Bookmarks & Reading Notes Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.bookmarks_outlined,
                              size: 18,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n.bookDetailAnnotationsCardTitle,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          annotations.isEmpty
                              ? l10n.bookDetailAnnotationsEmpty
                              : l10n.bookDetailAnnotationsSummary(
                                  annotations.bookmarks.length,
                                  annotations.notes.length,
                                ),
                          style: theme.textTheme.bodySmall,
                        ),
                        if (!annotations.isEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.tonal(
                                onPressed: () => _openNavigationSheet(
                                  activeBook,
                                  currentChapterIndex:
                                      progress?.chapterIndex ?? 0,
                                  initialTabIndex: annotations.notes.isNotEmpty
                                      ? 2
                                      : 1,
                                ),
                                child: Text(l10n.readerNavTabNotes),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _exportNotesMarkdown(
                                  activeBook,
                                  annotations,
                                ),
                                icon: const Icon(Icons.ios_share, size: 17),
                                label: Text(l10n.readerNotesExportAction),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // AI & Rule Book Organization Card (「書本整理」)
                Builder(
                  builder: (context) {
                    final organize = context.watch<BookOrganizeController>();
                    final organizingThisBook = organize.isOrganizingBook(
                      activeBook.id,
                    );
                    final organizedCount = activeBook.chapters
                        .where((c) => c.hasOrganizedContent)
                        .length;
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const EditorialBannerArt(
                              assetPath: ArtAssets.aiOrganizeBanner,
                              height: 82,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Icon(
                                  Icons.auto_fix_high_outlined,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    l10n.organizeCardTitle,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                              ],
                            ),
                            if (organizedCount > 0) ...[
                              const SizedBox(height: 6),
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
                                  l10n.organizeStatusCount(
                                    organizedCount,
                                    activeBook.chapters.length,
                                  ),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSecondaryContainer,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Text(
                              l10n.organizeCardDesc,
                              style: theme.textTheme.bodySmall,
                            ),
                            if (organizingThisBook) ...[
                              const SizedBox(height: 10),
                              LinearProgressIndicator(value: organize.progress),
                              const SizedBox(height: 6),
                              Text(
                                l10n.organizeProgressLabel(
                                  organize.completedChapters + 1 >
                                          organize.totalChapters
                                      ? organize.totalChapters
                                      : organize.completedChapters + 1,
                                  organize.totalChapters,
                                  organize.currentChapterTitle ?? '',
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.primary,
                                ),
                              ),
                              if (organize.aiRequestCount > 0) ...[
                                const SizedBox(height: 4),
                                Text(
                                  l10n.organizeTokenLiveUsage(
                                    '${organize.tokensEstimated ? '~' : ''}${organize.totalTokensUsed}',
                                    organize.aiRequestCount,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                            if (!organizingThisBook &&
                                organize.error != null) ...[
                              const SizedBox(height: 8),
                              StateBanner(
                                message: organize.error!,
                                isError: true,
                                onDismiss: organize.clearMessages,
                              ),
                            ] else if (!organizingThisBook &&
                                organize.statusMessage != null) ...[
                              const SizedBox(height: 8),
                              StateBanner(
                                message: organize.statusMessage!,
                                onDismiss: organize.clearMessages,
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (organizingThisBook)
                                  OutlinedButton.icon(
                                    onPressed: organize.cancel,
                                    icon: const Icon(
                                      Icons.stop_circle_outlined,
                                      size: 18,
                                    ),
                                    label: Text(l10n.organizeCancelButton),
                                  )
                                else
                                  FilledButton.tonalIcon(
                                    onPressed: organize.isOrganizing
                                        ? null
                                        : () => _handleOrganizeBook(
                                            activeBook,
                                            currentChapterIndex:
                                                progress?.chapterIndex ?? 0,
                                          ),
                                    icon: const Icon(
                                      Icons.cleaning_services_outlined,
                                      size: 17,
                                    ),
                                    label: Text(l10n.organizeStartButton),
                                  ),
                                if (!organizingThisBook && organizedCount > 0)
                                  OutlinedButton(
                                    onPressed: organize.isOrganizing
                                        ? null
                                        : () => _handleRestoreOriginalContent(
                                            activeBook,
                                          ),
                                    child: Text(l10n.organizeRestoreButton),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                // AI Chapter Title Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const VermilionSealDot(size: 8),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n.bookDetailAiCardTitle,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.bookDetailAiCardDesc,
                          style: theme.textTheme.bodySmall,
                        ),
                        if (aiStatus != null) ...[
                          const SizedBox(height: 8),
                          StateBanner(message: aiStatus),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonal(
                              onPressed: isAiBusy
                                  ? null
                                  : _handleSuggestAiTitles,
                              child: Text(
                                isAiBusy
                                    ? l10n.bookDetailAiBusy
                                    : l10n.bookDetailAiSuggest,
                              ),
                            ),
                            if (activeBook.chapters.any(
                              (c) => c.hasAiTitleOverride,
                            ))
                              OutlinedButton(
                                onPressed: isAiBusy
                                    ? null
                                    : () => context
                                          .read<ReaderSessionController>()
                                          .restoreOriginalChapterTitles(),
                                child: Text(l10n.bookDetailAiRestore),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Multi-Role Audiobook Reservation Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.headphones_outlined,
                              size: 18,
                              color: scheme.tertiary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n.bookDetailAudioCardTitle,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const AudiobookWaveArt(height: 36),
                        const SizedBox(height: 8),
                        Text(
                          l10n.bookDetailAudioCardDesc,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () {
                            context
                                .read<AudioPlayerController>()
                                .previewChapterScript(
                                  book: activeBook,
                                  chapterIndex: 0,
                                );
                          },
                          icon: const Icon(Icons.record_voice_over_outlined),
                          label: Text(l10n.bookDetailAudioPreviewButton),
                        ),
                        if (audioScript != null &&
                            audioBookId == activeBook.id &&
                            audioScript.chapterId ==
                                activeBook.chapters.first.id) ...[
                          const SizedBox(height: 10),
                          Text(
                            l10n.bookDetailAudioPreviewResult(
                              audioScript.spans.length,
                              audioScript.spans
                                  .where((s) => s.isDialogue)
                                  .length,
                              audioScript.spans
                                  .where((s) => !s.isDialogue)
                                  .length,
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.tertiary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Export & Delete Card
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.ios_share),
                        title: Text(
                          isExporting
                              ? l10n.bookDetailExportingPack
                              : l10n.bookDetailExportPack,
                        ),
                        subtitle: Text(l10n.bookDetailExportPackSubtitle),
                        enabled: !isExporting,
                        onTap: () => _handleExportBookPack(activeBook),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: scheme.error,
                        ),
                        title: Text(
                          l10n.bookDetailDeleteBook,
                          style: TextStyle(color: scheme.error),
                        ),
                        onTap: () => _handleDelete(activeBook),
                      ),
                    ],
                  ),
                ),
                if (activeBook.licenseNotice != null &&
                    activeBook.licenseNotice!.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Card(
                    child: ExpansionTile(
                      shape: const Border(),
                      title: Text(l10n.bookDetailLicenseNoticeTitle),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Text(
                            activeBook.licenseNotice!,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    const VermilionSealDot(size: 8),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.bookDetailChaptersPreview(
                          activeBook.chapters.length > 20
                              ? 20
                              : activeBook.chapters.length,
                        ),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    if (activeBook.chapters.length > 20)
                      TextButton(
                        onPressed: () => _openNavigationSheet(
                          activeBook,
                          currentChapterIndex: progress?.chapterIndex ?? 0,
                          initialTabIndex: 0,
                        ),
                        child: Text(
                          l10n.bookDetailViewAllChapters(
                            activeBook.chapters.length,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      for (
                        var i = 0;
                        i < activeBook.chapters.length && i < 20;
                        i++
                      )
                        Column(
                          children: [
                            if (i > 0) const Divider(height: 1),
                            ListTile(
                              dense: true,
                              title: Text(activeBook.chapters[i].title),
                              subtitle:
                                  activeBook.chapters[i].hasAiTitleOverride
                                  ? Text(
                                      l10n.bookDetailOriginalTitlePrefix(
                                        activeBook.chapters[i].originalTitle!,
                                      ),
                                    )
                                  : null,
                              trailing: const Icon(
                                Icons.chevron_right,
                                size: 18,
                              ),
                              onTap: () {
                                Navigator.of(context).push(
                                  FadeSlidePageRoute<void>(
                                    builder: (_) => ReaderScreen(
                                      bookId: activeBook.id,
                                      initialChapterIndex: i,
                                      initialCharOffset: 0,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _EditBookMetadataDialog extends StatefulWidget {
  const _EditBookMetadataDialog({
    required this.initialTitle,
    required this.initialAuthor,
  });

  final String initialTitle;
  final String initialAuthor;

  @override
  State<_EditBookMetadataDialog> createState() =>
      _EditBookMetadataDialogState();
}

class _EditBookMetadataDialogState extends State<_EditBookMetadataDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.initialTitle);
    _authorController = TextEditingController(text: widget.initialAuthor);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.bookDetailEditMetadataTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: l10n.bookDetailEditTitleLabel,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _authorController,
              decoration: InputDecoration(
                labelText: l10n.bookDetailEditAuthorLabel,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () {
            final t = _titleController.text.trim();
            if (t.isEmpty) return;
            Navigator.of(context)
                .pop((title: t, author: _authorController.text.trim()));
          },
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

class _OrganizeOptionsSheet extends StatefulWidget {
  const _OrganizeOptionsSheet({required this.aiReady});

  final bool aiReady;

  @override
  State<_OrganizeOptionsSheet> createState() => _OrganizeOptionsSheetState();
}

class _OrganizeOptionsSheetState extends State<_OrganizeOptionsSheet> {
  BookOrganizeScope _scope = BookOrganizeScope.unorganizedChapters;
  late bool _useAi = widget.aiReady;
  BookOrganizeMode _mode = BookOrganizeMode.smartDiff;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.organizeSheetTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l10n.organizeScopeCurrent),
                  selected: _scope == BookOrganizeScope.currentChapter,
                  onSelected: (_) =>
                      setState(() => _scope = BookOrganizeScope.currentChapter),
                ),
                ChoiceChip(
                  label: Text(l10n.organizeScopeUnorganized),
                  selected: _scope == BookOrganizeScope.unorganizedChapters,
                  onSelected: (_) => setState(
                    () => _scope = BookOrganizeScope.unorganizedChapters,
                  ),
                ),
                ChoiceChip(
                  label: Text(l10n.organizeScopeAll),
                  selected: _scope == BookOrganizeScope.allChapters,
                  onSelected: (_) =>
                      setState(() => _scope = BookOrganizeScope.allChapters),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.organizeUseAiToggleTitle),
              subtitle: Text(
                widget.aiReady
                    ? l10n.organizeUseAiToggleSubtitle
                    : l10n.organizeAiNotReadyHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              value: _useAi,
              onChanged: widget.aiReady
                  ? (value) => setState(() => _useAi = value)
                  : null,
            ),
            if (_useAi && widget.aiReady) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l10n.organizeModeSmartTitle),
                    selected: _mode == BookOrganizeMode.smartDiff,
                    onSelected: (_) =>
                        setState(() => _mode = BookOrganizeMode.smartDiff),
                  ),
                  ChoiceChip(
                    label: Text(l10n.organizeModeDeepTitle),
                    selected: _mode == BookOrganizeMode.deepRewrite,
                    onSelected: (_) =>
                        setState(() => _mode = BookOrganizeMode.deepRewrite),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _mode == BookOrganizeMode.smartDiff
                    ? l10n.organizeModeSmartDesc
                    : l10n.organizeModeDeepDesc,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () =>
                    Navigator.of(context)
                        .pop((scope: _scope, useAi: _useAi, mode: _mode)),
                icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                label: Text(l10n.organizeConfirmStart),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

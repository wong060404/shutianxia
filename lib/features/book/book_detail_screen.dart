import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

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
import '../../state/library_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import '../reader/reader_screen.dart';
import '../reader/reader_sheets.dart';

/// Polished editorial Book Details screen featuring Hero cloth-bound BookCover,
/// metadata editing, bookmarks & reading notes summary + Markdown export,
/// Consent-gated BYOK AI chapter labeling + one-tap restore, multi-role
/// audiobook wave preview, compliant BookPack export, full searchable TOC,
/// and deletion.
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

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/widgets/book_cover.dart';
import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/state_banner.dart';
import '../../core/locale_preference.dart';
import '../../data/bookpack/bookpack_service.dart';
import '../../domain/models/audio_models.dart';
import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/library_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import '../reader/reader_screen.dart';

/// Polished editorial Book Details screen featuring Hero cloth-bound BookCover,
/// Consent-gated BYOK AI chapter labeling + one-tap restore, multi-role
/// audiobook wave preview, compliant BookPack export, and deletion.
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

    return Scaffold(
      appBar: AppBar(title: Text(book?.title ?? l10n.bookDetailTitle)),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : (book == null || book.id != widget.bookId)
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
                              bookKey: book.id,
                              title: book.title,
                              author: book.author,
                              width: 96,
                              height: 138,
                              heroTag: 'book-cover-${book.id}',
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    book.title,
                                    style: theme.textTheme.headlineSmall,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    l10n.libraryBookMeta(
                                      book.author,
                                      book.chapters.length,
                                      book.wordCount,
                                    ),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      LicensePill(license: book.license),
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
                                          book.sourceName,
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
                        if (book.description.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            book.description,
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
                                    bookId: book.id,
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
                            if (book.chapters.any((c) => c.hasAiTitleOverride))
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
                                  book: book,
                                  chapterIndex: 0,
                                );
                          },
                          icon: const Icon(Icons.record_voice_over_outlined),
                          label: Text(l10n.bookDetailAudioPreviewButton),
                        ),
                        if (audioScript != null &&
                            audioBookId == book.id &&
                            audioScript.chapterId ==
                                book.chapters.first.id) ...[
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
                        onTap: () => _handleExportBookPack(book),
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
                        onTap: () => _handleDelete(book),
                      ),
                    ],
                  ),
                ),
                if (book.licenseNotice != null &&
                    book.licenseNotice!.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Card(
                    child: ExpansionTile(
                      shape: const Border(),
                      title: Text(l10n.bookDetailLicenseNoticeTitle),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Text(
                            book.licenseNotice!,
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
                          book.chapters.length > 20 ? 20 : book.chapters.length,
                        ),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      for (var i = 0; i < book.chapters.length && i < 20; i++)
                        Column(
                          children: [
                            if (i > 0) const Divider(height: 1),
                            ListTile(
                              dense: true,
                              title: Text(book.chapters[i].title),
                              subtitle: book.chapters[i].hasAiTitleOverride
                                  ? Text(
                                      l10n.bookDetailOriginalTitlePrefix(
                                        book.chapters[i].originalTitle!,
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
                                      bookId: book.id,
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

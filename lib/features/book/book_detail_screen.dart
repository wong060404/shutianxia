import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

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

/// Book details screen: metadata, reading launcher, BYOK AI chapter title card
/// (with Apple 5.1.2(i) Consent Gate & one-tap restore), multi-role audiobook
/// script preview reservation, compliant BookPack export, and deletion.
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

    // Pass explicit sharePositionOrigin to prevent iPad popover crash on iOS.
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
    await reader.closeBook();
    await library.deleteBook(book.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
    final audioScript = context
        .select<AudioPlayerController, ChapterAudioScript?>(
          (c) => c.previewScript,
        );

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
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  book.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.libraryBookMeta(
                    book.author,
                    book.chapters.length,
                    book.wordCount,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    LicensePill(license: book.license),
                    Chip(
                      label: Text(book.sourceName),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                if (book.description.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(book.description),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ReaderScreen(
                          bookId: book.id,
                          initialChapterIndex: progress?.chapterIndex ?? 0,
                          initialCharOffset: progress?.charOffset ?? 0,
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
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.bookDetailAiCardTitle,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(l10n.bookDetailAiCardDesc),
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
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.bookDetailAudioCardTitle,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(l10n.bookDetailAudioCardDesc),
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
                            audioScript.chapterId ==
                                book.chapters.first.id) ...[
                          const SizedBox(height: 8),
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
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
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
                          color: Theme.of(context).colorScheme.error,
                        ),
                        title: Text(
                          l10n.bookDetailDeleteBook,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        onTap: () => _handleDelete(book),
                      ),
                    ],
                  ),
                ),
                if (book.licenseNotice != null &&
                    book.licenseNotice!.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ExpansionTile(
                    title: Text(l10n.bookDetailLicenseNoticeTitle),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          book.licenseNotice!,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  l10n.bookDetailChaptersPreview(
                    book.chapters.length > 20 ? 20 : book.chapters.length,
                  ),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < book.chapters.length && i < 20; i++)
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
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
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
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/book_cover.dart';
import '../../app/widgets/editorial_art.dart';
import '../../domain/models/audio_models.dart';
import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/library_controller.dart';

/// Polished Multi-Role AI Audiobook Stage hub featuring live multi-track
/// [AudiobookWaveArt], book cover picker, and interactive dialogue/narration
/// script breakdown preview.
class AudioTabScreen extends StatelessWidget {
  const AudioTabScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final books = context.select<LibraryController, List<BookSummary>>(
      (c) => c.books,
    );
    final previewBundle = context
        .select<
          AudioPlayerController,
          (String?, String?, String?, String?, ChapterAudioScript?)
        >(
          (c) => (
            c.state.bookId,
            c.previewBookTitle,
            c.previewChapterTitle,
            c.previewChapterContent,
            c.previewScript,
          ),
        );
    final previewBookId = previewBundle.$1;
    final previewBookTitle = previewBundle.$2;
    final previewChapterTitle = previewBundle.$3;
    final previewContent = previewBundle.$4;
    final rawPreview = previewBundle.$5;
    final preview =
        (rawPreview != null &&
            previewBookId != null &&
            books.any((b) => b.id == previewBookId))
        ? rawPreview
        : null;
    final previewLabel =
        (previewBookTitle != null && previewChapterTitle != null)
        ? '$previewBookTitle · $previewChapterTitle'
        : (preview?.chapterId ?? '');

    final visibleSpans = (preview != null && previewContent != null)
        ? preview.spans
              .where((s) => s.extractText(previewContent).trim().isNotEmpty)
              .take(12)
              .toList()
        : const <DialogueSpan>[];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.headphones_outlined, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.audioReservedTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(
                      DesignTokens.radiusButton,
                    ),
                  ),
                  child: const AudiobookWaveArt(height: 68),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.audioReservedSubtitle,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            const VermilionSealDot(size: 8),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.audioPickBookHeading,
                style: theme.textTheme.titleSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (books.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                l10n.audioNoBooksNotice,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final summary in books)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      BookCover(
                        bookKey: summary.id,
                        title: summary.title,
                        width: 44,
                        height: 62,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              summary.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              l10n.audioBookSubtitle(
                                summary.author,
                                summary.chapterCount,
                              ),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () async {
                          final full = await context
                              .read<LibraryController>()
                              .loadFullBook(summary.id);
                          if (!context.mounted || full == null) return;
                          await context
                              .read<AudioPlayerController>()
                              .previewChapterScript(
                                book: full,
                                chapterIndex: 0,
                              );
                        },
                        child: Text(l10n.audioPreviewAction),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        if (preview != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.audioLatestPreviewTitle(previewLabel),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.audioLatestPreviewStats(
                      preview.spans.length,
                      preview.spans.where((s) => s.isDialogue).length,
                      preview.spans.where((s) => !s.isDialogue).length,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.tertiary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (visibleSpans.isNotEmpty && previewContent != null) ...[
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    Text(
                      l10n.audioScriptPreviewHeading(visibleSpans.length),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    for (final span in visibleSpans)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: span.isDialogue
                                    ? scheme.primaryContainer
                                    : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(
                                  DesignTokens.radiusPill,
                                ),
                              ),
                              child: Text(
                                span.isDialogue
                                    ? l10n.audioRoleDialogue
                                    : l10n.audioRoleNarrator,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: span.isDialogue
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                span.extractText(previewContent).trim(),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

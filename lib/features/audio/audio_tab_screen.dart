import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/models/audio_models.dart';
import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/library_controller.dart';

/// Reserved Multi-Role AI Audiobook hub.
class AudioTabScreen extends StatelessWidget {
  const AudioTabScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final books = context.select<LibraryController, List<BookSummary>>(
      (c) => c.books,
    );
    final preview = context.select<AudioPlayerController, ChapterAudioScript?>(
      (c) => c.previewScript,
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.headphones_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.audioReservedTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(l10n.audioReservedSubtitle),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          l10n.audioPickBookHeading,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (books.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l10n.audioNoBooksNotice),
            ),
          )
        else
          for (final summary in books)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(summary.title),
                subtitle: Text(
                  l10n.audioBookSubtitle(summary.author, summary.chapterCount),
                ),
                trailing: OutlinedButton(
                  onPressed: () async {
                    final full = await context
                        .read<LibraryController>()
                        .loadFullBook(summary.id);
                    if (!context.mounted || full == null) return;
                    await context
                        .read<AudioPlayerController>()
                        .previewChapterScript(book: full, chapterIndex: 0);
                  },
                  child: Text(l10n.audioPreviewAction),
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
                    l10n.audioLatestPreviewTitle(preview.chapterId),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.audioLatestPreviewStats(
                      preview.spans.length,
                      preview.spans.where((s) => s.isDialogue).length,
                      preview.spans.where((s) => !s.isDialogue).length,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

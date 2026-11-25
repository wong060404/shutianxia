import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../domain/models/audio_models.dart';
import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/library_controller.dart';

/// Reserved Multi-Role AI Audiobook hub.
///
/// Allows inspecting live verbatim dialogue segmentation (`RuleDialogueAnalyzer`)
/// on any imported book while clearly communicating that multi-role AI voice
/// synthesis & background audio playback are scheduled for the audiobook
/// milestone (avoiding unused iOS audio background modes during v1 review).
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
          '從書架選擇一本書預覽多角色對白拆解',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (books.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('書架目前還沒有書籍，請先從「找書」匯入公版書或本地檔案。'),
            ),
          )
        else
          for (final summary in books)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(summary.title),
                subtitle: Text('${summary.author} · ${summary.chapterCount} 章'),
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
                  child: const Text('拆解預覽'),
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
                    '最近一次章節拆解（${preview.chapterId}）',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '總區段：${preview.spans.length} · 角色對白：'
                    '${preview.spans.where((s) => s.isDialogue).length} · 旁白：'
                    '${preview.spans.where((s) => !s.isDialogue).length}',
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

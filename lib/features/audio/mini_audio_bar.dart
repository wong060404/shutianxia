import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/book_cover.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';

/// Persistent global mini-player bar docked above the bottom navigation bar
/// whenever an audiobook session is active or paused outside the Audio tab.
class MiniAudioBar extends StatelessWidget {
  const MiniAudioBar({
    super.key,
    required this.visible,
    required this.onOpenAudioTab,
  });

  final bool visible;
  final VoidCallback onOpenAudioTab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final controller = context.watch<AudioPlayerController>();
    final state = controller.state;
    final book = controller.activeBook;

    if (!visible || !state.hasActiveSession || book == null) {
      return const SizedBox.shrink();
    }

    final segment = controller.currentSegment;
    final role = controller.activeCast.roleById(
      state.activeSpeakerRoleId ?? controller.activeCast.narratorRoleId,
    );
    final chapterTitle =
        (state.chapterIndex >= 0 && state.chapterIndex < book.chapters.length)
        ? book.chapters[state.chapterIndex].title
        : '';

    final subtitleText = segment != null
        ? '${role.name} · ${segment.text}'
        : chapterTitle;

    return Material(
      color: scheme.surfaceContainerHigh,
      elevation: 2,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.8),
            ),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
          onTap: onOpenAudioTab,
          child: Row(
            children: [
              BookCover(
                bookKey: book.id,
                title: book.title,
                author: book.author,
                width: 34,
                height: 46,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (state.isBuffering || state.isPreparing) ...[
                          SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ] else ...[
                          Icon(
                            state.isPlaying
                                ? Icons.graphic_eq_rounded
                                : Icons.pause_circle_outline_rounded,
                            size: 14,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            book.title,
                            style: theme.textTheme.labelLarge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: state.isPlaying
                    ? l10n.audioMiniPauseTooltip
                    : l10n.audioMiniPlayTooltip,
                onPressed: () => controller.togglePlayPause(),
                icon: Icon(
                  state.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
              ),
              IconButton(
                tooltip: l10n.audioMiniCloseTooltip,
                onPressed: () => controller.stop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

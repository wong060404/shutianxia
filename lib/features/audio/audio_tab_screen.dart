import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/art_assets.dart';
import '../../app/design_tokens.dart';
import '../../app/widgets/book_cover.dart';
import '../../app/widgets/editorial_art.dart';
import '../../app/widgets/motion.dart';
import '../../app/widgets/state_banner.dart';
import '../../domain/models/audio_models.dart';
import '../../domain/models/book.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/library_controller.dart';
import '../settings/audio_settings_screen.dart';
import 'audio_sheets.dart';

/// Full Audiobook Stage tab featuring animated [AudiobookWaveArt],
/// transport & chapter controls, synchronized tap-to-seek subtitle transcript,
/// multi-role voice cast & sleep timer sheets, and bookshelf quick-listen list.
class AudioTabScreen extends StatefulWidget {
  const AudioTabScreen({super.key});

  @override
  State<AudioTabScreen> createState() => _AudioTabScreenState();
}

class _AudioTabScreenState extends State<AudioTabScreen> {
  final GlobalKey _activeSegmentKey = GlobalKey();
  int _lastScrolledSegment = -1;
  String? _lastScrolledBookId;
  int _lastScrolledChapter = -1;

  Future<void> _handleStartListening({
    required BuildContext context,
    required BookSummary summary,
  }) async {
    final controller = context.read<AudioPlayerController>();
    var result = await controller.startListeningById(summary.id);
    if (!context.mounted) return;
    if (result.needsConsent && result.consentRequiredHost != null) {
      final agreed = await showAudioThirdPartyConsentDialog(
        context,
        host: result.consentRequiredHost!,
        isCloudTts: true,
      );
      if (agreed && context.mounted) {
        result = await controller.startListeningById(summary.id);
      }
      return;
    }
    if (!result.ok && result.errorMessage != null && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.errorMessage!)));
    }
  }

  Future<void> _handleToggleOrStart(AudioPlayerController controller) async {
    if (controller.state.hasActiveSession) {
      await controller.togglePlayPause();
      return;
    }
    final activeBook = controller.activeBook;
    if (activeBook != null) {
      var result = await controller.startListening(
        book: activeBook,
        chapterIndex: controller.state.chapterIndex,
        charOffset: controller.state.charOffset,
      );
      if (!mounted) return;
      if (result.needsConsent && result.consentRequiredHost != null) {
        final agreed = await showAudioThirdPartyConsentDialog(
          context,
          host: result.consentRequiredHost!,
          isCloudTts: true,
        );
        if (agreed && mounted) {
          result = await controller.startListening(
            book: activeBook,
            chapterIndex: controller.state.chapterIndex,
            charOffset: controller.state.charOffset,
          );
        }
        return;
      }
      if (!result.ok && result.errorMessage != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result.errorMessage!)));
      }
    }
  }

  void _maybeAutoScroll(AudioPlaybackState state) {
    if (state.activeSegmentIndex < 0) return;
    if (_lastScrolledSegment == state.activeSegmentIndex &&
        _lastScrolledBookId == state.bookId &&
        _lastScrolledChapter == state.chapterIndex) {
      return;
    }
    _lastScrolledSegment = state.activeSegmentIndex;
    _lastScrolledBookId = state.bookId;
    _lastScrolledChapter = state.chapterIndex;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _activeSegmentKey.currentContext;
      if (ctx != null && mounted) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.35,
          duration: DesignTokens.motionStandard,
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final books = context.select<LibraryController, List<BookSummary>>(
      (c) => c.books,
    );
    final controller = context.watch<AudioPlayerController>();
    final state = controller.state;
    final activeBook = controller.activeBook;
    final segments = controller.segments;
    final activeCast = controller.activeCast;
    final currentRole = activeCast.roleById(
      state.activeSpeakerRoleId ?? activeCast.narratorRoleId,
    );
    final effectiveEngine = controller.resolveEffectiveEngine();

    final engineBadge = switch (effectiveEngine) {
      TtsEngineType.iosSystem => 'Siri',
      TtsEngineType.localKokoro =>
        state.speechLanguage == AudioSpeechLanguage.cantonese
            ? 'VITS AI'
            : (controller.kokoroStatus.isInstalled ? 'Kokoro AI' : 'Neural AI'),
      TtsEngineType.cloudByok => 'Cloud TTS',
    };

    if (state.isPlaying) {
      _maybeAutoScroll(state);
    }

    final currentChapterTitle =
        (activeBook != null &&
            state.chapterIndex >= 0 &&
            state.chapterIndex < activeBook.chapters.length)
        ? activeBook.chapters[state.chapterIndex].title
        : (controller.previewChapterTitle ?? '');

    final rateText = state.playbackRate
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0$'), '')
        .replaceFirst(RegExp(r'\.$'), '.0');

    final sleepLabel = state.sleepRemainingSeconds > 0
        ? l10n.audioStageSleepRemaining(
            formatRemainingDuration(state.sleepRemainingSeconds),
          )
        : (state.sleepTimerMode == SleepTimerMode.endOfChapter
              ? l10n.audioSleepEndOfChapter
              : (state.sleepTimerMode == SleepTimerMode.endOfTwoChapters
                    ? l10n.audioSleepEndOfTwoChapters
                    : l10n.audioStageSleepButton));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.headphones_outlined,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              activeBook != null
                                  ? l10n.audioStageCurrentBookLabel
                                  : l10n.tabAudio,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.tune_outlined, size: 16),
                        label: Text(engineBadge),
                        onPressed: () {
                          Navigator.of(context).push(
                            FadeSlidePageRoute<void>(
                              builder: (_) => const AudioSettingsScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                EditorialBannerArt(
                  assetPath: ArtAssets.audioStageBanner,
                  height: 108,
                  dimInDarkMode: false,
                  overlay: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: AudiobookWaveArt(
                        height: 60,
                        animate: state.isPlaying,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (activeBook == null)
                  Text(
                    l10n.audioStageSubtitleIdle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BookCover(
                        bookKey: activeBook.id,
                        title: activeBook.title,
                        author: activeBook.author,
                        width: 58,
                        height: 82,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              activeBook.title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (currentChapterTitle.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                currentChapterTitle,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    currentRole.name,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onPrimaryContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (segments.isNotEmpty &&
                                    state.activeSegmentIndex >= 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${state.activeSegmentIndex + 1} / ${segments.length}',
                                      style: theme.textTheme.labelSmall,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (state.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    StateBanner(message: state.errorMessage!, isError: true),
                  ],
                  const SizedBox(height: 14),
                  Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: l10n.audioStagePreviousChapter,
                            onPressed: state.chapterIndex > 0
                                ? () => controller.previousChapter()
                                : null,
                            icon: const Icon(Icons.first_page_rounded),
                          ),
                          IconButton(
                            tooltip: l10n.audioStagePreviousSegment,
                            onPressed: segments.isNotEmpty
                                ? () => controller.previousSegment()
                                : null,
                            icon: const Icon(Icons.skip_previous_rounded),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                              padding: const EdgeInsets.all(16),
                            ),
                            onPressed: () => _handleToggleOrStart(controller),
                            child: (state.isBuffering || state.isPreparing)
                                ? SizedBox(
                                    width: 26,
                                    height: 26,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: scheme.onPrimary,
                                    ),
                                  )
                                : Icon(
                                    state.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 30,
                                  ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: l10n.audioStageNextSegment,
                            onPressed: segments.isNotEmpty
                                ? () => controller.nextSegment()
                                : null,
                            icon: const Icon(Icons.skip_next_rounded),
                          ),
                          IconButton(
                            tooltip: l10n.audioStageNextChapter,
                            onPressed:
                                state.chapterIndex + 1 <
                                    activeBook.chapters.length
                                ? () => controller.nextChapter()
                                : null,
                            icon: const Icon(Icons.last_page_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.translate_rounded, size: 18),
                        showCheckmark: false,
                        label: Text(l10n.audioLanguageMandarin),
                        selected:
                            state.speechLanguage ==
                            AudioSpeechLanguage.mandarin,
                        onSelected: (_) => controller.setSpeechLanguage(
                          AudioSpeechLanguage.mandarin,
                        ),
                      ),
                      ChoiceChip(
                        avatar: const Icon(Icons.translate_rounded, size: 18),
                        showCheckmark: false,
                        label: Text(l10n.audioLanguageCantonese),
                        selected:
                            state.speechLanguage ==
                            AudioSpeechLanguage.cantonese,
                        onSelected: (_) => controller.setSpeechLanguage(
                          AudioSpeechLanguage.cantonese,
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.speed_rounded, size: 18),
                        label: Text(l10n.audioStageSpeedButton(rateText)),
                        onPressed: () => showAudioSpeedSheet(context),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.bedtime_outlined, size: 18),
                        label: Text(sleepLabel),
                        onPressed: () => showAudioSleepTimerSheet(context),
                      ),
                      ActionChip(
                        avatar: const Icon(
                          Icons.record_voice_over_outlined,
                          size: 18,
                        ),
                        label: Text(l10n.audioStageCastButton),
                        onPressed: () => showAudioVoiceCastSheet(
                          context,
                          book: activeBook,
                          chapterIndex: state.chapterIndex,
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.settings_outlined, size: 18),
                        label: Text(l10n.audioStageEngineSettingsButton),
                        onPressed: () {
                          Navigator.of(context).push(
                            FadeSlidePageRoute<void>(
                              builder: (_) => const AudioSettingsScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        if (activeBook != null && segments.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.subtitles_outlined,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.audioStageTranscriptTitle,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < segments.length; i++)
                    _TranscriptSegmentRow(
                      key: i == state.activeSegmentIndex
                          ? _activeSegmentKey
                          : null,
                      segment: segments[i],
                      speakerName: activeCast
                          .roleById(segments[i].speakerRoleId)
                          .name,
                      isActive: i == state.activeSegmentIndex,
                      onTap: () => controller.jumpToSegment(i),
                    ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.audioStageBookshelfQuickStart,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                if (books.isEmpty)
                  Text(
                    l10n.audioStageEmptyBookshelf,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else
                  for (final summary in books) ...[
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      leading: BookCover(
                        bookKey: summary.id,
                        title: summary.title,
                        author: summary.author,
                        width: 38,
                        height: 52,
                      ),
                      title: Text(
                        summary.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        summary.author.isNotEmpty
                            ? summary.author
                            : l10n.bookDetailChaptersPreview(
                                summary.chapterCount,
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: FilledButton.tonalIcon(
                        onPressed: () => _handleStartListening(
                          context: context,
                          summary: summary,
                        ),
                        icon: Icon(
                          state.bookId == summary.id && state.isPlaying
                              ? Icons.graphic_eq_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(l10n.bookDetailStartListeningButton),
                      ),
                      onTap: () => _handleStartListening(
                        context: context,
                        summary: summary,
                      ),
                    ),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TranscriptSegmentRow extends StatelessWidget {
  const _TranscriptSegmentRow({
    super.key,
    required this.segment,
    required this.speakerName,
    required this.isActive,
    required this.onTap,
  });

  final SpeechSegment segment;
  final String speakerName;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: isActive
            ? scheme.primaryContainer.withValues(alpha: 0.55)
            : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (isActive) ...[
                      Icon(
                        Icons.graphic_eq_rounded,
                        size: 14,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        speakerName,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isActive
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  segment.text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isActive
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

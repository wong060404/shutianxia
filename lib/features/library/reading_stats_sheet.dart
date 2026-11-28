import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/widgets/editorial_art.dart';
import '../../domain/models/reading_stats.dart';
import '../../l10n/app_localizations.dart';
import '../../state/reader_session_controller.dart';

/// Interactive offline reading statistics & daily reading goal sheet
/// (inspired by Apple Books Reading Goals & WeRead reading duration insights).
class ReadingStatsSheet extends StatelessWidget {
  const ReadingStatsSheet({super.key});

  static const List<int> _goalPresets = [10, 20, 30, 45, 60];
  static const List<String> _weekdayLabels = [
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '日',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final stats = context.select<ReaderSessionController, ReadingStats>(
      (c) => c.readingStats,
    );
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayMinutes = stats.todayMinutes(now);
    final streakDays = stats.currentStreakDays(now);
    final totalMinutes = stats.totalMinutes;
    final goalProgress = stats.todayGoalProgress(now);

    final last7Days = <({DateTime day, int minutes, bool isToday})>[];
    var maxBarMinutes = stats.dailyGoalMinutes;
    for (var offset = 6; offset >= 0; offset--) {
      final day = today.subtract(Duration(days: offset));
      final mins = stats.secondsOn(day) ~/ 60;
      if (mins > maxBarMinutes) {
        maxBarMinutes = mins;
      }
      last7Days.add((day: day, minutes: mins, isToday: offset == 0));
    }
    if (maxBarMinutes <= 0) {
      maxBarMinutes = 20;
    }

    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.72;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  const VermilionSealDot(size: 8),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.readingStatsSheetTitle,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: l10n.actionClose,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Today goal progress card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusCard,
                        ),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n.readingStatsGoalProgressLabel(
                                    todayMinutes,
                                    stats.dailyGoalMinutes,
                                  ),
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                              Text(
                                '${(goalProgress * 100).round()}%',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(
                              DesignTokens.radiusPill,
                            ),
                            child: LinearProgressIndicator(
                              value: goalProgress,
                              minHeight: 7,
                              backgroundColor: scheme.surface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // 3 Key Metric Tiles
                    Row(
                      children: [
                        Expanded(
                          child: _MetricTile(
                            label: l10n.readingStatsTodayLabel,
                            value: l10n.readingStatsMinutesValue(todayMinutes),
                            highlight: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _MetricTile(
                            label: l10n.readingStatsStreakLabel,
                            value: l10n.readingStatsDaysValue(streakDays),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _MetricTile(
                            label: l10n.readingStatsTotalLabel,
                            value: l10n.readingStatsMinutesValue(totalMinutes),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // 7-day reading bar chart
                    Text(
                      l10n.readingStatsLast7DaysTitle,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusCard,
                        ),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.25,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final entry in last7Days)
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${entry.minutes}',
                                      maxLines: 1,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: entry.minutes > 0
                                                ? scheme.onSurface
                                                : scheme.onSurfaceVariant,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                    const SizedBox(height: 6),
                                    SizedBox(
                                      height: 72,
                                      child: Align(
                                        alignment: Alignment.bottomCenter,
                                        child: Container(
                                          width: 18,
                                          height: entry.minutes <= 0
                                              ? 4
                                              : ((entry.minutes /
                                                            maxBarMinutes) *
                                                        68)
                                                    .clamp(8.0, 68.0),
                                          decoration: BoxDecoration(
                                            color: entry.minutes <= 0
                                                ? scheme.surfaceContainerHighest
                                                : (entry.isToday
                                                      ? scheme.primary
                                                      : scheme.primary
                                                            .withValues(
                                                              alpha: 0.45,
                                                            )),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      entry.isToday
                                          ? '今'
                                          : _weekdayLabels[entry.day.weekday -
                                                1],
                                      maxLines: 1,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: entry.isToday
                                                ? scheme.primary
                                                : scheme.onSurfaceVariant,
                                            fontWeight: entry.isToday
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Interactive Daily Goal Preset Picker
                    Text(
                      l10n.readingStatsDailyGoalTitle,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final preset in _goalPresets)
                          ChoiceChip(
                            label: Text(
                              l10n.readingStatsGoalMinutesOption(preset),
                            ),
                            selected: stats.dailyGoalMinutes == preset,
                            onSelected: (_) {
                              context
                                  .read<ReaderSessionController>()
                                  .updateDailyGoalMinutes(preset);
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
        border: Border.all(
          color: highlight
              ? scheme.primary.withValues(alpha: 0.4)
              : scheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleMedium?.copyWith(
                color: highlight ? scheme.primary : scheme.onSurface,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

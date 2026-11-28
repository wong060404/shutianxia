import 'package:meta/meta.dart';

/// 100% local, zero-telemetry daily reading time & streak statistics
/// (inspired by Apple Books Reading Goals and WeRead daily duration).
@immutable
class ReadingStats {
  ReadingStats({
    Map<String, int> dailySeconds = const {},
    this.dailyGoalMinutes = 20,
  }) : dailySeconds = Map<String, int>.unmodifiable(dailySeconds);

  static final ReadingStats empty = ReadingStats();

  /// Local calendar date (`YYYY-MM-DD`) -> accumulated active reading seconds.
  final Map<String, int> dailySeconds;

  /// Soft personal reading goal in minutes per day.
  final int dailyGoalMinutes;

  int get totalSeconds =>
      dailySeconds.values.fold<int>(0, (sum, sec) => sum + sec);

  int get totalMinutes => totalSeconds ~/ 60;

  static String dateKey(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  int secondsOn(DateTime day) => dailySeconds[dateKey(day)] ?? 0;

  int todayMinutes(DateTime now) => secondsOn(now) ~/ 60;

  double todayGoalProgress(DateTime now) {
    if (dailyGoalMinutes <= 0) {
      return 1.0;
    }
    return (secondsOn(now) / (dailyGoalMinutes * 60)).clamp(0.0, 1.0);
  }

  /// Counts consecutive reading days ending today (or yesterday if the user
  /// hasn't read yet today, matching Apple Books / Duolingo-style streaks).
  int currentStreakDays(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    var cursor = today;
    if (secondsOn(cursor) < 30) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (secondsOn(cursor) < 30) {
        return 0;
      }
    }
    var streak = 0;
    while (secondsOn(cursor) >= 30) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Returns an updated [ReadingStats] with [seconds] added to [now]'s day
  /// bucket (capped per call at 2 hours to guard against clock jumps).
  ReadingStats recordSeconds(DateTime now, int seconds) {
    if (seconds <= 0) {
      return this;
    }
    final safeSeconds = seconds.clamp(1, 7200);
    final key = dateKey(now);
    final next = Map<String, int>.from(dailySeconds);
    next[key] = (next[key] ?? 0) + safeSeconds;
    return ReadingStats(dailySeconds: next, dailyGoalMinutes: dailyGoalMinutes);
  }

  ReadingStats withDailyGoalMinutes(int minutes) {
    return ReadingStats(
      dailySeconds: dailySeconds,
      dailyGoalMinutes: minutes.clamp(5, 240),
    );
  }

  Map<String, dynamic> toJson() => {
    'dailyGoalMinutes': dailyGoalMinutes,
    'dailySeconds': dailySeconds,
  };

  factory ReadingStats.fromJson(Map<String, dynamic> json) {
    final rawDaily = json['dailySeconds'];
    final map = <String, int>{};
    if (rawDaily is Map<String, dynamic>) {
      for (final entry in rawDaily.entries) {
        final v = (entry.value as num?)?.toInt() ?? 0;
        if (v > 0) {
          map[entry.key] = v;
        }
      }
    }
    final goal = (json['dailyGoalMinutes'] as num?)?.toInt() ?? 20;
    return ReadingStats(
      dailySeconds: map,
      dailyGoalMinutes: goal.clamp(5, 240),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../core/repositories/stats_repository.dart';

part 'stats_provider.g.dart';

/// Provider for StatsRepository dependency injection.
@riverpod
StatsRepository statsRepository(ref) {
  return StatsRepository();
}

/// Chart data point for daily hydration progress.
class ChartDataPoint {
  final DateTime date;
  final double value;
  final double goal;

  /// Number of drink logs recorded on [date].
  ///
  /// Distinguishes "no data recorded" (`logCount == 0 && value == 0`) from an
  /// explicit `0 ml` day (`logCount > 0 && value == 0`).
  final int logCount;

  const ChartDataPoint({
    required this.date,
    required this.value,
    required this.goal,
    this.logCount = 0,
  });

  /// Whether any hydration entry was recorded on this day.
  bool get hasData => logCount > 0 || value > 0;
}

/// Stats period enum (see CONTEXT.md "Stats Period").
enum StatsPeriod { week, month }

extension StatsPeriodX on StatsPeriod {
  int get days => this == StatsPeriod.week ? 7 : 30;
}

/// Currently selected [StatsPeriod]. The toggle writes here; [StatsNotifier]
/// watches it and refetches, so the header and chart stay in sync.
final statsPeriodProvider =
    StateProvider<StatsPeriod>((ref) => StatsPeriod.week);

/// Stats data model for display — sourced entirely from real backend data.
class StatsData {
  final List<ChartDataPoint> chartData;
  final double averageIntake;
  final double goalCompletionRate;
  final int totalLogs;
  final int streakDays;
  final String topLiquidType;
  final StatsPeriod period;

  /// Real per-period Daily Goal (ml) from the backend, never a hardcoded value.
  final int dailyGoalMl;

  /// Number of days in the period where the daily goal was reached.
  final int daysAchieved;

  /// Total days analyzed in the period.
  final int totalDaysAnalyzed;

  /// Liquid Breakdown for the period (share per drink type).
  final List<LiquidTypeBreakdown> liquidBreakdown;

  /// Insights computed by the backend `/stats/insights` endpoint.
  final List<InsightItem> insights;

  /// True when the supplementary `/stats/liquid-types` request failed, so the
  /// UI can show an error + retry instead of pretending there is no data.
  final bool liquidsFailed;

  /// True when the supplementary `/stats/insights` request failed.
  final bool insightsFailed;

  /// True when the supplementary `/stats/dashboard` request failed (streak
  /// unknown, not zero).
  final bool streakFailed;

  const StatsData({
    required this.chartData,
    required this.averageIntake,
    required this.goalCompletionRate,
    required this.totalLogs,
    required this.streakDays,
    required this.topLiquidType,
    required this.period,
    this.dailyGoalMl = 0,
    this.daysAchieved = 0,
    this.totalDaysAnalyzed = 0,
    this.liquidBreakdown = const [],
    this.insights = const [],
    this.liquidsFailed = false,
    this.insightsFailed = false,
    this.streakFailed = false,
  });

  /// Total effective volume across the period (ml).
  double get totalVolumeMl =>
      chartData.fold(0.0, (sum, point) => sum + point.value);

  /// Total analyzed days (falls back to [chartData.length] if unset).
  int get effectiveDaysAnalyzed =>
      totalDaysAnalyzed > 0 ? totalDaysAnalyzed : chartData.length;

  /// True if at least one drink log exists across the period.
  bool get hasAnyLogs =>
      totalLogs > 0 || chartData.any((point) => point.hasData);
}

/// Pure mapper: turn real backend responses into the UI [StatsData].
///
/// Kept free of Riverpod/IO so it is unit-testable in isolation. The chart is
/// built from `/stats/goals/progress` (carries the real per-day Daily Goal),
/// the breakdown from `/stats/liquid-types`, and insights from
/// `/stats/insights`. Streak comes from the dashboard.
StatsData buildStatsData({
  required GoalProgressResponse goals,
  LiquidTypesResponse? liquids,
  List<InsightItem> insights = const [],
  required int currentStreak,
  required StatsPeriod period,
  bool liquidsFailed = false,
  bool insightsFailed = false,
  bool streakFailed = false,
}) {
  final chartData = goals.dailyData
      .map(
        (d) => ChartDataPoint(
          date: d.date,
          value: d.totalEffectiveMl.toDouble(),
          goal: d.dailyGoalMl.toDouble(),
          logCount: d.logCount,
        ),
      )
      .toList();

  final totalLogs = goals.dailyData.fold<int>(0, (sum, d) => sum + d.logCount);
  final completion = goals.goalInfo.achievementRatePercentage / 100.0;

  // Worked out by the server over the days that have a drink, so it always
  // matches the number quoted in the insights.
  final avg = goals.averages['average_daily_intake_ml'] ?? 0.0;

  final breakdown = liquids?.breakdown ?? const <LiquidTypeBreakdown>[];
  String topType = 'water';
  if (breakdown.isNotEmpty) {
    topType = breakdown
        .reduce((a, b) => a.totalVolumeMl >= b.totalVolumeMl ? a : b)
        .liquidType;
  }

  return StatsData(
    chartData: chartData,
    averageIntake: avg,
    goalCompletionRate: completion,
    totalLogs: totalLogs,
    streakDays: currentStreak,
    topLiquidType: topType,
    period: period,
    dailyGoalMl: goals.goalInfo.dailyGoalMl,
    daysAchieved: goals.goalInfo.daysAchieved,
    totalDaysAnalyzed: goals.goalInfo.totalDaysAnalyzed > 0
        ? goals.goalInfo.totalDaysAnalyzed
        : chartData.length,
    liquidBreakdown: breakdown,
    insights: insights,
    liquidsFailed: liquidsFailed,
    insightsFailed: insightsFailed,
    streakFailed: streakFailed,
  );
}

/// Stats provider — refetches whenever [statsPeriodProvider] changes.
@riverpod
class StatsNotifier extends _$StatsNotifier {
  @override
  Future<StatsData> build() async {
    final period = ref.watch(statsPeriodProvider);
    return _fetch(period);
  }

  Future<StatsData> _fetch(StatsPeriod period) async {
    final repo = ref.read(statsRepositoryProvider);
    final days = period.days;

    // Fire all requests concurrently, then await.
    final goalsF = repo.getGoalProgress(days: days);
    final liquidsF = repo.getLiquidTypesBreakdown(days: days);
    final insightsF = repo.getInsights(days: days);
    final dashF = repo.getDashboardStats();

    final goalsRes = await goalsF;
    final liquidsRes = await liquidsF;
    final insightsRes = await insightsF;
    final dashRes = await dashF;

    // Goal progress is the canonical chart source — fail loudly if it's missing.
    if (!goalsRes.isSuccess || goalsRes.data == null) {
      throw Exception(
        'Không tải được dữ liệu thống kê. Kiểm tra kết nối mạng rồi thử lại.',
      );
    }

    // Track supplementary failures explicitly so UI distinguishes error from empty/0.
    final liquidsFailed = !liquidsRes.isSuccess || liquidsRes.data == null;
    final insightsFailed = !insightsRes.isSuccess || insightsRes.data == null;
    final streakFailed = !dashRes.isSuccess || dashRes.data == null;

    final liquids = liquidsFailed ? null : liquidsRes.data;
    final insights =
        insightsFailed ? const <InsightItem>[] : insightsRes.data!.insights;
    final streak = streakFailed ? 0 : dashRes.data!.streaks.currentStreak;

    return buildStatsData(
      goals: goalsRes.data!,
      liquids: liquids,
      insights: insights,
      currentStreak: streak,
      period: period,
      liquidsFailed: liquidsFailed,
      insightsFailed: insightsFailed,
      streakFailed: streakFailed,
    );
  }
}

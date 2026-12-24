import 'dart:async';

import 'package:aquatrack_app/core/models/intake_log.dart' as core_models;
import 'package:aquatrack_app/core/models/intake_log_with_achievements.dart';
import 'package:aquatrack_app/core/providers/user_stats_provider.dart';
import 'package:aquatrack_app/core/providers/weather_provider.dart';
import 'package:aquatrack_app/core/repositories/intake_repository.dart';
import 'package:aquatrack_app/core/services/insight_engine.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/home/home_screen_redesign.dart';
import 'package:aquatrack_app/features/home/providers/home_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:aquatrack_app/shared/models/daily_summary.dart';
import 'package:aquatrack_app/shared/widgets/bottom_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Fixed-state [HomeNotifier] for deterministic UI layout and state tests.
class StubHomeNotifier extends HomeNotifier {
  final Future<DailySummary> Function() loader;
  final List<int> loggedAmounts = <int>[];
  final List<String> retriedIds = <String>[];

  StubHomeNotifier(this.loader);

  @override
  Future<DailySummary> build() => loader();

  @override
  Future<void> quickLog(int volumeMl, {String liquidType = 'water'}) async {
    loggedAmounts.add(volumeMl);
    final current = state.valueOrNull;
    if (current != null) {
      final nextTotal = current.totalEffectiveMl + volumeMl;
      state = AsyncValue.data(
        current.copyWith(
          totalEffectiveMl: nextTotal,
          logCount: current.logCount + 1,
          progress: (nextTotal / current.dailyGoalMl).clamp(0.0, 1.0),
          remainingMl: (current.dailyGoalMl - nextTotal).clamp(
            0,
            current.dailyGoalMl,
          ),
        ),
      );
    }
  }

  @override
  Future<void> retryPendingLog(String localId) async {
    retriedIds.add(localId);
  }

  @override
  Future<void> deleteRefusedLog(String localId) async {}

  @override
  Future<void> refresh() async {
    state = AsyncValue.data(await loader());
  }
}

/// Fixed-state [LevelNotifier] avoiding Hive/API access in widget tests.
class StubLevelNotifier extends LevelNotifier {
  final LevelState initialState;

  StubLevelNotifier(this.initialState);

  @override
  Future<LevelState> build() async => initialState;

  @override
  Future<void> updateStats({
    int? additionalLogs,
    int? additionalVolume,
    int? newStreak,
    bool? achievedGoalToday,
  }) async {}

  @override
  Future<void> syncFromServer({
    required int currentLevel,
    required int currentXp,
    required int nextLevelXp,
    int coinsAwarded = 0,
  }) async {
    final current = state.valueOrNull ?? initialState;
    state = AsyncValue.data(
      current.copyWith(
        currentLevel: currentLevel,
        currentXP: currentXp,
        nextLevelXP: nextLevelXp,
      ),
    );
  }
}

/// Fake [IntakeRepository] for testing quick-log sync, failures, retries,
/// and timeout reconciliation without real network calls.
class FakeIntakeRepository extends IntakeRepository {
  int createCalls = 0;
  int getTodayLogsCalls = 0;
  int getTodaySummaryCalls = 0;

  core_models.DailySummaryResponse summaryResponse;
  List<core_models.IntakeLog> todayLogs;
  Future<IntakeLogWithAchievements> Function(int volumeMl, String liquidType)?
      onCreate;
  Future<List<core_models.IntakeLog>> Function()? onGetTodayLogs;

  FakeIntakeRepository({
    core_models.DailySummaryResponse? summaryResponse,
    List<core_models.IntakeLog>? todayLogs,
    this.onCreate,
    this.onGetTodayLogs,
  })  : summaryResponse = summaryResponse ??
            core_models.DailySummaryResponse(
              date: DateTime(2026, 5, 10),
              logCount: 1,
              totalVolumeMl: 1000,
              totalEffectiveMl: 1000,
              totalXpEarned: 20,
            ),
        todayLogs = todayLogs ?? <core_models.IntakeLog>[];

  @override
  Future<core_models.DailySummaryResponse> getTodaySummary() async {
    getTodaySummaryCalls++;
    return summaryResponse;
  }

  @override
  Future<List<core_models.IntakeLog>> getTodayIntakeLogs() async {
    getTodayLogsCalls++;
    if (onGetTodayLogs != null) {
      return onGetTodayLogs!();
    }
    return List<core_models.IntakeLog>.from(todayLogs);
  }

  @override
  Future<IntakeLogWithAchievements> createIntakeLog({
    required int volumeMl,
    required String liquidType,
    String? temperature,
    String? location,
    String? moodBefore,
    String source = 'manual',
    String? clientLogId,
    DateTime? loggedAt,
  }) async {
    createCalls++;
    if (onCreate != null) {
      return onCreate!(volumeMl, liquidType);
    }
    final now = loggedAt ?? DateTime.now();
    final created = core_models.IntakeLog(
      id: 'srv_$createCalls',
      userId: 'user_1',
      clientLogId: clientLogId,
      volumeMl: volumeMl,
      liquidType: liquidType,
      hydrationFactor: 1.0,
      effectiveVolumeMl: volumeMl,
      xpEarned: 20,
      bonusXp: 0,
      loggedAt: now,
      createdAt: now,
      source: source,
      isValidated: true,
    );
    todayLogs.insert(0, created);
    summaryResponse = core_models.DailySummaryResponse(
      date: summaryResponse.date,
      logCount: summaryResponse.logCount + 1,
      totalVolumeMl: summaryResponse.totalVolumeMl + volumeMl,
      totalEffectiveMl: summaryResponse.totalEffectiveMl + volumeMl,
      totalXpEarned: summaryResponse.totalXpEarned + 20,
    );
    return IntakeLogWithAchievements(
      intakeLog: created,
      achievements: const [],
      levelProgress: LevelProgress(
        currentLevel: 7,
        currentXp: 120,
        xpForNextLevel: 500,
        progressPercent: 24,
        currentStreak: 5,
        longestStreak: 12,
        goalAchievedToday: summaryResponse.totalEffectiveMl >= 2000,
        todayTotalMl: summaryResponse.totalEffectiveMl,
        dailyGoalMl: 2000,
      ),
    );
  }
}

DailySummary buildSummary({
  int currentMl = 1250,
  int goalMl = 2350,
  int logCount = 3,
  int streakDays = 12,
  int currentLevel = 7,
}) {
  final progress = goalMl > 0 ? (currentMl / goalMl).clamp(0.0, 1.0) : 0.0;
  final remaining = (goalMl - currentMl).clamp(0, goalMl);
  return DailySummary(
    dailyGoalMl: goalMl,
    totalEffectiveMl: currentMl,
    logCount: logCount,
    progress: progress,
    remainingMl: remaining,
    streakDays: streakDays,
    xpToday: 60,
    currentLevel: currentLevel,
    location: 'TP.HCM',
    temperatureCelsius: 28.0,
    lastUpdated: DateTime(2026, 5, 10, 14, 0),
  );
}

LevelState buildLevelState({
  int level = 7,
  int xp = 320,
  int nextXp = 500,
  int streak = 12,
}) {
  return LevelState(
    currentLevel: level,
    currentXP: xp,
    nextLevelXP: nextXp,
    achievements: const [],
    avatars: const [],
    selectedAvatarId: 'water_drop',
    isLevelingUp: false,
    totalLogsCount: 25,
    currentStreak: streak,
    totalVolume: 25000,
    daysWithGoal: 12,
  );
}

UserStatsData buildUserStats({
  int level = 7,
  int goalMl = 2350,
  int streak = 12,
  int coins = 1240,
  String levelName = 'Người uống nước',
}) {
  return UserStatsData(
    currentLevel: level,
    totalXp: 1200,
    dailyGoalMl: goalMl,
    currentStreak: streak,
    longestStreak: 20,
    totalLogsCount: 40,
    totalVolumeMl: 45000,
    totalVolumeLiters: 45.0,
    coins: coins,
    levelName: levelName,
  );
}

List<TodayLogEntry> sampleTodayEntries() {
  final base = DateTime(2026, 5, 10, 13, 20);
  return [
    TodayLogEntry(
      id: 'srv_3',
      liquidType: 'water',
      volumeMl: 500,
      loggedAt: base,
    ),
    TodayLogEntry(
      id: 'srv_2',
      liquidType: 'coffee',
      volumeMl: 250,
      loggedAt: base.subtract(const Duration(hours: 2, minutes: 35)),
    ),
    TodayLogEntry(
      id: 'srv_1',
      liquidType: 'tea',
      volumeMl: 500,
      loggedAt: base.subtract(const Duration(hours: 4, minutes: 10)),
    ),
  ];
}

/// Builds a self-contained Home + BottomNav harness for layout, state, and
/// screenshot tests.
Widget buildHomeHarness({
  required Future<DailySummary> Function() summaryLoader,
  AsyncValue<List<TodayLogEntry>>? logsValue,
  UserStatsData? userStats,
  LevelState? levelState,
  WeatherState? weather,
  DateTime Function()? nowProvider,
  bool includeBottomNav = true,
  double textScale = 1.0,
  bool disableAnimations = false,
  EdgeInsets viewPadding = EdgeInsets.zero,
  List<Override> extraOverrides = const [],
}) {
  final effectiveStats = userStats ?? buildUserStats();
  final effectiveLevel = levelState ?? buildLevelState();
  final effectiveLogs =
      logsValue ?? AsyncValue<List<TodayLogEntry>>.data(sampleTodayEntries());

  final overrides = <Override>[
    homeNotifierProvider.overrideWith(() => StubHomeNotifier(summaryLoader)),
    levelNotifierProvider.overrideWith(() => StubLevelNotifier(effectiveLevel)),
    userStatsProvider.overrideWith((ref) async => effectiveStats),
    homeWeatherProvider.overrideWith(
      (ref) async =>
          weather ??
          const WeatherState(
            condition: WeatherCondition.fresh,
            temperatureCelsius: 28,
            locationName: 'TP.HCM',
            confidence: 0.95,
          ),
    ),
    todayIntakeLogsProvider.overrideWith((ref) {
      return effectiveLogs.when(
        data: Future<List<TodayLogEntry>>.value,
        loading: () => Completer<List<TodayLogEntry>>().future,
        error: (e, st) => Future<List<TodayLogEntry>>.error(e, st),
      );
    }),
    ...extraOverrides,
  ];

  final home = HomeScreenRedesign(
    nowProvider: nowProvider ?? () => DateTime(2026, 5, 10, 14, 0),
  );

  final screen = includeBottomNav
      ? Scaffold(
          body: home,
          bottomNavigationBar: WafubiBottomNavBar(
            selectedIndex: 0,
            onMoreRoute: false,
            tabKeys: const [null, null, null, null, null],
            onSelectTab: (_) {},
            onOpenMore: () {},
          ),
        )
      : home;

  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
            viewPadding: viewPadding,
            padding: viewPadding,
          ),
          child: child!,
        );
      },
      home: screen,
    ),
  );
}

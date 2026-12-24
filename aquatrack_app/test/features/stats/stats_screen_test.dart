import 'dart:async';

import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/repositories/stats_repository.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:aquatrack_app/features/stats/providers/stats_provider.dart';
import 'package:aquatrack_app/features/stats/stats_screen_redesign.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';

/// Builds real backend JSON for `GET /stats/goals/progress`.
Map<String, dynamic> buildRealGoalProgressJson({
  int days = 7,
  int goalMl = 2350,
  List<Map<String, dynamic>>? dailyOverride,
}) {
  final start = DateTime(2026, 6, 1); // Monday
  final daily = dailyOverride ??
      List.generate(days, (i) {
        final date = start.add(Duration(days: i));
        final iso =
            '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
        if (days == 7) {
          // 4 achieved, 1 partial, 1 logged 0 ml, 1 no data
          const volumes = [2400, 2350, 1800, 0, 0, 2500, 2450];
          const logCounts = [6, 5, 4, 1, 0, 7, 6];
          final vol = volumes[i];
          final logs = logCounts[i];
          return {
            'date': iso,
            'total_effective_ml': vol,
            'daily_goal_ml': goalMl,
            'progress_percentage': goalMl > 0 ? vol / goalMl * 100 : 0.0,
            'goal_achieved': vol >= goalMl,
            'log_count': logs,
          };
        }
        final vol =
            i % 5 == 0 ? 0 : (i % 3 == 0 ? 1900 : goalMl + (i % 4) * 100);
        final logs = i % 5 == 0 ? 0 : 5;
        return {
          'date': iso,
          'total_effective_ml': vol,
          'daily_goal_ml': goalMl,
          'progress_percentage': goalMl > 0 ? vol / goalMl * 100 : 0.0,
          'goal_achieved': vol >= goalMl,
          'log_count': logs,
        };
      });

  final achieved = daily.where((d) => d['goal_achieved'] == true).length;
  final totalVol = daily.fold<num>(
    0,
    (sum, d) => sum + (d['total_effective_ml'] as num),
  );
  final avg = daily.isEmpty ? 0.0 : totalVol / daily.length;

  return {
    'period': '$days days',
    'goal_info': {
      'daily_goal_ml': goalMl,
      'total_days_analyzed': daily.length,
      'days_achieved': achieved,
      'achievement_rate_percentage':
          daily.isEmpty ? 0.0 : achieved / daily.length * 100.0,
    },
    'averages': {
      'average_daily_intake_ml': avg,
    },
    'daily_data': daily,
  };
}

/// Real backend JSON for `GET /stats/liquid-types`.
Map<String, dynamic> buildRealLiquidTypesJson() {
  return {
    'period': '7 days',
    'totals': {'total_volume_ml': 11500},
    'breakdown': [
      {
        'liquid_type': 'water',
        'total_volume_ml': 8400,
        'total_effective_ml': 8400,
        'log_count': 20,
        'volume_percentage': 73.0,
        'effective_percentage': 75.0,
        'frequency_percentage': 70.0,
      },
      {
        'liquid_type': 'tea',
        'total_volume_ml': 1900,
        'total_effective_ml': 1900,
        'log_count': 5,
        'volume_percentage': 16.5,
        'effective_percentage': 16.0,
        'frequency_percentage': 18.0,
      },
      {
        'liquid_type': 'coffee',
        'total_volume_ml': 1200,
        'total_effective_ml': 1200,
        'log_count': 4,
        'volume_percentage': 10.5,
        'effective_percentage': 9.0,
        'frequency_percentage': 12.0,
      },
    ],
  };
}

/// Real backend JSON for `GET /stats/insights`.
Map<String, dynamic> buildRealInsightsJson() {
  return {
    'insights': [
      {
        'type': 'achievement',
        'title': 'Duy trì đều đặn',
        'message': 'Bạn đã đạt mục tiêu 4 trong 7 ngày gần đây.',
        'priority': 'medium',
      },
      {
        'type': 'suggestion',
        'title': 'Chia nhỏ buổi chiều',
        'message':
            'Thêm một ly 250 ml vào khoảng 15 giờ sẽ giúp hoàn thành sớm hơn.',
        'priority': 'low',
      },
    ],
  };
}

/// Real backend JSON for `GET /stats/dashboard`.
Map<String, dynamic> buildRealDashboardJson({int streak = 5}) {
  return {
    'today': {
      'total_effective_ml': 1800,
      'log_count': 5,
      'total_xp_earned': 150,
      'progress_percentage': 76.6,
      'daily_goal_ml': 2350,
    },
    'week': {
      'total_effective_ml': 11500,
      'log_count': 29,
      'average_daily_ml': 1642.9,
      'days_with_intake': 6,
    },
    'month': {
      'total_effective_ml': 54000,
      'log_count': 130,
      'average_daily_ml': 1800.0,
      'days_with_intake': 24,
    },
    'streaks': {
      'current_streak': streak,
      'longest_streak': 14,
    },
  };
}

class _FakeStatsApiClient implements ApiClient {
  final Future<ApiResponse<Map<String, dynamic>>> Function(
    String endpoint,
    Map<String, dynamic>? queryParams,
  ) onGet;

  _FakeStatsApiClient(this.onGet);

  @override
  Future<ApiResponse<T>> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    T Function(dynamic)? fromJson,
  }) async {
    final res = await onGet(endpoint, queryParams);
    final raw = res.data;
    final parsed = raw != null && fromJson != null ? fromJson(raw) : raw as T?;
    return ApiResponse<T>(
      data: parsed,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StaticProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  _StaticProfileNotifier(this.initial);

  @override
  ProfileState build() => initial;
}

class _StaticStatsNotifier extends StatsNotifier {
  final AsyncValue<StatsData> initial;
  _StaticStatsNotifier(this.initial);

  @override
  Future<StatsData> build() {
    if (initial.isLoading) {
      return Completer<StatsData>().future;
    }
    if (initial.hasError) {
      return Future<StatsData>.error(initial.error!);
    }
    return Future<StatsData>.value(initial.requireValue);
  }
}

StatsData buildSampleStatsData({
  StatsPeriod period = StatsPeriod.week,
  bool liquidsFailed = false,
  bool insightsFailed = false,
  bool streakFailed = false,
}) {
  final goals = GoalProgressResponse.fromJson(
    buildRealGoalProgressJson(days: period.days),
  );
  final liquids = liquidsFailed
      ? null
      : LiquidTypesResponse.fromJson(buildRealLiquidTypesJson());
  final insights = insightsFailed
      ? const <InsightItem>[]
      : InsightsResponse.fromJson(buildRealInsightsJson()).insights;
  final dash = streakFailed
      ? null
      : DashboardStatsResponse.fromJson(buildRealDashboardJson());

  return buildStatsData(
    goals: goals,
    liquids: liquids,
    insights: insights,
    currentStreak: dash?.streaks.currentStreak ?? 0,
    period: period,
    liquidsFailed: liquidsFailed,
    insightsFailed: insightsFailed,
    streakFailed: streakFailed,
  );
}

Widget _wrapScreen({
  required List<Override> overrides,
  double textScale = 1.0,
  bool disableAnimations = true,
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        );
      },
      home: const StatsScreenRedesign(),
    ),
  );
}

void main() {
  const loadedProfile = ProfileState(
    userName: 'Nguyễn Minh',
    selectedAvatar: 'giot_nuoc',
    dailyGoalMl: 2350,
    coins: 1240,
    isLoaded: true,
  );

  const unloadedProfile = ProfileState(
    userName: '',
    selectedAvatar: 'giot_nuoc',
    dailyGoalMl: 0,
    coins: 0,
    isLoaded: false,
  );

  testWidgets(
      'feeds real backend JSON through real StatsNotifier + fromJson and distinguishes no-data vs 0 ml',
      (tester) async {
    final fakeApi = _FakeStatsApiClient((endpoint, params) async {
      final days = (params?['days'] as int?) ?? 7;
      if (endpoint == '/stats/goals/progress') {
        return ApiResponse(
          data: buildRealGoalProgressJson(days: days),
          statusCode: 200,
          message: 'OK',
        );
      }
      if (endpoint == '/stats/liquid-types') {
        return ApiResponse(
          data: buildRealLiquidTypesJson(),
          statusCode: 200,
          message: 'OK',
        );
      }
      if (endpoint == '/stats/insights') {
        return ApiResponse(
          data: buildRealInsightsJson(),
          statusCode: 200,
          message: 'OK',
        );
      }
      if (endpoint == '/stats/dashboard') {
        return ApiResponse(
          data: buildRealDashboardJson(streak: 5),
          statusCode: 200,
          message: 'OK',
        );
      }
      throw const ApiException('Not found', 404);
    });

    await tester.pumpWidget(
      _wrapScreen(
        overrides: [
          statsRepositoryProvider.overrideWithValue(
            StatsRepository(apiClient: fakeApi),
          ),
          profileNotifierProvider.overrideWith(
            () => _StaticProfileNotifier(unloadedProfile),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Lead sentence from real numbers
    expect(find.text('Đạt mục tiêu 4 trong 7 ngày qua.'), findsOneWidget);
    // Goal line label
    expect(find.text('Mục tiêu 2.350 ml'), findsOneWidget);
    // Vietnamese labels, never English "streak" or "AI"
    expect(find.text('Chuỗi ngày'), findsOneWidget);
    expect(find.text('5 ngày'), findsOneWidget);
    expect(find.textContaining('AI'), findsNothing);
    expect(find.textContaining('streak'), findsNothing);
    // Coin badge hidden while profile is not loaded (never shows 0 xu)
    expect(find.text('0 xu'), findsNothing);

    // Tap day 1 (Monday, 2400 ml achieved)
    await tester.tap(find.text('T2'));
    await tester.pump();
    expect(find.text('T2, 01/06: 2.400 / 2.350 ml (102%)'), findsOneWidget);

    // Tap day 4 (Thursday, logged 0 ml with log_count=1)
    await tester.tap(find.text('T5'));
    await tester.pump();
    expect(find.text('T5, 04/06: 0 ml (đã ghi 1 lần)'), findsOneWidget);

    // Tap day 5 (Friday, log_count=0 -> no data, distinct from 0 ml)
    await tester.tap(find.text('T6'));
    await tester.pump();
    expect(find.text('T6, 05/06: Chưa có dữ liệu'), findsOneWidget);

    // Screen-reader semantics exist for individual day columns
    expect(
      find.bySemanticsLabel('T6 ngày 05/06, chưa có dữ liệu'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('T5 ngày 04/06, 0 ml, đã ghi 1 lần'),
      findsOneWidget,
    );

    // Scroll to verify drink types and rule-based insights
    await tester.scrollUntilVisible(
      find.text('Nước lọc'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Nước lọc'), findsOneWidget);
    expect(find.text('8,4 lít, 73%'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Duy trì đều đặn'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Nhận xét'), findsOneWidget);
    expect(find.text('Duy trì đều đặn'), findsOneWidget);
    expect(find.text('Thành tích'), findsOneWidget);
    expect(find.textContaining('AI'), findsNothing);
  });

  testWidgets(
      'supplementary request failures look different from empty data and streak 0',
      (tester) async {
    final fakeApi = _FakeStatsApiClient((endpoint, params) async {
      if (endpoint == '/stats/goals/progress') {
        return ApiResponse(
          data: buildRealGoalProgressJson(days: 7),
          statusCode: 200,
          message: 'OK',
        );
      }
      throw const ApiException('Server error', 500);
    });

    await tester.pumpWidget(
      _wrapScreen(
        overrides: [
          statsRepositoryProvider.overrideWithValue(
            StatsRepository(apiClient: fakeApi),
          ),
          profileNotifierProvider.overrideWith(
            () => _StaticProfileNotifier(loadedProfile),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Streak shows error, NOT "0 ngày"
    expect(find.text('Không tải được'), findsOneWidget);
    expect(find.text('0 ngày'), findsNothing);

    // Drink types and insights show explicit error states with retry
    await tester.scrollUntilVisible(
      find.text('Không tải được thống kê loại đồ uống.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Không tải được thống kê loại đồ uống.'),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.text('Không tải được nhận xét thói quen uống nước.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Không tải được nhận xét thói quen uống nước.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'error state hides raw ApiException and double-tap retry fires once',
      (tester) async {
    var goalsCalls = 0;
    final retryCompleter = Completer<ApiResponse<Map<String, dynamic>>>();

    final fakeApi = _FakeStatsApiClient((endpoint, params) async {
      if (endpoint == '/stats/goals/progress') {
        goalsCalls++;
        if (goalsCalls == 1) {
          throw const ApiException('Internal Server Error', 500);
        }
        return retryCompleter.future;
      }
      return ApiResponse(
        data: buildRealDashboardJson(),
        statusCode: 200,
        message: 'OK',
      );
    });

    await tester.pumpWidget(
      _wrapScreen(
        overrides: [
          statsRepositoryProvider.overrideWithValue(
            StatsRepository(apiClient: fakeApi),
          ),
          profileNotifierProvider.overrideWith(
            () => _StaticProfileNotifier(loadedProfile),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Không tải được thống kê'), findsOneWidget);
    expect(find.textContaining('ApiException'), findsNothing);
    expect(goalsCalls, 1);

    // Rapid double tap on Retry
    await tester.tap(find.text('Thử lại'));
    await tester.tap(find.text('Thử lại'));
    await tester.pump();

    expect(goalsCalls, 2);

    retryCompleter.complete(
      ApiResponse(
        data: buildRealGoalProgressJson(days: 7),
        statusCode: 200,
        message: 'OK',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Đạt mục tiêu 4 trong 7 ngày qua.'), findsOneWidget);
  });

  testWidgets('a bar passes the goal line only when the goal was reached',
      (tester) async {
    Map<String, dynamic> day(int d, int ml) => {
          'date': '2026-06-${d.toString().padLeft(2, '0')}',
          'total_effective_ml': ml,
          'daily_goal_ml': 2350,
          'progress_percentage': ml / 23.5,
          'goal_achieved': ml >= 2350,
          'log_count': 4,
        };
    // Just over, just under, exactly on, and one big day that sets the scale.
    final goals = GoalProgressResponse.fromJson(
      buildRealGoalProgressJson(
        dailyOverride: [day(1, 2400), day(2, 2300), day(3, 2350), day(4, 3600)],
      ),
    );
    final data = buildStatsData(
      goals: goals,
      currentStreak: 1,
      period: StatsPeriod.week,
    );

    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(
        _wrapScreen(
          textScale: scale,
          overrides: [
            statsNotifierProvider
                .overrideWith(() => _StaticStatsNotifier(AsyncData(data))),
            profileNotifierProvider.overrideWith(
              () => _StaticProfileNotifier(loadedProfile),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      double topOf(int d) =>
          tester.getRect(find.byKey(ValueKey('stats_bar_$d'))).top;
      final line = tester.getRect(find.byKey(const Key('stats_goal_line'))).top;

      expect(topOf(1), lessThan(line), reason: '102% at text scale $scale');
      expect(topOf(2), greaterThan(line), reason: '98% at text scale $scale');
      expect(topOf(3), closeTo(line, 0.5), reason: '100% at scale $scale');
      expect(topOf(4), lessThan(topOf(1)));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('the 30-day chart opens at the newest day', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrapScreen(
        overrides: [
          statsNotifierProvider.overrideWith(
            () => _StaticStatsNotifier(
              AsyncData(buildSampleStatsData(period: StatsPeriod.month)),
            ),
          ),
          profileNotifierProvider.overrideWith(
            () => _StaticProfileNotifier(loadedProfile),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final chart = tester.getRect(
      find.byKey(const Key('stats_month_chart_scroll')),
    );
    expect(
      chart.contains(tester.getCenter(find.text('30'))),
      isTrue,
      reason: 'the last day must be visible without scrolling',
    );
    expect(chart.contains(tester.getCenter(find.text('2'))), isFalse);
    expect(find.text('Tổng 30 ngày qua'), findsOneWidget);
  });

  testWidgets('empty state shows clear Vietnamese message', (tester) async {
    const emptyData = StatsData(
      chartData: [],
      averageIntake: 0,
      goalCompletionRate: 0,
      totalLogs: 0,
      streakDays: 0,
      topLiquidType: 'water',
      period: StatsPeriod.week,
    );

    await tester.pumpWidget(
      _wrapScreen(
        overrides: [
          statsNotifierProvider.overrideWith(
            () => _StaticStatsNotifier(const AsyncData(emptyData)),
          ),
          profileNotifierProvider.overrideWith(
            () => _StaticProfileNotifier(loadedProfile),
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.text('Chưa có dữ liệu thống kê'), findsOneWidget);
  });

  testWidgets('month view stays readable at 320 dp with zero overflow',
      (tester) async {
    final monthData = buildSampleStatsData(period: StatsPeriod.month);

    await expectResponsiveMatrix(
      tester,
      sizes: const [Size(320, 568), Size(412, 915)],
      builder: (scale) => _wrapScreen(
        textScale: scale,
        overrides: [
          statsPeriodProvider.overrideWith((ref) => StatsPeriod.month),
          statsNotifierProvider.overrideWith(
            () => _StaticStatsNotifier(AsyncData(monthData)),
          ),
          profileNotifierProvider.overrideWith(
            () => _StaticProfileNotifier(loadedProfile),
          ),
        ],
      ),
    );
  });

  testWidgets('responsive 4x3 layout matrix passes with zero overflow',
      (tester) async {
    final weekData = buildSampleStatsData(period: StatsPeriod.week);

    await expectResponsiveMatrix(
      tester,
      builder: (scale) => _wrapScreen(
        textScale: scale,
        overrides: [
          statsNotifierProvider.overrideWith(
            () => _StaticStatsNotifier(AsyncData(weekData)),
          ),
          profileNotifierProvider.overrideWith(
            () => _StaticProfileNotifier(loadedProfile),
          ),
        ],
      ),
    );
  });

  testWidgets('reduced motion leaves no repeating animations running',
      (tester) async {
    final weekData = buildSampleStatsData(period: StatsPeriod.week);

    await tester.pumpWidget(
      _wrapScreen(
        disableAnimations: true,
        overrides: [
          statsNotifierProvider.overrideWith(
            () => _StaticStatsNotifier(AsyncData(weekData)),
          ),
          profileNotifierProvider.overrideWith(
            () => _StaticProfileNotifier(loadedProfile),
          ),
        ],
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.binding.transientCallbackCount, 0);
  });
}

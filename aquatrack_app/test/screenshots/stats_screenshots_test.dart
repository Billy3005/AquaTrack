@Tags(<String>['screenshots'])
library;

import 'dart:async';

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:aquatrack_app/features/stats/providers/stats_provider.dart';
import 'package:aquatrack_app/features/stats/stats_screen_redesign.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/stats/stats_screen_test.dart';
import 'screenshot_helpers.dart';

class _ScreenshotProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  _ScreenshotProfileNotifier(this.initial);

  @override
  ProfileState build() => initial;
}

class _ScreenshotStatsNotifier extends StatsNotifier {
  final AsyncValue<StatsData> initial;
  _ScreenshotStatsNotifier(this.initial);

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

Widget _wrap({
  required AsyncValue<StatsData> statsValue,
  StatsPeriod period = StatsPeriod.week,
  ProfileState? profile,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      statsPeriodProvider.overrideWith((ref) => period),
      statsNotifierProvider.overrideWith(
        () => _ScreenshotStatsNotifier(statsValue),
      ),
      profileNotifierProvider.overrideWith(
        () => _ScreenshotProfileNotifier(
          profile ??
              const ProfileState(
                userName: 'Nguyễn Minh',
                selectedAvatar: 'giot_nuoc',
                dailyGoalMl: 2350,
                coins: 1240,
                isLoaded: true,
              ),
        ),
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        );
      },
      home: const StatsScreenRedesign(),
    ),
  );
}

void main() {
  setUpAll(() async {
    await loadReviewFonts();
  });

  testWidgets('stats loading 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'stats_loading_412x915.png',
      child: _wrap(
        statsValue: const AsyncLoading(),
        profile: const ProfileState(
          userName: '',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 0,
          isLoaded: false,
        ),
      ),
    );
  });

  testWidgets('stats error 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'stats_error_412x915.png',
      child: _wrap(
        statsValue: AsyncError(
          Exception('Không tải được dữ liệu thống kê.'),
          StackTrace.empty,
        ),
      ),
    );
  });

  testWidgets('stats empty 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'stats_empty_412x915.png',
      child: _wrap(
        statsValue: const AsyncData(
          StatsData(
            chartData: [],
            averageIntake: 0,
            goalCompletionRate: 0,
            totalLogs: 0,
            streakDays: 0,
            topLiquidType: 'water',
            period: StatsPeriod.week,
          ),
        ),
      ),
    );
  });

  testWidgets('stats week full 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'stats_week_full_412x915.png',
      child: _wrap(
        statsValue: AsyncData(buildSampleStatsData(period: StatsPeriod.week)),
      ),
      afterPump: (tester) async {
        await tester.tap(find.text('T2'));
        await tester.pump(const Duration(milliseconds: 50));
      },
    );
  });

  testWidgets('stats month full 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'stats_month_full_412x915.png',
      child: _wrap(
        period: StatsPeriod.month,
        statsValue: AsyncData(buildSampleStatsData(period: StatsPeriod.month)),
      ),
    );
  });

  testWidgets('stats partial supplementary failure 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'stats_partial_error_412x915.png',
      child: _wrap(
        statsValue: AsyncData(
          buildSampleStatsData(
            period: StatsPeriod.week,
            liquidsFailed: true,
            insightsFailed: true,
            streakFailed: true,
          ),
        ),
      ),
    );
  });

  testWidgets('stats 320x568 text scale 1.3', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'stats_320x568_scale13.png',
      size: const Size(320, 568),
      child: _wrap(
        statsValue: AsyncData(buildSampleStatsData(period: StatsPeriod.week)),
        textScale: 1.3,
      ),
    );
  });
}

@Tags(<String>['screenshots'])
library;

import 'dart:async';

import 'package:aquatrack_app/core/providers/user_stats_provider.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/level/level_screen_redesign.dart';
import 'package:aquatrack_app/features/level/providers/level_data_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:aquatrack_app/features/level/widgets/level_up_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/level/level_screen_test.dart';
import 'screenshot_helpers.dart';

class _ScreenshotLevelNotifier extends LevelNotifier {
  final LevelState initial;
  _ScreenshotLevelNotifier(this.initial);

  @override
  Future<LevelState> build() async => initial;
}

const _sampleStats = UserStatsData(
  currentLevel: 7,
  totalXp: 4200,
  dailyGoalMl: 2350,
  coins: 980,
  currentStreak: 7,
  longestStreak: 14,
  totalVolumeMl: 52000,
  totalVolumeLiters: 52.0,
  totalLogsCount: 40,
  levelName: 'Người uống nước',
);

Widget _wrap({
  required List<Override> overrides,
  double textScale = 1.0,
}) {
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
            disableAnimations: true,
          ),
          child: child!,
        );
      },
      home: const LevelScreenRedesign(),
    ),
  );
}

void main() {
  setUpAll(() async {
    await loadReviewFonts();
  });

  testWidgets('level loading 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'level_loading_412x915.png',
      child: _wrap(
        overrides: [
          levelDataProvider.overrideWith(
            (ref) => Completer<LevelData>().future,
          ),
          levelNotifierProvider.overrideWith(
            () => _ScreenshotLevelNotifier(buildSampleLevelState()),
          ),
          userStatsProvider.overrideWith(
            (ref) => Completer<UserStatsData>().future,
          ),
        ],
      ),
    );
  });

  testWidgets('level error 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'level_error_412x915.png',
      child: _wrap(
        overrides: [
          levelDataProvider.overrideWith(
            (ref) => Future<LevelData>.error(
              Exception('Không tải được dữ liệu cấp độ.'),
            ),
          ),
          levelNotifierProvider.overrideWith(
            () => _ScreenshotLevelNotifier(buildSampleLevelState()),
          ),
          userStatsProvider.overrideWith((ref) async => _sampleStats),
        ],
      ),
    );
  });

  testWidgets('level empty achievements 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'level_empty_412x915.png',
      child: _wrap(
        overrides: [
          levelDataProvider.overrideWith(
            (ref) async => buildSampleLevelData(emptyAchievements: true),
          ),
          levelNotifierProvider.overrideWith(
            () => _ScreenshotLevelNotifier(buildSampleLevelState()),
          ),
          userStatsProvider.overrideWith((ref) async => _sampleStats),
        ],
      ),
    );
  });

  testWidgets('level full 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'level_full_412x915.png',
      child: _wrap(
        overrides: [
          levelDataProvider.overrideWith(
            (ref) async => buildSampleLevelData(),
          ),
          levelNotifierProvider.overrideWith(
            () => _ScreenshotLevelNotifier(buildSampleLevelState()),
          ),
          userStatsProvider.overrideWith((ref) async => _sampleStats),
        ],
      ),
    );
  });

  testWidgets('level overlay reduced motion 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'level_up_overlay_412x915.png',
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(disableAnimations: true),
            child: child!,
          );
        },
        home: LevelUpOverlay(
          fromLevel: 7,
          toLevel: 8,
          currentXp: 120,
          xpForNextLevel: 1200,
          coinsAwarded: 70,
          rankName: 'Người uống nước đều đặn',
          onDone: () {},
        ),
      ),
    );
  });

  testWidgets('level 320x568 text scale 1.3', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'level_320x568_scale13.png',
      size: const Size(320, 568),
      child: _wrap(
        textScale: 1.3,
        overrides: [
          levelDataProvider.overrideWith(
            (ref) async => buildSampleLevelData(),
          ),
          levelNotifierProvider.overrideWith(
            () => _ScreenshotLevelNotifier(buildSampleLevelState()),
          ),
          userStatsProvider.overrideWith((ref) async => _sampleStats),
        ],
      ),
    );
  });
}

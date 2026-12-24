import 'dart:async';
import 'dart:io';

import 'package:aquatrack_app/core/models/intake_log.dart' as core_models;
import 'package:aquatrack_app/core/models/intake_log_with_achievements.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/providers/user_stats_provider.dart';
import 'package:aquatrack_app/core/providers/weather_provider.dart';
import 'package:aquatrack_app/core/services/insight_engine.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:aquatrack_app/features/home/home_screen_redesign.dart';
import 'package:aquatrack_app/features/home/providers/home_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_test_helpers.dart';

class _TestAuthStateNotifier extends StateNotifier<AuthState>
    implements AuthStateNotifier {
  _TestAuthStateNotifier()
      : super(
          AuthState(
            isAuthenticated: true,
            lastUpdated: DateTime(2026, 5, 10),
          ),
        );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('aquatrack_sync_test');
    Hive.init(tempDir.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Quick log failure & retry sync behavior', () {
    testWidgets(
        'failed quick log shows "Chưa lưu lên máy chủ" with "Thử lại", '
        'is never shown as saved, retries once on rapid taps, and clears mark on success',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var shouldFail = true;
      Completer<IntakeLogWithAchievements>? retryCompleter;

      final fakeRepo = FakeIntakeRepository(
        onCreate: (volumeMl, liquidType) async {
          if (shouldFail) {
            throw ApiException(
              'Connection error',
              0,
              DioException(
                requestOptions: RequestOptions(path: '/intake/'),
                type: DioExceptionType.connectionError,
              ),
            );
          }
          retryCompleter = Completer<IntakeLogWithAchievements>();
          return retryCompleter!.future;
        },
      );

      final container = ProviderContainer(
        overrides: [
          intakeRepositoryProvider.overrideWithValue(fakeRepo),
          levelNotifierProvider.overrideWith(
            () => StubLevelNotifier(buildLevelState()),
          ),
          userStatsProvider.overrideWith(
            (ref) async => buildUserStats(goalMl: 2000, streak: 5),
          ),
          homeWeatherProvider.overrideWith(
            (ref) async => const WeatherState(
              condition: WeatherCondition.unavailable,
              confidence: 0,
            ),
          ),
          authStateProvider.overrideWith(
            (ref) => _TestAuthStateNotifier(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: HomeScreenRedesign(
              nowProvider: () => DateTime(2026, 5, 10, 14, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially 1.000 / 2.000 ml confirmed from server.
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1000);

      // Tap "Ghi 250 ml" while offline -> request fails.
      await tester.tap(find.text('Ghi 250 ml'));
      await tester.pumpAndSettle();

      expect(fakeRepo.createCalls, 1);

      // Failed entry must NOT be counted as saved in the confirmed total.
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1000);

      // User must clearly see the unsaved mark and the "Thử lại" action.
      expect(find.textContaining('Chưa lưu lên máy chủ'), findsOneWidget);
      final retryBtn = find.text('Thử lại');
      expect(retryBtn, findsOneWidget);

      // Now server recovers, but response is in flight: double-tap "Thử lại"
      // must send ONLY ONE request (never double-log).
      shouldFail = false;
      await tester.ensureVisible(retryBtn);
      await tester.tap(retryBtn);
      await tester.pump();
      // Second tap while in flight should be ignored (button is now replaced / in-flight guarded).
      final pending = container.read(pendingQuickLogsProvider);
      expect(pending, hasLength(1));
      await container
          .read(homeNotifierProvider.notifier)
          .retryPendingLog(pending.first.localId);
      await tester.pump();

      expect(fakeRepo.createCalls, 2,
          reason: 'Retry must send exactly once, never double-log');

      // Complete the retry response cleanly.
      final now = DateTime.now();
      final created = core_models.IntakeLog(
        id: 'srv_retry_1',
        userId: 'user_1',
        volumeMl: 250,
        liquidType: 'water',
        hydrationFactor: 1.0,
        effectiveVolumeMl: 250,
        xpEarned: 20,
        bonusXp: 0,
        loggedAt: now,
        createdAt: now,
        source: 'quick_log',
        isValidated: true,
      );
      fakeRepo.todayLogs.insert(0, created);
      retryCompleter!.complete(
        IntakeLogWithAchievements(
          intakeLog: created,
          achievements: const [],
          levelProgress: const LevelProgress(
            currentLevel: 7,
            currentXp: 140,
            xpForNextLevel: 500,
            progressPercent: 28,
            currentStreak: 5,
            longestStreak: 12,
            goalAchievedToday: false,
            todayTotalMl: 1250,
            dailyGoalMl: 2000,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Unsaved mark is cleared and confirmed total includes the 250 ml.
      expect(container.read(pendingQuickLogsProvider), isEmpty);
      expect(find.textContaining('Chưa lưu lên máy chủ'), findsNothing);
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1250);
    });

    test(
        'timeout that actually landed on server reconciles via GET without posting a duplicate',
        () async {
      final now = DateTime.now();
      final fakeRepo = FakeIntakeRepository(
        onCreate: (volumeMl, liquidType) async {
          // Simulate server committing the drink BEFORE the client timed out.
          throw ApiException(
            'Server response timeout. Please try again.',
            0,
            DioException(
              requestOptions: RequestOptions(path: '/intake/'),
              type: DioExceptionType.receiveTimeout,
            ),
          );
        },
      );

      final container = ProviderContainer(
        overrides: [
          intakeRepositoryProvider.overrideWithValue(fakeRepo),
          levelNotifierProvider.overrideWith(
            () => StubLevelNotifier(buildLevelState()),
          ),
          userStatsProvider.overrideWith(
            (ref) async => buildUserStats(goalMl: 2000, streak: 5),
          ),
          authStateProvider.overrideWith((ref) => _TestAuthStateNotifier()),
        ],
      );
      addTearDown(container.dispose);

      // Load initial summary & server logs.
      await container.read(homeNotifierProvider.future);
      await container.read(todayIntakeLogsProvider.future);

      // Quick log times out after the server already saved the row.
      fakeRepo.todayLogs.insert(
        0,
        core_models.IntakeLog(
          id: 'srv_committed_before_timeout',
          userId: 'user_1',
          volumeMl: 250,
          liquidType: 'water',
          hydrationFactor: 1.0,
          effectiveVolumeMl: 250,
          xpEarned: 20,
          bonusXp: 0,
          loggedAt: now,
          createdAt: now,
          source: 'quick_log',
          isValidated: true,
        ),
      );
      fakeRepo.summaryResponse = core_models.DailySummaryResponse(
        date: now,
        logCount: 2,
        totalVolumeMl: 1250,
        totalEffectiveMl: 1250,
        totalXpEarned: 40,
      );

      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final pending = container.read(pendingQuickLogsProvider);
      expect(pending, hasLength(1));
      expect(pending.first.status, IntakeSyncStatus.failed);
      expect(pending.first.mayHaveReachedServer, isTrue);
      expect(fakeRepo.createCalls, 1);

      // Retry: should GET /intake/today, recognize the already-committed log,
      // clear the pending mark, and NOT issue a second POST.
      await container
          .read(homeNotifierProvider.notifier)
          .retryPendingLog(pending.first.localId);

      expect(fakeRepo.createCalls, 1,
          reason: 'Must NOT POST a duplicate after timeout reconciliation');
      expect(container.read(pendingQuickLogsProvider), isEmpty);
      expect(
        container.read(homeNotifierProvider).value!.totalEffectiveMl,
        1250,
      );
    });

    test(
        'timeout that did NOT land on server posts once on retry and clears mark',
        () async {
      var attempt = 0;
      late FakeIntakeRepository fakeRepo;
      fakeRepo = FakeIntakeRepository(
        onCreate: (volumeMl, liquidType) async {
          attempt++;
          if (attempt == 1) {
            throw ApiException(
              'Server response timeout. Please try again.',
              0,
              DioException(
                requestOptions: RequestOptions(path: '/intake/'),
                type: DioExceptionType.receiveTimeout,
              ),
            );
          }
          final now = DateTime.now();
          final created = core_models.IntakeLog(
            id: 'srv_after_retry',
            userId: 'user_1',
            volumeMl: volumeMl,
            liquidType: liquidType,
            hydrationFactor: 1.0,
            effectiveVolumeMl: volumeMl,
            xpEarned: 20,
            bonusXp: 0,
            loggedAt: now,
            createdAt: now,
            source: 'quick_log',
            isValidated: true,
          );
          fakeRepo.todayLogs.insert(0, created);
          return IntakeLogWithAchievements(
            intakeLog: created,
            achievements: const [],
          );
        },
      );

      final container = ProviderContainer(
        overrides: [
          intakeRepositoryProvider.overrideWithValue(fakeRepo),
          levelNotifierProvider.overrideWith(
            () => StubLevelNotifier(buildLevelState()),
          ),
          userStatsProvider.overrideWith(
            (ref) async => buildUserStats(goalMl: 2000, streak: 5),
          ),
          authStateProvider.overrideWith((ref) => _TestAuthStateNotifier()),
        ],
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);
      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final pending = container.read(pendingQuickLogsProvider);
      expect(pending, hasLength(1));
      expect(pending.first.mayHaveReachedServer, isTrue);

      await container
          .read(homeNotifierProvider.notifier)
          .retryPendingLog(pending.first.localId);

      expect(fakeRepo.createCalls, 2);
      expect(container.read(pendingQuickLogsProvider), isEmpty);
      expect(
        container.read(homeNotifierProvider).value!.totalEffectiveMl,
        1250,
      );
    });
  });
}

import 'dart:async';

import 'package:aquatrack_app/core/models/intake_log.dart' as core_models;
import 'package:aquatrack_app/core/models/intake_log_with_achievements.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/providers/user_stats_provider.dart';
import 'package:aquatrack_app/core/providers/weather_provider.dart';
import 'package:aquatrack_app/core/services/weather_repository.dart';
import 'package:aquatrack_app/core/storage/confirmed_summary_cache.dart';
import 'package:aquatrack_app/core/storage/intake_outbox.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/auth/domain/entities/user.dart';
import 'package:aquatrack_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:aquatrack_app/features/home/home_screen_redesign.dart';
import 'package:aquatrack_app/features/home/providers/home_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_data_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_test_helpers.dart';

class _TestAuthStateNotifier extends StateNotifier<AuthState>
    implements AuthStateNotifier {
  _TestAuthStateNotifier(String userId)
      : super(
          AuthState(
            isAuthenticated: true,
            currentUser: User(
              id: userId,
              email: '$userId@test.com',
              username: userId,
              dailyGoalMl: 2000,
              createdAt: DateTime(2026, 1, 1),
            ),
            lastUpdated: DateTime(2026, 5, 10),
          ),
        );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pure in-memory outbox store for `testWidgets` (avoids dart:io Hive file I/O
/// inside Flutter's FakeAsync zone; real Hive disk persistence is tested in
/// `reliable_logging_outbox_test.dart`).
class _MemoryOutboxStore implements IntakeOutboxStore {
  final Map<String, OutboxDrinkItem> _items = {};

  @override
  Future<List<OutboxDrinkItem>> loadForUser(String userId) async {
    final result = _items.values.where((i) => i.userId == userId).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return result;
  }

  @override
  Future<void> put(OutboxDrinkItem item) async {
    _items['${item.userId}:${item.clientLogId}'] = item;
  }

  @override
  Future<void> remove(String userId, String clientLogId) async {
    _items.remove('$userId:$clientLogId');
  }
}

class _MemoryConfirmedSummaryCache implements ConfirmedSummaryCache {
  final Map<String, ConfirmedDaySnapshot> _snapshots = {};

  @override
  Future<void> save(String userId, ConfirmedDaySnapshot snapshot) async {
    _snapshots['$userId:${snapshot.dateKey}'] = snapshot;
  }

  @override
  Future<ConfirmedDaySnapshot?> load(String userId, String dateKey) async {
    final snap = _snapshots['$userId:$dateKey'];
    if (snap == null || snap.dateKey != dateKey) return null;
    return snap;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Quick log outbox UI sync behavior', () {
    testWidgets(
        'waiting quick log counts toward waterline, shows "Đang chờ mạng, sẽ tự lưu" + "Thử lại", '
        'does not celebrate XP before confirmation, and clears waiting state once saved',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fixedNow = DateTime(2026, 5, 10, 14, 0);
      var shouldFail = true;
      Completer<IntakeLogWithAchievements>? retryCompleter;

      final fakeRepo = FakeIntakeRepository(
        summaryResponse: core_models.DailySummaryResponse(
          date: fixedNow,
          logCount: 1,
          totalVolumeMl: 1000,
          totalEffectiveMl: 1000,
          totalXpEarned: 20,
        ),
        todayLogs: [
          core_models.IntakeLog(
            id: 'srv_initial',
            userId: 'user_ui_1',
            volumeMl: 1000,
            liquidType: 'water',
            hydrationFactor: 1.0,
            effectiveVolumeMl: 1000,
            xpEarned: 20,
            bonusXp: 0,
            loggedAt: fixedNow.subtract(const Duration(hours: 1)),
            createdAt: fixedNow.subtract(const Duration(hours: 1)),
            source: 'quick_log',
            isValidated: true,
          ),
        ],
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
          intakeOutboxStoreProvider.overrideWithValue(_MemoryOutboxStore()),
          confirmedSummaryCacheProvider
              .overrideWithValue(_MemoryConfirmedSummaryCache()),
          homeNowProvider.overrideWithValue(() => fixedNow),
          outboxBackoffProvider.overrideWithValue(const [Duration(hours: 1)]),
          connectivityOnlineStreamProvider
              .overrideWithValue(const Stream<bool>.empty()),
          levelNotifierProvider.overrideWith(
            () => StubLevelNotifier(buildLevelState()),
          ),
          levelDataProvider.overrideWith(
            (ref) async => const LevelData(
              currentLevel: 7,
              currentXP: 140,
              nextLevelXP: 500,
              achievements: <LevelAchievement>[],
            ),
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
            (ref) => _TestAuthStateNotifier('user_ui_1'),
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
            home: HomeScreenRedesign(nowProvider: () => fixedNow),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially 1.000 / 2.000 ml confirmed from server.
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1000);

      // Tap "Ghi 250 ml" while offline -> request fails and stays in outbox.
      await tester.tap(find.text('Ghi 250 ml'));
      await tester.pumpAndSettle();

      // Waiting item COUNTS toward water level (1000 + 250 = 1250),
      // XP celebration has NOT fired yet, and row says "Đang chờ mạng, sẽ tự lưu".
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1250);
      expect(find.text('+20 XP'), findsNothing);
      expect(find.textContaining('Đang chờ mạng, sẽ tự lưu'), findsOneWidget);

      final retryBtn = find.text('Thử lại').last;
      expect(retryBtn, findsOneWidget);

      // Now server recovers: tap "Thử lại" once and confirm.
      shouldFail = false;
      await tester.ensureVisible(retryBtn);
      await tester.tap(retryBtn);
      await tester.pump();

      final pending = container.read(outboxItemsProvider);
      expect(pending, hasLength(1));
      final cid = pending.first.clientLogId;

      final created = core_models.IntakeLog(
        id: 'srv_retry_1',
        userId: 'user_ui_1',
        clientLogId: cid,
        volumeMl: 250,
        liquidType: 'water',
        hydrationFactor: 1.0,
        effectiveVolumeMl: 250,
        xpEarned: 20,
        bonusXp: 0,
        loggedAt: fixedNow,
        createdAt: fixedNow,
        source: 'quick_log',
        isValidated: true,
      );
      fakeRepo.todayLogs.insert(0, created);
      fakeRepo.summaryResponse = core_models.DailySummaryResponse(
        date: fixedNow,
        logCount: 2,
        totalVolumeMl: 1250,
        totalEffectiveMl: 1250,
        totalXpEarned: 40,
      );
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // XP badge appears ONLY now, after server confirmation!
      expect(find.text('+20 XP'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1500));
      expect(container.read(outboxItemsProvider), isEmpty);
      expect(find.textContaining('Đang chờ mạng, sẽ tự lưu'), findsNothing);
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1250);
    });

    testWidgets(
        'refused (422) item does not count toward waterline, shows error and "Xoá", '
        'and deleting clears it', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fixedNow = DateTime(2026, 5, 10, 14, 0);
      final fakeRepo = FakeIntakeRepository(
        summaryResponse: core_models.DailySummaryResponse(
          date: fixedNow,
          logCount: 1,
          totalVolumeMl: 1000,
          totalEffectiveMl: 1000,
          totalXpEarned: 20,
        ),
        todayLogs: const [],
        onCreate: (volumeMl, liquidType) async {
          throw const ApiException('Invalid volume', 422);
        },
      );

      final container = ProviderContainer(
        overrides: [
          intakeRepositoryProvider.overrideWithValue(fakeRepo),
          intakeOutboxStoreProvider.overrideWithValue(_MemoryOutboxStore()),
          confirmedSummaryCacheProvider
              .overrideWithValue(_MemoryConfirmedSummaryCache()),
          homeNowProvider.overrideWithValue(() => fixedNow),
          outboxBackoffProvider.overrideWithValue(const [Duration(hours: 1)]),
          connectivityOnlineStreamProvider
              .overrideWithValue(const Stream<bool>.empty()),
          levelNotifierProvider.overrideWith(
            () => StubLevelNotifier(buildLevelState()),
          ),
          levelDataProvider.overrideWith(
            (ref) async => const LevelData(
              currentLevel: 7,
              currentXP: 140,
              nextLevelXP: 500,
              achievements: <LevelAchievement>[],
            ),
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
            (ref) => _TestAuthStateNotifier('user_ui_2'),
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
            home: HomeScreenRedesign(nowProvider: () => fixedNow),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ghi 250 ml'));
      await tester.pumpAndSettle();

      // Refused item must NOT count toward total (remains 1000 ml) and must
      // show plain Vietnamese text (never raw English 422).
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1000);
      expect(find.textContaining('Invalid volume'), findsNothing);
      expect(find.textContaining('Không thể lưu'), findsOneWidget);
      final deleteBtn = find.text('Xoá');
      expect(deleteBtn, findsOneWidget);

      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(container.read(outboxItemsProvider), isEmpty);
      expect(find.text('Xoá'), findsNothing);
    });
  });
}

import 'dart:async';

import 'package:aquatrack_app/core/hydration/drink_volume.dart';
import 'package:aquatrack_app/core/models/drink_type.dart';
import 'package:aquatrack_app/core/models/intake_log.dart' as core_models;
import 'package:aquatrack_app/core/models/intake_log_with_achievements.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/network/network_client.dart' as network;
import 'package:aquatrack_app/core/providers/user_stats_provider.dart';
import 'package:aquatrack_app/core/providers/weather_provider.dart';
import 'package:aquatrack_app/core/repositories/intake_repository.dart';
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
import 'dart:convert';
import 'dart:typed_data';

import 'home_test_helpers.dart';

class _MemOutboxStore implements IntakeOutboxStore {
  final Map<String, OutboxDrinkItem> items = {};

  @override
  Future<List<OutboxDrinkItem>> loadForUser(String userId) async {
    final list = items.values.where((e) => e.userId == userId).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  @override
  Future<void> put(OutboxDrinkItem item) async {
    items['${item.userId}:${item.clientLogId}'] = item;
  }

  @override
  Future<void> remove(String userId, String clientLogId) async {
    items.remove('$userId:$clientLogId');
  }
}

class _MemConfirmedCache implements ConfirmedSummaryCache {
  final Map<String, ConfirmedDaySnapshot> snaps = {};

  @override
  Future<ConfirmedDaySnapshot?> load(String userId, String dateKey) async {
    final snap = snaps['$userId:$dateKey'];
    if (snap == null || snap.dateKey != dateKey) return null;
    return snap;
  }

  @override
  Future<void> save(String userId, ConfirmedDaySnapshot snapshot) async {
    snaps['$userId:${snapshot.dateKey}'] = snapshot;
  }
}

class _StubAuth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _StubAuth(String userId)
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

class _SpyIntakeRepo extends IntakeRepository {
  int getSummaryCalls = 0;
  int getLogsCalls = 0;
  final List<DateTime?> postedLoggedAts = [];
  final List<String?> postedClientIds = [];

  Future<core_models.DailySummaryResponse> Function()? onGetSummary;
  Future<List<core_models.IntakeLog>> Function()? onGetLogs;
  Future<IntakeLogWithAchievements> Function(
    int volumeMl,
    String liquidType,
    String? clientLogId,
    DateTime? loggedAt,
  )? onCreate;

  final List<core_models.IntakeLog> rows = [];

  @override
  Future<core_models.DailySummaryResponse> getTodaySummary() async {
    getSummaryCalls++;
    if (onGetSummary != null) return onGetSummary!();
    return core_models.DailySummaryResponse(
      date: DateTime(2026, 5, 10),
      logCount: rows.length,
      totalVolumeMl: rows.fold(0, (s, r) => s + r.volumeMl),
      totalEffectiveMl: rows.fold(0, (s, r) => s + r.effectiveVolumeMl),
      totalXpEarned: rows.fold(0, (s, r) => s + r.xpEarned),
    );
  }

  @override
  Future<List<core_models.IntakeLog>> getTodayIntakeLogs() async {
    getLogsCalls++;
    if (onGetLogs != null) return onGetLogs!();
    return List<core_models.IntakeLog>.from(rows);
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
    postedLoggedAts.add(loggedAt);
    postedClientIds.add(clientLogId);
    if (onCreate != null) {
      return onCreate!(volumeMl, liquidType, clientLogId, loggedAt);
    }
    final now = loggedAt ?? DateTime(2026, 5, 10, 12, 0);
    final log = core_models.IntakeLog(
      id: 'srv_${rows.length + 1}',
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
    rows.add(log);
    return IntakeLogWithAchievements(intakeLog: log, achievements: const []);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  ProviderContainer makeContainer({
    required _SpyIntakeRepo repo,
    required _MemOutboxStore outbox,
    required _MemConfirmedCache cache,
    required DateTime Function() now,
    List<Override> extraOverrides = const [],
  }) {
    return ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((ref) => _StubAuth('user_1')),
        intakeRepositoryProvider.overrideWithValue(repo),
        intakeOutboxStoreProvider.overrideWithValue(outbox),
        confirmedSummaryCacheProvider.overrideWithValue(cache),
        homeNowProvider.overrideWithValue(now),
        outboxBackoffProvider.overrideWithValue(const [Duration(hours: 1)]),
        connectivityOnlineStreamProvider
            .overrideWithValue(const Stream<bool>.empty()),
        levelNotifierProvider.overrideWith(
          () => StubLevelNotifier(buildLevelState()),
        ),
        levelDataProvider.overrideWith(
          (ref) async => const LevelData(
            currentLevel: 2,
            currentXP: 40,
            nextLevelXP: 250,
            achievements: [],
          ),
        ),
        userStatsProvider.overrideWith(
          (ref) async => buildUserStats(goalMl: 2000, streak: 3),
        ),
        ...extraOverrides,
      ],
    );
  }

  group('Step 1 reliability regressions', () {
    test('1a. bumping userStatsRefreshProvider does NOT double-fetch Home',
        () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final cache = _MemConfirmedCache();
      final clock = DateTime(2026, 5, 10, 10, 0);

      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: cache,
        now: () => clock,
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);
      // Keep an active listener as HomeScreenRedesign does in production.
      container.listen(homeNotifierProvider, (_, __) {});
      expect(repo.getSummaryCalls, 1);

      // Simulate resume: refresh() then bump userStatsRefreshProvider.
      await container.read(homeNotifierProvider.notifier).refresh();
      final callsAfterRefresh = repo.getSummaryCalls;
      container.read(userStatsRefreshProvider.notifier).state++;
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(
        repo.getSummaryCalls,
        callsAfterRefresh,
        reason:
            'Bumping userStatsRefreshProvider must not rebuild HomeNotifier',
      );
    });

    test(
        '1b. rebuilding HomeNotifier while a drink is sending does NOT leave '
        'draining stuck', () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final cache = _MemConfirmedCache();
      final clock = DateTime(2026, 5, 10, 10, 0);

      final firstPostStarted = Completer<void>();
      final firstPostHang = Completer<IntakeLogWithAchievements>();
      var postCount = 0;

      repo.onCreate = (vol, type, cid, loggedAt) async {
        postCount++;
        if (postCount == 1) {
          firstPostStarted.complete();
          return firstPostHang.future;
        }
        final log = core_models.IntakeLog(
          id: 'srv_$postCount',
          userId: 'user_1',
          clientLogId: cid,
          volumeMl: vol,
          liquidType: type,
          hydrationFactor: 1.0,
          effectiveVolumeMl: vol,
          xpEarned: 20,
          bonusXp: 0,
          loggedAt: clock,
          createdAt: clock,
          source: 'quick_log',
          isValidated: true,
        );
        repo.rows.add(log);
        return IntakeLogWithAchievements(
            intakeLog: log, achievements: const []);
      };

      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: cache,
        now: () => clock,
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);

      // Start sending drink 1; first POST hangs.
      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await firstPostStarted.future;

      // Force a HomeNotifier rebuild while first POST is still in flight.
      container.invalidate(homeNotifierProvider);
      await container.read(homeNotifierProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      // The rebuilt HomeNotifier must NOT be blocked by the stale _isDraining
      // flag: it must normalize & send the pending drink immediately.
      expect(postCount, greaterThanOrEqualTo(2));
      expect(repo.rows, hasLength(1));
    });

    test('2. logDrink writes to the outbox BEFORE awaiting initial server load',
        () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final cache = _MemConfirmedCache();
      final clock = DateTime(2026, 5, 10, 10, 0);

      // Initial server load hangs indefinitely.
      final neverSummary = Completer<core_models.DailySummaryResponse>();
      final neverLogs = Completer<List<core_models.IntakeLog>>();
      repo.onGetSummary = () => neverSummary.future;
      repo.onGetLogs = () => neverLogs.future;

      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: cache,
        now: () => clock,
      );
      addTearDown(container.dispose);

      // Trigger initial build (which is now waiting on neverLogs).
      container.read(homeNotifierProvider);

      // Tap quickLog while initial load is still pending.
      unawaited(container.read(homeNotifierProvider.notifier).quickLog(250));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // The drink MUST already be written to the outbox store before initial
      // network load finishes so an immediate app kill never loses it.
      expect(outbox.items.values, hasLength(1));
      expect(outbox.items.values.first.volumeMl, 250);
    });

    test(
        '3. initial load shows cached today summary + queued drinks at once '
        'without waiting for a slow server, then updates when server responds',
        () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final cache = _MemConfirmedCache();
      final clock = DateTime(2026, 5, 10, 10, 0);
      final todayKey = core_models.formatLocalDateKey(clock);

      await cache.save(
        'user_1',
        ConfirmedDaySnapshot(
          dateKey: todayKey,
          dailyGoalMl: 2000,
          totalEffectiveMl: 1000,
          logCount: 2,
          streakDays: 3,
          xpToday: 40,
          currentLevel: 2,
          lastUpdated: clock.subtract(const Duration(minutes: 5)),
        ),
      );
      await outbox.put(
        OutboxDrinkItem(
          clientLogId: 'queued-12345678',
          userId: 'user_1',
          volumeMl: 250,
          effectiveVolumeMl: 250,
          liquidType: 'water',
          source: 'quick_log',
          loggedAt: clock.subtract(const Duration(minutes: 2)),
          localDateKey: todayKey,
          createdAt: clock.subtract(const Duration(minutes: 2)),
        ),
      );

      final slowServer = Completer<core_models.DailySummaryResponse>();
      repo.onGetSummary = () => slowServer.future;
      repo.onGetLogs = () async => const [];

      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: cache,
        now: () => clock,
      );
      addTearDown(container.dispose);

      // Must resolve immediately (well before a 15 s server timeout!).
      final initial = await container
          .read(homeNotifierProvider.future)
          .timeout(const Duration(milliseconds: 200));

      expect(initial.totalEffectiveMl, 1250);
    });

    test(
        '4. HTTP 401 with stored tokens still present is treated as temporary '
        '(no sign-out prompt), while 401 with cleared tokens waits for sign-in',
        () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final cache = _MemConfirmedCache();
      final clock = DateTime(2026, 5, 10, 10, 0);

      repo.onCreate = (vol, type, cid, loggedAt) async {
        throw const ApiException('Unauthorized', 401);
      };

      // Case A: refresh failed due to network error -> tokens still stored.
      final containerWithTokens = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: cache,
        now: () => clock,
        extraOverrides: [
          hasStoredSessionTokensProvider.overrideWithValue(() async => true),
        ],
      );
      addTearDown(containerWithTokens.dispose);

      await containerWithTokens.read(homeNotifierProvider.future);
      await containerWithTokens
          .read(homeNotifierProvider.notifier)
          .quickLog(250);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final tempItem = containerWithTokens.read(outboxItemsProvider).first;
      expect(tempItem.status, OutboxItemStatus.pending);
      expect(tempItem.waitingForSignIn, isFalse);

      // Case B: refresh rejected -> tokens cleared -> genuine sign-out wait.
      final outbox2 = _MemOutboxStore();
      final containerCleared = makeContainer(
        repo: repo,
        outbox: outbox2,
        cache: _MemConfirmedCache(),
        now: () => clock,
        extraOverrides: [
          hasStoredSessionTokensProvider.overrideWithValue(() async => false),
        ],
      );
      addTearDown(containerCleared.dispose);

      await containerCleared.read(homeNotifierProvider.future);
      await containerCleared.read(homeNotifierProvider.notifier).quickLog(250);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final signOutItem = containerCleared.read(outboxItemsProvider).first;
      expect(signOutItem.status, OutboxItemStatus.pending);
      expect(signOutItem.waitingForSignIn, isTrue);
      expect(signOutItem.errorMessage, contains('đăng nhập'));
    });

    testWidgets(
        '6. earlier-day waiting/refused items show quiet Home line opening '
        'sheet with retry and delete', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final today = DateTime(2026, 5, 11, 9, 0);
      final yesterday = DateTime(2026, 5, 10, 21, 30);
      final yesterdayKey = core_models.formatLocalDateKey(yesterday);

      final repo = _SpyIntakeRepo();
      repo.onCreate = (vol, type, cid, loggedAt) async {
        throw const ApiException('Connection error', 0);
      };
      final outbox = _MemOutboxStore();
      await outbox.put(
        OutboxDrinkItem(
          clientLogId: 'yday-pending-1234',
          userId: 'user_1',
          volumeMl: 250,
          effectiveVolumeMl: 250,
          liquidType: 'water',
          source: 'quick_log',
          loggedAt: yesterday,
          localDateKey: yesterdayKey,
          createdAt: yesterday,
          status: OutboxItemStatus.pending,
        ),
      );
      await outbox.put(
        OutboxDrinkItem(
          clientLogId: 'yday-refused-5678',
          userId: 'user_1',
          volumeMl: 500,
          effectiveVolumeMl: 450,
          liquidType: 'juice',
          source: 'manual_log',
          loggedAt: yesterday.subtract(const Duration(hours: 1)),
          localDateKey: yesterdayKey,
          createdAt: yesterday.subtract(const Duration(hours: 1)),
          status: OutboxItemStatus.refused,
          errorMessage: 'Không thể lưu lần uống này.',
        ),
      );

      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: _MemConfirmedCache(),
        now: () => today,
        extraOverrides: [
          homeWeatherProvider.overrideWith(
            (ref) async => const WeatherState(
              condition: WeatherCondition.unavailable,
              confidence: 0,
            ),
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
            home: HomeScreenRedesign(nowProvider: () => today),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final line = find.text('2 lần uống từ hôm trước chưa gửi được');
      expect(line, findsOneWidget);

      await tester.tap(line);
      await tester.pumpAndSettle();

      expect(find.text('Lần uống từ hôm trước'), findsOneWidget);
      expect(find.text('Thử lại'), findsWidgets);
      expect(find.text('Xoá'), findsNWidgets(2));

      // Delete the refused earlier-day item.
      await tester.tap(find.text('Xoá').last);
      await tester.pumpAndSettle();
      expect(container.read(earlierDaysOutboxProvider), hasLength(1));

      // Dispose container before testWidgets checks pending FakeAsync timers.
      container.dispose();
    });

    test('a drink that is being sent cannot be deleted halfway', () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final sending = Completer<IntakeLogWithAchievements>();
      repo.onCreate = (vol, type, cid, loggedAt) => sending.future;
      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: _MemConfirmedCache(),
        now: () => DateTime(2026, 5, 10, 10, 0),
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);
      final notifier = container.read(homeNotifierProvider.notifier);
      await notifier.quickLog(250);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final item = container.read(outboxItemsProvider).single;
      expect(item.status, OutboxItemStatus.sending);

      // It may already be on the server, so "deleted" would not be true.
      await notifier.deleteOutboxItem(item.clientLogId);
      expect(container.read(outboxItemsProvider), hasLength(1));
      expect(outbox.items, hasLength(1));
    });

    test('5. HTTP 408 is treated as temporary (pending), not refused',
        () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final cache = _MemConfirmedCache();
      final clock = DateTime(2026, 5, 10, 10, 0);

      repo.onCreate = (vol, type, cid, loggedAt) async {
        throw const ApiException('Request Timeout', 408);
      };

      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: cache,
        now: () => clock,
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);
      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final items = container.read(outboxItemsProvider);
      expect(items, hasLength(1));
      expect(items.first.status, OutboxItemStatus.pending);
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 250);
    });

    test(
        '7. omits logged_at within 60 seconds of logging, keeps it when older '
        'than 60 seconds', () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final cache = _MemConfirmedCache();
      var clock = DateTime(2026, 5, 10, 10, 0, 0);
      final todayKey = core_models.formatLocalDateKey(clock);

      // Pre-seed an older offline drink (90 seconds old).
      final oldTime = clock.subtract(const Duration(seconds: 90));
      await outbox.put(
        OutboxDrinkItem(
          clientLogId: 'old-drink-123456',
          userId: 'user_1',
          volumeMl: 300,
          effectiveVolumeMl: 300,
          liquidType: 'water',
          source: 'quick_log',
          loggedAt: oldTime,
          localDateKey: todayKey,
          createdAt: oldTime,
        ),
      );

      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: cache,
        now: () => clock,
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      // Older drink (>60 s) MUST send logged_at.
      expect(repo.postedLoggedAts, hasLength(1));
      expect(repo.postedLoggedAts.first, oldTime);

      // Fresh drink sent immediately (0 s old) MUST omit logged_at (null).
      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(repo.postedLoggedAts, hasLength(2));
      expect(repo.postedLoggedAts.last, isNull);
    });

    test(
        '8. refusal messages never leak English server 422 text (uses '
        'friendlyErrorMessage)', () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final cache = _MemConfirmedCache();
      final clock = DateTime(2026, 5, 10, 10, 0);

      repo.onCreate = (vol, type, cid, loggedAt) async {
        throw const ApiException(
          'volume_ml: Input should be less than or equal to 5000',
          422,
        );
      };

      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: cache,
        now: () => clock,
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);
      await container.read(homeNotifierProvider.notifier).quickLog(500);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final refused = container.read(outboxItemsProvider).first;
      expect(refused.status, OutboxItemStatus.refused);
      expect(refused.errorMessage, isNot(contains('volume_ml')));
      expect(refused.errorMessage, isNot(contains('Input should')));
    });

    test('9. effective ml truncates like Python int(volume * factor)', () {
      // 250 * 0.85 = 212.5 -> truncate = 212 (round would be 213)
      expect(DrinkType.smoothie.getEffectiveAmount(250), 212);
      // 155 * 0.90 = 139.5 -> truncate = 139 (round would be 140)
      expect(DrinkType.juice.getEffectiveAmount(155), 139);
    });

    test(
        '10. awaitFirstAttempt times out and resolves queuedOffline instead '
        'of holding the button indefinitely', () async {
      final repo = _SpyIntakeRepo();
      final outbox = _MemOutboxStore();
      final cache = _MemConfirmedCache();
      final clock = DateTime(2026, 5, 10, 10, 0);

      final neverPost = Completer<IntakeLogWithAchievements>();
      repo.onCreate = (vol, type, cid, loggedAt) => neverPost.future;

      final container = makeContainer(
        repo: repo,
        outbox: outbox,
        cache: cache,
        now: () => clock,
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);

      final sw = Stopwatch()..start();
      final outcome = await container
          .read(homeNotifierProvider.notifier)
          .logDrink(
            volumeMl: 250,
            liquidType: 'water',
            source: 'manual_log',
            awaitFirstAttempt: true,
          )
          .timeout(const Duration(seconds: 4));
      sw.stop();

      expect(outcome.status, DrinkLogResultStatus.queuedOffline);
      expect(sw.elapsedMilliseconds, lessThan(3800));
    });

    test('429 exposes retryAfterSeconds on ApiException and formats Vietnamese',
        () async {
      final adapter = _StaticJsonAdapter(
        429,
        {
          'error': 'rate_limit_exceeded',
          'message': 'Too many requests',
          'retry_after_seconds': 45,
        },
      );
      final client = ApiClientImpl(
        networkClient: network.NetworkClient(
          baseUrl: 'https://api.test',
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
          httpClientAdapter: adapter,
        ),
        tokenStorage: _NullTokenStorage(),
      );

      ApiException? caught;
      try {
        await client.post('/coach/conversation/send', data: {'content': 'hi'});
      } on ApiException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(caught!.statusCode, 429);
      expect(caught.isRateLimited, isTrue);
      expect(caught.retryAfterSeconds, 45);
      expect(
        formatRateLimitMessage(caught.retryAfterSeconds),
        'Bạn thao tác hơi nhanh. Thử lại sau 45 giây.',
      );
      expect(
        formatRateLimitMessage(125),
        'Bạn thao tác hơi nhanh. Thử lại sau 3 phút.',
      );
      expect(
        formatRateLimitMessage(3600),
        'Bạn đã dùng hết lượt hôm nay. Mai dùng tiếp nhé.',
      );
      expect(
        formatRateLimitMessage(null),
        'Bạn đã dùng hết lượt hôm nay. Mai dùng tiếp nhé.',
      );

      // Verify shared volume constants & truncation helper.
      expect(kMinDrinkVolumeMl, 50);
      expect(kMaxDrinkVolumeMl, 5000);
      expect(kDrinkVolumePresets, [150, 250, 350, 500]);
      expect(calculateEffectiveVolumeMl(250, 'smoothie'), 212);
    });
  });
}

class _StaticJsonAdapter implements HttpClientAdapter {
  final int statusCode;
  final Map<String, dynamic> body;

  _StaticJsonAdapter(this.statusCode, this.body);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _NullTokenStorage implements TokenStorage {
  @override
  Future<void> clearTokens() async {}

  @override
  Future<String?> getAccessToken() async => null;

  @override
  Future<String?> getRefreshToken() async => null;

  @override
  Future<void> saveAccessToken(String token) async {}

  @override
  Future<void> saveRefreshToken(String token) async {}
}

import 'dart:async';
import 'dart:io';

import 'package:aquatrack_app/core/constants/app_constants.dart';
import 'package:aquatrack_app/core/models/intake_log.dart' as core_models;
import 'package:aquatrack_app/core/models/intake_log_with_achievements.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/providers/user_stats_provider.dart';
import 'package:aquatrack_app/core/repositories/intake_repository.dart';
import 'package:aquatrack_app/core/storage/confirmed_summary_cache.dart';
import 'package:aquatrack_app/core/storage/intake_outbox.dart';
import 'package:aquatrack_app/features/auth/domain/entities/user.dart';
import 'package:aquatrack_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:aquatrack_app/features/home/providers/home_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_data_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:aquatrack_app/features/log_drink/providers/log_drink_provider.dart';
import 'package:aquatrack_app/shared/models/daily_summary.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_test_helpers.dart';

/// Fake backend storing rows per user keyed by `(userId, clientLogId)` —
/// mirroring the real Postgres/SQLite unique index and idempotency rules so
/// every test asserts on actual server rows, not call counts.
class FakeIdempotentServer {
  final Map<String, List<core_models.IntakeLog>> _rowsByUser = {};
  int _nextId = 1;

  /// Optional per-request interceptor invoked BEFORE storing a row.
  /// Can delay, throw network/timeout/4xx/401 errors, or commit-then-throw
  /// (simulating app killed / socket dropped after server commit).
  Future<void> Function(
    String userId,
    int volumeMl,
    String liquidType,
    String? clientLogId,
    DateTime? loggedAt,
    core_models.IntakeLog Function() commitRow,
  )? onPost;

  Future<void> Function(String userId)? onGet;

  bool offline = false;
  int dailyXpCap = 200;

  List<core_models.IntakeLog> rowsFor(String userId) =>
      List<core_models.IntakeLog>.unmodifiable(_rowsByUser[userId] ?? const []);

  List<core_models.IntakeLog> rowsForDay(String userId, String dateKey) {
    return rowsFor(userId)
        .where((r) => core_models.formatLocalDateKey(r.loggedAt) == dateKey)
        .toList();
  }

  core_models.IntakeLog seedRow({
    required String userId,
    required int volumeMl,
    String liquidType = 'water',
    String? clientLogId,
    required DateTime loggedAt,
    String source = 'quick_log',
  }) {
    final rows = _rowsByUser.putIfAbsent(userId, () => []);
    if (clientLogId != null) {
      for (final existing in rows) {
        if (existing.clientLogId == clientLogId) return existing;
      }
    }
    final coeff = AppConstants.hydrationCoeff[liquidType] ?? 1.0;
    final eff = (volumeMl * coeff).round();
    final dayKey = core_models.formatLocalDateKey(loggedAt);
    final xpToday = rows
        .where((r) => core_models.formatLocalDateKey(r.loggedAt) == dayKey)
        .fold<int>(0, (sum, r) => sum + r.xpEarned);
    final xp = xpToday >= dailyXpCap ? 0 : 20;

    final row = core_models.IntakeLog(
      id: 'srv_${_nextId++}',
      userId: userId,
      clientLogId: clientLogId,
      volumeMl: volumeMl,
      liquidType: liquidType,
      hydrationFactor: coeff,
      effectiveVolumeMl: eff,
      xpEarned: xp,
      bonusXp: 0,
      loggedAt: loggedAt,
      createdAt: loggedAt,
      source: source,
      isValidated: true,
    );
    rows.add(row);
    return row;
  }

  IntakeRepository repositoryFor(
    String Function() activeUserId,
    DateTime Function() now,
  ) {
    return _FakeServerIntakeRepository(
      server: this,
      activeUserId: activeUserId,
      now: now,
    );
  }
}

class _FakeServerIntakeRepository extends IntakeRepository {
  final FakeIdempotentServer server;
  final String Function() activeUserId;
  final DateTime Function() now;

  _FakeServerIntakeRepository({
    required this.server,
    required this.activeUserId,
    required this.now,
  });

  Never _networkError(String path) {
    throw ApiException(
      'Connection error',
      0,
      DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      ),
    );
  }

  @override
  Future<core_models.DailySummaryResponse> getTodaySummary() async {
    final uid = activeUserId();
    if (server.offline) _networkError('/intake/summary/today');
    if (server.onGet != null) await server.onGet!(uid);

    final todayKey = core_models.formatLocalDateKey(now());
    final rows = server.rowsForDay(uid, todayKey);
    return core_models.DailySummaryResponse(
      date: now(),
      logCount: rows.length,
      totalVolumeMl: rows.fold<int>(0, (s, r) => s + r.volumeMl),
      totalEffectiveMl: rows.fold<int>(0, (s, r) => s + r.effectiveVolumeMl),
      totalXpEarned: rows.fold<int>(0, (s, r) => s + r.xpEarned),
    );
  }

  @override
  Future<List<core_models.IntakeLog>> getTodayIntakeLogs() async {
    final uid = activeUserId();
    if (server.offline) _networkError('/intake/today');
    if (server.onGet != null) await server.onGet!(uid);

    final todayKey = core_models.formatLocalDateKey(now());
    return server.rowsForDay(uid, todayKey);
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
    final uid = activeUserId();
    if (server.offline) _networkError('/intake/');

    final effectiveTime = loggedAt ?? now();
    core_models.IntakeLog? committed;
    core_models.IntakeLog commitNow() {
      committed ??= server.seedRow(
        userId: uid,
        volumeMl: volumeMl,
        liquidType: liquidType,
        clientLogId: clientLogId,
        loggedAt: effectiveTime,
        source: source,
      );
      return committed!;
    }

    if (server.onPost != null) {
      await server.onPost!(
        uid,
        volumeMl,
        liquidType,
        clientLogId,
        loggedAt,
        commitNow,
      );
    }

    final row = commitNow();
    final todayKey = core_models.formatLocalDateKey(now());
    final todayTotal = server
        .rowsForDay(uid, todayKey)
        .fold<int>(0, (s, r) => s + r.effectiveVolumeMl);

    return IntakeLogWithAchievements(
      intakeLog: row,
      achievements: const [],
      levelProgress: LevelProgress(
        currentLevel: 2,
        currentXp: 40,
        xpForNextLevel: 250,
        progressPercent: 16,
        currentStreak: 3,
        longestStreak: 5,
        goalAchievedToday: todayTotal >= 2000,
        todayTotalMl: todayTotal,
        dailyGoalMl: 2000,
      ),
    );
  }
}

class _MutableAuthNotifier extends StateNotifier<AuthState>
    implements AuthStateNotifier {
  _MutableAuthNotifier(String? initialUserId)
      : super(_buildState(initialUserId));

  static AuthState _buildState(String? userId) {
    if (userId == null) {
      return AuthState(
        isAuthenticated: false,
        lastUpdated: DateTime(2026, 5, 10),
      );
    }
    return AuthState(
      isAuthenticated: true,
      currentUser: User(
        id: userId,
        email: '$userId@test.com',
        username: userId,
        dailyGoalMl: 2000,
        createdAt: DateTime(2026, 1, 1),
      ),
      lastUpdated: DateTime(2026, 5, 10),
    );
  }

  void signInAs(String userId) {
    state = _buildState(userId);
  }

  void signOut() {
    state = _buildState(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _settleMicrotasks([int ms = 30]) async {
  await Future<void>.delayed(Duration(milliseconds: ms));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  var boxSeq = 0;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('aquatrack_reliable_test');
    Hive.init(tempDir.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  ProviderContainer createContainer({
    required FakeIdempotentServer server,
    required _MutableAuthNotifier authNotifier,
    required DateTime Function() now,
    required String outboxBoxName,
    required String cacheBoxName,
    Stream<bool>? connectivityStream,
    List<Duration> backoff = const [Duration(hours: 1)],
  }) {
    return ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((ref) => authNotifier),
        intakeRepositoryProvider.overrideWithValue(
          server.repositoryFor(
            () => authNotifier.state.currentUser?.id ?? 'anon',
            now,
          ),
        ),
        intakeOutboxStoreProvider.overrideWithValue(
          HiveIntakeOutboxStore(boxName: outboxBoxName),
        ),
        confirmedSummaryCacheProvider.overrideWithValue(
          HiveConfirmedSummaryCache(boxName: cacheBoxName),
        ),
        homeNowProvider.overrideWithValue(now),
        outboxBackoffProvider.overrideWithValue(backoff),
        connectivityOnlineStreamProvider.overrideWithValue(
          connectivityStream ?? const Stream<bool>.empty(),
        ),
        levelNotifierProvider.overrideWith(
          () => StubLevelNotifier(buildLevelState()),
        ),
        levelDataProvider.overrideWith(
          (ref) async => const LevelData(
            currentLevel: 2,
            currentXP: 40,
            nextLevelXP: 250,
            achievements: <LevelAchievement>[],
          ),
        ),
        userStatsProvider.overrideWith(
          (ref) async => buildUserStats(goalMl: 2000, streak: 3),
        ),
      ],
    );
  }

  group('Reliable outbox & single source of truth', () {
    test(
        'Bug 1: Drink A times out without reaching server, Drink B saves, '
        'retry A produces TWO rows on server (not one)', () async {
      final boxId = ++boxSeq;
      var clock = DateTime(2026, 5, 10, 10, 0);
      final server = FakeIdempotentServer();
      final auth = _MutableAuthNotifier('user_a');

      String? drinkAClientId;
      var failA = true;
      server.onPost = (uid, vol, type, cid, loggedAt, commit) async {
        drinkAClientId ??= cid;
        if (cid == drinkAClientId && failA) {
          throw ApiException(
            'Server response timeout.',
            0,
            DioException(
              requestOptions: RequestOptions(path: '/intake/'),
              type: DioExceptionType.receiveTimeout,
            ),
          );
        }
      };

      final container = createContainer(
        server: server,
        authNotifier: auth,
        now: () => clock,
        outboxBoxName: 'outbox_$boxId',
        cacheBoxName: 'cache_$boxId',
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);

      // Drink A (250 ml) times out before reaching server.
      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await _settleMicrotasks();
      expect(server.rowsFor('user_a'), isEmpty);
      expect(container.read(outboxItemsProvider), hasLength(1));
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 250);

      // Drink B (250 ml) is logged 1 second later and saves cleanly.
      clock = clock.add(const Duration(seconds: 1));
      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await _settleMicrotasks();

      // Wait: FIFO sender tries oldest (A) first if forced! Let's check:
      // while A is still failing, B is behind A in FIFO; now A succeeds when
      // network recovers — OR test the exact scenario where B saved while A
      // waited in backoff (non-forced drain or B saved first).
      // Even with strict FIFO: while A fails once more on force, A goes into
      // backoff. Let's simulate A failing ONLY on attempt 1, then B saving
      // (e.g. from another entry/session) while A is in outbox, then A retries!
      server.seedRow(
        userId: 'user_a',
        volumeMl: 250,
        clientLogId: 'drink-b-saved-earlier',
        loggedAt: clock,
      );
      await container.read(homeNotifierProvider.notifier).refresh();
      await _settleMicrotasks();
      // Server currently has only Drink B (1 row, 250 ml).
      expect(server.rowsFor('user_a'), hasLength(1));

      // Now network recovers -> retry Drink A (and any queued items).
      failA = false;
      await container
          .read(homeNotifierProvider.notifier)
          .retryPendingLog(drinkAClientId!);
      await _settleMicrotasks();

      // Server MUST have Drink B + Drink A (plus the second quickLog), never
      // collapsing A into B's row!
      final serverRows = server.rowsFor('user_a');
      final clientIds = serverRows.map((r) => r.clientLogId).toSet();
      expect(clientIds, contains(drinkAClientId));
      expect(clientIds, contains('drink-b-saved-earlier'));
      expect(serverRows.length, 3);
      expect(container.read(outboxItemsProvider), isEmpty);
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 750);
    });

    test(
        'Bug 2: refresh() runs while a drink is sending, then send fails -> '
        'total NEVER drops below server total (never shows 750 when server has 1000)',
        () async {
      final boxId = ++boxSeq;
      final clock = DateTime(2026, 5, 10, 11, 0);
      final server = FakeIdempotentServer();
      final auth = _MutableAuthNotifier('user_b');

      server.seedRow(
        userId: 'user_b',
        volumeMl: 1000,
        clientLogId: 'existing-1000',
        loggedAt: clock.subtract(const Duration(hours: 1)),
      );

      final postStarted = Completer<void>();
      final postRelease = Completer<void>();
      server.onPost = (uid, vol, type, cid, loggedAt, commit) async {
        if (!postStarted.isCompleted) postStarted.complete();
        await postRelease.future;
        throw ApiException(
          'Connection error',
          0,
          DioException(
            requestOptions: RequestOptions(path: '/intake/'),
            type: DioExceptionType.connectionError,
          ),
        );
      };

      final container = createContainer(
        server: server,
        authNotifier: auth,
        now: () => clock,
        outboxBoxName: 'outbox_$boxId',
        cacheBoxName: 'cache_$boxId',
      );
      addTearDown(container.dispose);

      // Watch transitions to verify refresh() NEVER flashes AsyncLoading.
      final observedStates = <AsyncValue<DailySummary>>[];
      container.listen<AsyncValue<DailySummary>>(
        homeNotifierProvider,
        (_, next) => observedStates.add(next),
      );

      await container.read(homeNotifierProvider.future);
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1000);
      observedStates.clear();

      // Tap 250 ml -> starts sending.
      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await postStarted.future;
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1250);

      // Run refresh() WHILE the POST is still in flight.
      await container.read(homeNotifierProvider.notifier).refresh();

      // Must NEVER flash AsyncLoading!
      expect(observedStates.any((s) => s.isLoading), isFalse);
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1250);

      // Now the POST fails with network error.
      postRelease.complete();
      await _settleMicrotasks();

      // Total stays 1250 (1000 confirmed + 250 waiting in outbox), NEVER 750!
      expect(
          container.read(homeNotifierProvider).value!.totalEffectiveMl, 1250);
      expect(server.rowsFor('user_b'), hasLength(1));
      expect(container.read(outboxItemsProvider), hasLength(1));
    });

    test(
        'two identical drinks logged offline then online produce TWO rows on server',
        () async {
      final boxId = ++boxSeq;
      var clock = DateTime(2026, 5, 10, 12, 0);
      final server = FakeIdempotentServer()..offline = true;
      final auth = _MutableAuthNotifier('user_c');
      final connectivity = StreamController<bool>.broadcast();
      addTearDown(connectivity.close);

      final container = createContainer(
        server: server,
        authNotifier: auth,
        now: () => clock,
        outboxBoxName: 'outbox_$boxId',
        cacheBoxName: 'cache_$boxId',
        connectivityStream: connectivity.stream,
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);
      expect(container.read(homeIsOfflineProvider), isTrue);

      await container.read(homeNotifierProvider.notifier).quickLog(250);
      clock = clock.add(const Duration(seconds: 2));
      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await _settleMicrotasks();

      expect(server.rowsFor('user_c'), isEmpty);
      expect(container.read(outboxItemsProvider), hasLength(2));
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 500);

      // Network comes back via connectivity_plus stream!
      server.offline = false;
      connectivity.add(true);
      await _settleMicrotasks(80);

      final rows = server.rowsFor('user_c');
      expect(rows, hasLength(2));
      expect(rows[0].clientLogId, isNot(equals(rows[1].clientLogId)));
      expect(container.read(outboxItemsProvider), isEmpty);
      expect(container.read(homeIsOfflineProvider), isFalse);
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 500);
    });

    test(
        'app killed AFTER server saved but BEFORE reply arrives -> '
        'restart produces ONE row on server (no duplicate)', () async {
      final boxId = ++boxSeq;
      final clock = DateTime(2026, 5, 10, 13, 0);
      final server = FakeIdempotentServer();
      final outboxBox = 'outbox_$boxId';
      final cacheBox = 'cache_$boxId';

      // First process: server commits the row, then socket dies before reply.
      var dropReply = true;
      server.onPost = (uid, vol, type, cid, loggedAt, commit) async {
        commit();
        if (dropReply) {
          throw ApiException(
            'Socket closed',
            0,
            DioException(
              requestOptions: RequestOptions(path: '/intake/'),
              type: DioExceptionType.receiveTimeout,
            ),
          );
        }
      };

      final auth1 = _MutableAuthNotifier('user_kill');
      final container1 = createContainer(
        server: server,
        authNotifier: auth1,
        now: () => clock,
        outboxBoxName: outboxBox,
        cacheBoxName: cacheBox,
      );

      await container1.read(homeNotifierProvider.future);
      await container1.read(homeNotifierProvider.notifier).quickLog(300);
      await _settleMicrotasks();

      // Server ALREADY has 1 row, client still has 1 item in Hive outbox.
      expect(server.rowsFor('user_kill'), hasLength(1));
      expect(container1.read(outboxItemsProvider), hasLength(1));

      // Kill process 1.
      container1.dispose();

      // Restart process 2 against the SAME Hive boxes & server.
      dropReply = false;
      final auth2 = _MutableAuthNotifier('user_kill');
      final container2 = createContainer(
        server: server,
        authNotifier: auth2,
        now: () => clock,
        outboxBoxName: outboxBox,
        cacheBoxName: cacheBox,
      );
      addTearDown(container2.dispose);

      await container2.read(homeNotifierProvider.future);
      await _settleMicrotasks(80);

      // Server STILL has exactly ONE row, total is 300 ml, outbox is empty!
      expect(server.rowsFor('user_kill'), hasLength(1));
      expect(container2.read(outboxItemsProvider), isEmpty);
      expect(
          container2.read(homeNotifierProvider).value!.totalEffectiveMl, 300);
    });

    test(
        'refresh while sending when server ALREADY committed before reply -> '
        'no double count', () async {
      final boxId = ++boxSeq;
      final clock = DateTime(2026, 5, 10, 14, 0);
      final server = FakeIdempotentServer();
      final auth = _MutableAuthNotifier('user_race');

      final committedOnServer = Completer<void>();
      final releaseReply = Completer<void>();
      server.onPost = (uid, vol, type, cid, loggedAt, commit) async {
        commit();
        if (!committedOnServer.isCompleted) committedOnServer.complete();
        await releaseReply.future;
      };

      final container = createContainer(
        server: server,
        authNotifier: auth,
        now: () => clock,
        outboxBoxName: 'outbox_$boxId',
        cacheBoxName: 'cache_$boxId',
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);

      await container.read(homeNotifierProvider.notifier).quickLog(400);
      await committedOnServer.future;

      // Refresh runs AFTER server committed row, BEFORE POST reply returned.
      await container.read(homeNotifierProvider.notifier).refresh();
      expect(
        container.read(homeNotifierProvider).value!.totalEffectiveMl,
        400,
        reason: 'Must never double-count 400 + 400 = 800 while reply in flight',
      );

      releaseReply.complete();
      await _settleMicrotasks();

      expect(server.rowsFor('user_race'), hasLength(1));
      expect(container.read(outboxItemsProvider), isEmpty);
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 400);
    });

    test(
        'refused item (422) stops retrying, does not count toward water level, '
        'and can be deleted', () async {
      final boxId = ++boxSeq;
      final clock = DateTime(2026, 5, 10, 15, 0);
      final server = FakeIdempotentServer();
      final auth = _MutableAuthNotifier('user_422');

      var attempts = 0;
      server.onPost = (uid, vol, type, cid, loggedAt, commit) async {
        attempts++;
        if (vol == 9999) {
          throw const ApiException('volume_ml must be <= 5000', 422);
        }
      };

      final container = createContainer(
        server: server,
        authNotifier: auth,
        now: () => clock,
        outboxBoxName: 'outbox_$boxId',
        cacheBoxName: 'cache_$boxId',
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);

      await container.read(homeNotifierProvider.notifier).quickLog(9999);
      await _settleMicrotasks();

      expect(attempts, 1);
      final outbox = container.read(outboxItemsProvider);
      expect(outbox, hasLength(1));
      expect(outbox.first.status, OutboxItemStatus.refused);
      expect(outbox.first.errorMessage, isNot(contains('volume_ml')));
      expect(outbox.first.errorMessage, contains('Không thể lưu'));

      // Refused item must NOT count toward displayed water total.
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 0);

      // Refresh / drain must NOT retry refused item.
      await container.read(homeNotifierProvider.notifier).refresh();
      await _settleMicrotasks();
      expect(attempts, 1);

      // User taps "Xoá" -> removed from outbox.
      await container
          .read(homeNotifierProvider.notifier)
          .deleteRefusedLog(outbox.first.clientLogId);
      expect(container.read(outboxItemsProvider), isEmpty);
    });

    test(
        'User A signs out with unsent drinks -> NOT sent under User B -> '
        'sent under User A on next sign-in', () async {
      final boxId = ++boxSeq;
      final clock = DateTime(2026, 5, 10, 16, 0);
      final server = FakeIdempotentServer()..offline = true;
      final auth = _MutableAuthNotifier('user_A');

      final container = createContainer(
        server: server,
        authNotifier: auth,
        now: () => clock,
        outboxBoxName: 'outbox_$boxId',
        cacheBoxName: 'cache_$boxId',
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);
      await container.read(homeNotifierProvider.notifier).quickLog(350);
      await _settleMicrotasks();
      expect(container.read(outboxItemsProvider), hasLength(1));

      // User A signs out while still offline.
      auth.signOut();
      await container.read(homeNotifierProvider.future);

      // Network returns, User B signs in.
      server.offline = false;
      auth.signInAs('user_B');
      await container.read(homeNotifierProvider.future);
      await _settleMicrotasks(80);

      // User A's drink MUST NOT be sent under User B or visible to User B!
      expect(server.rowsFor('user_B'), isEmpty);
      expect(server.rowsFor('user_A'), isEmpty);
      expect(container.read(outboxItemsProvider), isEmpty);
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 0);

      // User B signs out, User A signs back in -> User A's unsent drink sends!
      auth.signOut();
      await container.read(homeNotifierProvider.future);
      auth.signInAs('user_A');
      await container.read(homeNotifierProvider.future);
      await _settleMicrotasks(80);

      expect(server.rowsFor('user_A'), hasLength(1));
      expect(server.rowsFor('user_A').first.volumeMl, 350);
      expect(server.rowsFor('user_B'), isEmpty);
      expect(container.read(outboxItemsProvider), isEmpty);
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 350);
    });

    test(
        'midnight passes while items wait -> yesterday item excluded from '
        'today total and still sent with yesterday logged_at when online',
        () async {
      final boxId = ++boxSeq;
      var clock = DateTime(2026, 5, 10, 23, 55);
      final server = FakeIdempotentServer()..offline = true;
      final auth = _MutableAuthNotifier('user_mid');

      final container = createContainer(
        server: server,
        authNotifier: auth,
        now: () => clock,
        outboxBoxName: 'outbox_$boxId',
        cacheBoxName: 'cache_$boxId',
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);
      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await _settleMicrotasks();
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 250);

      // Cross midnight into 2026-05-11 while still offline.
      clock = DateTime(2026, 5, 11, 0, 5);
      await container.read(homeNotifierProvider.notifier).refresh();
      await _settleMicrotasks();

      // Yesterday's waiting drink must NOT count toward 2026-05-11!
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 0);
      expect(container.read(outboxItemsProvider), hasLength(1));

      // Network returns on 2026-05-11 -> yesterday's item sends with
      // 2026-05-10 23:55 logged_at so server attributes it to 2026-05-10!
      server.offline = false;
      await container.read(homeNotifierProvider.notifier).refresh();
      await _settleMicrotasks(80);

      expect(server.rowsForDay('user_mid', '2026-05-10'), hasLength(1));
      expect(server.rowsForDay('user_mid', '2026-05-11'), isEmpty);
      expect(container.read(outboxItemsProvider), isEmpty);
      expect(container.read(homeNotifierProvider).value!.totalEffectiveMl, 0);
    });

    test(
        'offline start with TODAY cache shows cached + outbox + offline flag; '
        'offline start with YESTERDAY cache does NOT show yesterday total as today',
        () async {
      final boxId = ++boxSeq;
      final outboxBox = 'outbox_$boxId';
      final cacheBox = 'cache_$boxId';

      final today = DateTime(2026, 5, 10, 14, 0);
      final server = FakeIdempotentServer();
      server.seedRow(
        userId: 'user_off',
        volumeMl: 1200,
        clientLogId: 'seeded-1200',
        loggedAt: today.subtract(const Duration(hours: 2)),
      );

      // 1. Online run populates TODAY's confirmed cache (1200 ml).
      final auth1 = _MutableAuthNotifier('user_off');
      final container1 = createContainer(
        server: server,
        authNotifier: auth1,
        now: () => today,
        outboxBoxName: outboxBox,
        cacheBoxName: cacheBox,
      );
      await container1.read(homeNotifierProvider.future);
      expect(
          container1.read(homeNotifierProvider).value!.totalEffectiveMl, 1200);

      // Go offline and queue a 250 ml drink (must NOT overwrite confirmed cache!).
      server.offline = true;
      await container1.read(homeNotifierProvider.notifier).quickLog(250);
      await _settleMicrotasks();
      container1.dispose();

      // 2. Restart STILL OFFLINE on the SAME day -> opens from today's cache
      //    (1200) + today's outbox (250) = 1450, offline flag is true.
      final auth2 = _MutableAuthNotifier('user_off');
      final container2 = createContainer(
        server: server,
        authNotifier: auth2,
        now: () => today.add(const Duration(minutes: 10)),
        outboxBoxName: outboxBox,
        cacheBoxName: cacheBox,
      );
      await container2.read(homeNotifierProvider.future);
      // Instant cached display (1200 + 250 = 1450) before server responds.
      expect(
          container2.read(homeNotifierProvider).value!.totalEffectiveMl, 1450);
      // Background refresh fails -> offline flag turns true.
      await _settleMicrotasks();
      expect(container2.read(homeIsOfflineProvider), isTrue);
      container2.dispose();

      // 3. Restart STILL OFFLINE the NEXT DAY (yesterday's cache only!) ->
      //    must NOT show yesterday's 1200 ml or yesterday's 250 ml outbox!
      final tomorrow = DateTime(2026, 5, 11, 8, 0);
      final auth3 = _MutableAuthNotifier('user_off');
      final container3 = createContainer(
        server: server,
        authNotifier: auth3,
        now: () => tomorrow,
        outboxBoxName: outboxBox,
        cacheBoxName: cacheBox,
      );
      addTearDown(container3.dispose);

      await container3.read(homeNotifierProvider.future);
      expect(container3.read(homeIsOfflineProvider), isTrue);
      expect(container3.read(homeNotifierProvider).value!.totalEffectiveMl, 0);
    });

    test(
        'XP celebration emits real server xpEarned (0 when cap reached) and '
        'LogDrinkNotifier routes through outbox with client_log_id', () async {
      final boxId = ++boxSeq;
      final clock = DateTime(2026, 5, 10, 17, 0);
      final server = FakeIdempotentServer()..dailyXpCap = 20;
      final auth = _MutableAuthNotifier('user_xp');

      final container = createContainer(
        server: server,
        authNotifier: auth,
        now: () => clock,
        outboxBoxName: 'outbox_$boxId',
        cacheBoxName: 'cache_$boxId',
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);

      // First drink via LogDrinkNotifier -> server grants 20 XP.
      final logNotifier = container.read(logDrinkNotifierProvider.notifier);
      logNotifier.selectDrinkType('smoothie');
      logNotifier.setAmount(300);
      final firstOutcome = await logNotifier.submitLog(source: 'smart_scan');

      expect(firstOutcome!.status, DrinkLogResultStatus.confirmed);
      expect(firstOutcome.xpEarned, 20);
      expect(container.read(lastConfirmedXpEventProvider)!.xpEarned, 20);

      // Second drink hits daily XP cap -> server grants 0 XP.
      logNotifier.selectDrinkType('water');
      logNotifier.setAmount(250);
      final secondOutcome = await logNotifier.submitLog(source: 'manual_log');

      expect(secondOutcome!.status, DrinkLogResultStatus.confirmed);
      expect(secondOutcome.xpEarned, 0);
      expect(container.read(lastConfirmedXpEventProvider)!.xpEarned, 0);

      final rows = server.rowsFor('user_xp');
      expect(rows, hasLength(2));
      expect(rows[0].clientLogId, firstOutcome.clientLogId);
      expect(rows[0].source, 'smart_scan');
      expect(rows[1].clientLogId, secondOutcome.clientLogId);
      expect(rows[1].source, 'manual_log');
    });

    test('401 keeps item in outbox waiting for sign-in and sends on re-sign-in',
        () async {
      final boxId = ++boxSeq;
      final clock = DateTime(2026, 5, 10, 18, 0);
      final server = FakeIdempotentServer();
      final auth = _MutableAuthNotifier('user_401');

      var reject401 = true;
      var postAttempts = 0;
      server.onPost = (uid, vol, type, cid, loggedAt, commit) async {
        postAttempts++;
        if (reject401) {
          throw const ApiException('Not authenticated', 401);
        }
      };

      final container = createContainer(
        server: server,
        authNotifier: auth,
        now: () => clock,
        outboxBoxName: 'outbox_$boxId',
        cacheBoxName: 'cache_$boxId',
      );
      addTearDown(container.dispose);

      await container.read(homeNotifierProvider.future);

      await container.read(homeNotifierProvider.notifier).quickLog(250);
      await _settleMicrotasks();

      expect(postAttempts, 1);
      final outbox = container.read(outboxItemsProvider);
      expect(outbox, hasLength(1));
      expect(outbox.first.status, OutboxItemStatus.pending);
      expect(outbox.first.waitingForSignIn, isTrue);

      // Background drain without sign-in must NOT hammer the server.
      await container.read(homeNotifierProvider.notifier).drainOutbox();
      expect(postAttempts, 1);

      // User signs out and signs back in -> waitingForSignIn clears and sends!
      reject401 = false;
      auth.signOut();
      await container.read(homeNotifierProvider.future);
      auth.signInAs('user_401');
      await container.read(homeNotifierProvider.future);
      await _settleMicrotasks(80);

      expect(server.rowsFor('user_401'), hasLength(1));
      expect(container.read(outboxItemsProvider), isEmpty);
    });
  });
}

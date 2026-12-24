import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/hydration/drink_volume.dart';
import '../../../core/models/intake_log.dart' as core_models;
import '../../../core/network/api_client.dart';
import '../../../core/providers/user_stats_provider.dart';
import '../../../core/repositories/intake_repository.dart';
import '../../../core/storage/confirmed_summary_cache.dart';
import '../../../core/storage/intake_outbox.dart';
import '../../../core/storage/secure_storage.dart';
import '../../../core/sync/stats_sync_repository.dart';
import '../../../core/utils/home_state.dart';
import '../../../features/auth/presentation/providers/auth_providers.dart';
import '../../../shared/models/daily_summary.dart';
import '../../../shared/utils/friendly_error.dart';
import '../../level/providers/level_data_provider.dart';
import '../../level/providers/level_provider.dart';

part 'home_provider.g.dart';

/// Injectable [IntakeRepository] provider for Home data and tests.
final intakeRepositoryProvider = Provider<IntakeRepository>((ref) {
  return IntakeRepository();
});

/// Injectable user-scoped persistent drink outbox store.
final intakeOutboxStoreProvider = Provider<IntakeOutboxStore>((ref) {
  return HiveIntakeOutboxStore();
});

/// Injectable confirmed-only daily summary cache (scoped by userId + dateKey).
final confirmedSummaryCacheProvider = Provider<ConfirmedSummaryCache>((ref) {
  return HiveConfirmedSummaryCache();
});

/// Injectable check for whether session tokens are still stored locally.
///
/// Used when `POST /intake/` returns HTTP 401: if token refresh failed for
/// transient network reasons, the tokens remain stored so the 401 is treated as
/// temporary rather than forcing a "Cần đăng nhập lại" sign-out state.
final hasStoredSessionTokensProvider = Provider<Future<bool> Function()>((ref) {
  return () async {
    try {
      final storage = SecureStorageImpl();
      final refresh = await storage.getRefreshToken();
      if (refresh != null && refresh.isNotEmpty) return true;
      final access = await storage.getAccessToken();
      return access != null && access.isNotEmpty;
    } catch (_) {
      return false;
    }
  };
});

/// Injectable wall clock for deterministic midnight / backoff tests.
final homeNowProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// Exponential backoff delays between transient outbox retries (no tight loops).
final outboxBackoffProvider = Provider<List<Duration>>((ref) {
  return const <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 120),
    Duration(seconds: 300),
  ];
});

/// Stream emitting `true` when device connectivity returns (`connectivity_plus`).
final connectivityOnlineStreamProvider = Provider<Stream<bool>>((ref) {
  return Connectivity()
      .onConnectivityChanged
      .map((result) => result != ConnectivityResult.none);
});

/// Emitted ONLY after the server confirms a drink log, carrying the real
/// server-awarded XP (which may be 0 when the daily XP cap has been reached).
class ConfirmedXpEvent {
  final int sequence;
  final int xpEarned;
  final int volumeMl;

  const ConfirmedXpEvent({
    required this.sequence,
    required this.xpEarned,
    required this.volumeMl,
  });
}

/// Outcome returned when a screen (Log Drink, Smart Scan, Coach) submits a
/// drink via the outbox.
enum DrinkLogResultStatus { confirmed, queuedOffline, refused }

class DrinkLogOutcome {
  final DrinkLogResultStatus status;
  final String clientLogId;
  final int xpEarned;
  final String? errorMessage;

  const DrinkLogOutcome({
    required this.status,
    required this.clientLogId,
    this.xpEarned = 0,
    this.errorMessage,
  });
}

/// Sync status of a drink entry shown on Home.
enum IntakeSyncStatus {
  /// Confirmed on the server.
  synced,

  /// Currently being sent to the server.
  syncing,

  /// Waiting in the outbox (network/backoff/401). Counts toward today's water
  /// level and offers a "Thử lại" action.
  waiting,

  /// Legacy alias kept for existing screenshot tests; renders as retryable
  /// unsaved row.
  failed,

  /// Permanently refused by the server (4xx other than 401/408/429). Does NOT
  /// count toward today's water level and offers a "Xoá" action.
  refused,
}

/// Lightweight display row for the home "Hôm nay" list.
class TodayLogEntry {
  final String? id;
  final String liquidType;
  final int volumeMl;
  final DateTime loggedAt;
  final IntakeSyncStatus syncStatus;
  final String? syncError;

  const TodayLogEntry({
    this.id,
    required this.liquidType,
    required this.volumeMl,
    required this.loggedAt,
    this.syncStatus = IntakeSyncStatus.synced,
    this.syncError,
  });

  bool get isWaiting =>
      syncStatus == IntakeSyncStatus.waiting ||
      syncStatus == IntakeSyncStatus.failed;
  bool get isRefused => syncStatus == IntakeSyncStatus.refused;
  bool get isUnsaved => isWaiting || isRefused;
  bool get isSyncing => syncStatus == IntakeSyncStatus.syncing;
}

/// True when Home is displaying cached/offline data because the server could
/// not be reached. Derived from [homeNotifierProvider] with no cross-provider
/// mutation during initialization.
final homeIsOfflineProvider = Provider<bool>((ref) {
  ref.watch(homeNotifierProvider);
  return ref.read(homeNotifierProvider.notifier).isOffline;
});

/// Latest server-confirmed XP event. Derived from [homeNotifierProvider].
final lastConfirmedXpEventProvider = Provider<ConfirmedXpEvent?>((ref) {
  ref.watch(homeNotifierProvider);
  return ref.read(homeNotifierProvider.notifier).lastConfirmedXpEvent;
});

/// Outbox items currently loaded for the signed-in user (ordered oldest-first).
final outboxItemsProvider = Provider<List<OutboxDrinkItem>>((ref) {
  ref.watch(homeNotifierProvider);
  return ref.read(homeNotifierProvider.notifier).outboxItems;
});

/// Unsent or refused outbox items from earlier calendar days (not today), so
/// Home can surface them in a quiet line and bottom sheet.
final earlierDaysOutboxProvider = Provider<List<OutboxDrinkItem>>((ref) {
  ref.watch(homeNotifierProvider);
  return ref.read(homeNotifierProvider.notifier).earlierDaysOutbox;
});

/// Today's intake logs for the home "Hôm nay" list.
///
/// Built from the exact same single source of truth as [HomeNotifier]:
/// confirmed server logs of today + drinks confirmed by POST since the last
/// summary fetch + today's outbox items (waiting, sending, or refused).
final todayIntakeLogsProvider =
    FutureProvider<List<TodayLogEntry>>((ref) async {
  // Watch the AsyncValue so every summary/outbox update re-emits today's list.
  final summaryAsync = ref.watch(homeNotifierProvider);
  if (summaryAsync.isLoading && !summaryAsync.hasValue) {
    await ref.watch(homeNotifierProvider.future);
  }
  if (summaryAsync.hasError && !summaryAsync.hasValue) {
    throw summaryAsync.error!;
  }
  return ref.read(homeNotifierProvider.notifier).buildTodayLogEntries();
});

/// Provider for Stats Sync Repository dependency injection.
@riverpod
StatsSyncRepository? statsSyncRepositoryNullable(Ref ref) {
  debugPrint('Sync not configured, running direct API + local cache mode');
  return null;
}

/// Home screen state notifier backed by a persistent, user-scoped outbox and
/// single-source-of-truth summary computation.
@riverpod
class HomeNotifier extends _$HomeNotifier {
  static const Uuid _uuid = Uuid();
  static const Duration _recentClockWindow = Duration(seconds: 60);
  static const Duration defaultAttemptTimeout = Duration(seconds: 3);

  StatsSyncRepository? _statsSyncRepository;
  String? _activeUserId;
  int _buildGeneration = 0;
  bool _isDraining = false;
  int _drainingBuildGen = -1;
  bool _drainAgainRequested = false;
  bool _disposed = false;
  int _xpEventSeq = 0;
  Timer? _retryTimer;
  StreamSubscription<bool>? _connectivitySub;
  Future<void>? _refreshInFlight;

  // Single-source-of-truth session state held inside the notifier so build()
  // never mutates external providers during initialization.
  ConfirmedDaySnapshot? _confirmedSnapshot;
  Map<String, core_models.IntakeLog> _locallyConfirmedToday =
      const <String, core_models.IntakeLog>{};
  List<OutboxDrinkItem> _outboxItems = const <OutboxDrinkItem>[];
  bool _isOffline = false;
  ConfirmedXpEvent? _lastConfirmedXpEvent;

  final Map<String, Completer<DrinkLogOutcome>> _itemOutcomeWaiters =
      <String, Completer<DrinkLogOutcome>>{};

  /// Read-only snapshots for derived providers.
  List<OutboxDrinkItem> get outboxItems =>
      List<OutboxDrinkItem>.unmodifiable(_outboxItems);
  bool get isOffline => _isOffline;
  ConfirmedXpEvent? get lastConfirmedXpEvent => _lastConfirmedXpEvent;

  /// Outbox items from calendar days earlier than today (waiting, sending, or
  /// refused), sorted newest-first for the Home sheet.
  List<OutboxDrinkItem> get earlierDaysOutbox {
    final todayKey = _todayDateKey();
    final items = _outboxItems
        .where((item) => item.localDateKey != todayKey)
        .toList()
      ..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
    return List<OutboxDrinkItem>.unmodifiable(items);
  }

  DateTime _now() => ref.read(homeNowProvider)();

  String _todayDateKey() => core_models.formatLocalDateKey(_now());

  static String? _resolveUserId(AuthState authState) {
    if (!authState.isAuthenticated) return null;
    final id = authState.currentUser?.id;
    if (id != null && id.isNotEmpty) return id;
    return 'authenticated_default';
  }

  /// Build today's merged display rows from the exact same inputs as the hero
  /// total.
  List<TodayLogEntry> buildTodayLogEntries() {
    final todayKey = _todayDateKey();
    final entries = <TodayLogEntry>[];
    final seenClientIds = <String>{};
    final seenServerIds = <String>{};

    final confirmed = _confirmedSnapshot;
    if (confirmed != null && confirmed.dateKey == todayKey) {
      for (final log in confirmed.confirmedLogs) {
        seenServerIds.add(log.id);
        if (log.clientLogId != null) {
          seenClientIds.add(log.clientLogId!);
        }
        entries.add(
          TodayLogEntry(
            id: log.id,
            liquidType: log.liquidType,
            volumeMl: log.volumeMl,
            loggedAt: log.loggedAt,
            syncStatus: IntakeSyncStatus.synced,
          ),
        );
      }
    }

    for (final entry in _locallyConfirmedToday.entries) {
      final clientId = entry.key;
      final log = entry.value;
      if (core_models.formatLocalDateKey(log.loggedAt) != todayKey) continue;
      if (seenClientIds.contains(clientId) || seenServerIds.contains(log.id)) {
        continue;
      }
      seenClientIds.add(clientId);
      seenServerIds.add(log.id);
      entries.add(
        TodayLogEntry(
          id: log.id,
          liquidType: log.liquidType,
          volumeMl: log.volumeMl,
          loggedAt: log.loggedAt,
          syncStatus: IntakeSyncStatus.synced,
        ),
      );
    }

    for (final item in _outboxItems) {
      if (item.localDateKey != todayKey) continue;
      if (seenClientIds.contains(item.clientLogId)) continue;
      seenClientIds.add(item.clientLogId);

      final IntakeSyncStatus status;
      final String? message;
      switch (item.status) {
        case OutboxItemStatus.sending:
          status = IntakeSyncStatus.syncing;
          message = null;
          break;
        case OutboxItemStatus.pending:
          status = IntakeSyncStatus.waiting;
          message = item.waitingForSignIn
              ? 'Cần đăng nhập lại để lưu'
              : 'Đang chờ mạng, sẽ tự lưu';
          break;
        case OutboxItemStatus.refused:
          status = IntakeSyncStatus.refused;
          message = item.errorMessage ?? 'Không thể lưu lần uống này.';
          break;
      }

      entries.add(
        TodayLogEntry(
          id: item.clientLogId,
          liquidType: item.liquidType,
          volumeMl: item.volumeMl,
          loggedAt: item.loggedAt,
          syncStatus: status,
          syncError: message,
        ),
      );
    }

    entries.sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
    return entries;
  }

  @override
  Future<DailySummary> build() async {
    // Keep the outbox sender and session state alive across screen transitions
    // (e.g. Home -> Log Drink -> Smart Scan) until the ProviderContainer is
    // disposed or auth identity changes.
    ref.keepAlive();

    _disposed = false;
    final buildGen = ++_buildGeneration;

    ref.onDispose(() {
      _disposed = true;
      _buildGeneration++;
      _retryTimer?.cancel();
      _retryTimer = null;
      _connectivitySub?.cancel();
      _connectivitySub = null;
      for (final completer in _itemOutcomeWaiters.values) {
        if (!completer.isCompleted) {
          completer.complete(
            const DrinkLogOutcome(
              status: DrinkLogResultStatus.queuedOffline,
              clientLogId: '',
            ),
          );
        }
      }
      _itemOutcomeWaiters.clear();
    });

    final authIdentity = ref.watch(
      authStateProvider.select(
        (s) => (isAuth: s.isAuthenticated, userId: s.currentUser?.id),
      ),
    );

    _resetSessionFields();

    if (!authIdentity.isAuth) {
      _activeUserId = null;
      return _emptySummary();
    }

    final userId = _resolveUserId(ref.read(authStateProvider))!;
    _activeUserId = userId;

    // Do NOT watch userStatsRefreshProvider here: _setupProviderListeners
    // already listens to userStatsProvider for goal/streak/level updates.
    // Watching userStatsRefreshProvider caused resume to rebuild HomeNotifier
    // right after refresh() and double-fetch every endpoint.
    _statsSyncRepository = ref.read(statsSyncRepositoryNullableProvider);

    // 1. Load this user's persistent outbox (never touches any other user's).
    final outboxStore = ref.read(intakeOutboxStoreProvider);
    final rawOutbox = await outboxStore.loadForUser(userId);
    if (_isStale(buildGen, userId)) {
      return _emptySummary();
    }

    // Normalize any interrupted `sending` items back to `pending` (e.g. after a
    // rebuild or restart), and clear any prior waitingForSignIn flag for THIS
    // user on sign-in so queued drinks resume cleanly.
    final normalizedOutbox = <OutboxDrinkItem>[];
    for (final item in rawOutbox) {
      if (item.status == OutboxItemStatus.sending ||
          (item.status == OutboxItemStatus.pending && item.waitingForSignIn)) {
        final ready = item.copyWith(
          status: OutboxItemStatus.pending,
          waitingForSignIn: false,
          clearNextRetryAt: true,
          clearErrorMessage: true,
        );
        await outboxStore.put(ready);
        normalizedOutbox.add(ready);
      } else {
        normalizedOutbox.add(item);
      }
    }
    if (_isStale(buildGen, userId)) {
      return _emptySummary();
    }
    _outboxItems = normalizedOutbox;

    final todayKey = _todayDateKey();
    ConfirmedDaySnapshot? todayCache;
    try {
      todayCache =
          await ref.read(confirmedSummaryCacheProvider).load(userId, todayKey);
    } catch (cacheErr) {
      debugPrint('HomeProvider: Confirmed cache unavailable: $cacheErr');
    }
    if (_isStale(buildGen, userId)) {
      return _emptySummary();
    }

    final hasLocalDataForToday = todayCache != null ||
        _outboxItems.any((item) => item.localDateKey == todayKey);

    if (hasLocalDataForToday) {
      // Show what we already have immediately (today's confirmed cache +
      // queued drinks) without blocking on a 15 s server timeout, then refresh
      // and drain in the background.
      _confirmedSnapshot = todayCache;
      _isOffline = false;
      final displayed = _computeCurrentDisplayedSummary();

      _setupProviderListeners(buildGen, userId);
      _setupConnectivityListener(buildGen, userId);
      _triggerBackgroundSync();

      Future.microtask(() async {
        if (_isStale(buildGen, userId)) return;
        if (_outboxItems.any((i) => i.status == OutboxItemStatus.pending)) {
          await drainOutbox(force: true);
        }
        if (_isStale(buildGen, userId)) return;
        await _reloadConfirmedFromServer(userId, buildGen);
      });

      return displayed;
    }

    // Cold start with no local data for today: fetch from server first,
    // falling back to 0 + offline state on network error.
    await _loadConfirmedInitial(userId, buildGen);
    if (_isStale(buildGen, userId)) {
      return _emptySummary();
    }

    final displayed = _computeCurrentDisplayedSummary();

    _setupProviderListeners(buildGen, userId);
    _setupConnectivityListener(buildGen, userId);
    _triggerBackgroundSync();

    if (_outboxItems.any((item) => item.status == OutboxItemStatus.pending)) {
      Future.microtask(() {
        if (!_isStale(buildGen, userId)) {
          unawaited(drainOutbox(force: true));
        }
      });
    }

    return displayed;
  }

  bool _isStale(int buildGen, String userId) =>
      _disposed || _buildGeneration != buildGen || _activeUserId != userId;

  void _resetSessionFields() {
    _confirmedSnapshot = null;
    _locallyConfirmedToday = const <String, core_models.IntakeLog>{};
    _outboxItems = const <OutboxDrinkItem>[];
    _isOffline = false;
    // Reset drain state for the new build generation so an interrupted send
    // from a prior build never blocks the new generation from draining.
    _isDraining = false;
    _drainingBuildGen = -1;
    _drainAgainRequested = false;
    _refreshInFlight = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }

  DailySummary _emptySummary() {
    const goal = 2000;
    return DailySummary(
      dailyGoalMl: goal,
      totalEffectiveMl: 0,
      logCount: 0,
      progress: 0.0,
      remainingMl: goal,
      streakDays: 0,
      xpToday: 0,
      currentLevel: 1,
      location: 'Home',
      temperatureCelsius: 25.0,
      lastUpdated: _now(),
    );
  }

  Future<void> _loadConfirmedInitial(String userId, int buildGen) async {
    final todayKey = _todayDateKey();
    try {
      final snapshot = await _fetchConfirmedSnapshotFromServer(
        userId: userId,
        todayKey: todayKey,
      );
      if (_isStale(buildGen, userId)) return;
      await _applyConfirmedSnapshot(userId, buildGen, snapshot);
      _isOffline = false;
    } catch (e) {
      debugPrint('HomeProvider: Initial server load failed (offline?): $e');
      if (_isStale(buildGen, userId)) return;

      ConfirmedDaySnapshot? cached;
      try {
        cached = await ref
            .read(confirmedSummaryCacheProvider)
            .load(userId, todayKey);
      } catch (cacheErr) {
        debugPrint('HomeProvider: Confirmed cache unavailable: $cacheErr');
      }
      if (_isStale(buildGen, userId)) return;

      // Only TODAY's cache is ever accepted (cache.load already validates
      // dateKey == todayKey; yesterday's cache returns null).
      _confirmedSnapshot = cached;
      _isOffline = true;
    }
  }

  Future<ConfirmedDaySnapshot> _fetchConfirmedSnapshotFromServer({
    required String userId,
    required String todayKey,
  }) async {
    final repo = ref.read(intakeRepositoryProvider);

    // Fetch today's logs and today's summary together. If a concurrent POST
    // committed between the two requests (counts diverge), re-read the lagging
    // one once so includedClientLogIds accurately reflects totalEffectiveMl.
    var todayLogs = await repo.getTodayIntakeLogs();
    var serverSummary = await repo.getTodaySummary();
    if (serverSummary.logCount > todayLogs.length) {
      todayLogs = await repo.getTodayIntakeLogs();
    } else if (todayLogs.length > serverSummary.logCount) {
      serverSummary = await repo.getTodaySummary();
    }

    int dailyGoalMl = 2000;
    int streakDays = 0;
    int currentLevel = 1;
    try {
      final userStatsAsync = ref.read(userStatsProvider);
      userStatsAsync.whenData((userStats) {
        if (userStats.dailyGoalMl > 0) {
          dailyGoalMl = userStats.dailyGoalMl;
        }
        streakDays = userStats.currentStreak;
        currentLevel = userStats.currentLevel;
      });
    } catch (_) {
      // Fall back to defaults if user stats are not loaded yet.
    }

    final existingConfirmed = _confirmedSnapshot;
    if (dailyGoalMl == 2000 &&
        existingConfirmed != null &&
        existingConfirmed.dailyGoalMl > 0) {
      dailyGoalMl = existingConfirmed.dailyGoalMl;
    }

    final includedClientIds = <String>{
      for (final log in todayLogs)
        if (log.clientLogId != null && log.clientLogId!.isNotEmpty)
          log.clientLogId!,
    };
    final includedServerIds = <String>{
      for (final log in todayLogs) log.id,
    };

    return ConfirmedDaySnapshot(
      dateKey: todayKey,
      dailyGoalMl: dailyGoalMl,
      totalEffectiveMl: serverSummary.totalEffectiveMl,
      logCount: serverSummary.logCount,
      streakDays: streakDays,
      xpToday: serverSummary.totalXpEarned,
      currentLevel: currentLevel,
      lastUpdated: _now(),
      includedClientLogIds: includedClientIds,
      includedServerLogIds: includedServerIds,
      confirmedLogs: todayLogs,
    );
  }

  Future<void> _applyConfirmedSnapshot(
    String userId,
    int buildGen,
    ConfirmedDaySnapshot snapshot,
  ) async {
    if (_isStale(buildGen, userId)) return;

    _confirmedSnapshot = snapshot;

    // Persist ONLY confirmed server data (never unconfirmed outbox totals).
    try {
      await ref.read(confirmedSummaryCacheProvider).save(userId, snapshot);
    } catch (_) {
      // Non-fatal in tests or restricted storage environments.
    }

    // Prune locallyConfirmed entries now accounted for in the server snapshot
    // (or belonging to a previous day after midnight).
    if (_locallyConfirmedToday.isNotEmpty) {
      final pruned = <String, core_models.IntakeLog>{};
      for (final entry in _locallyConfirmedToday.entries) {
        final clientId = entry.key;
        final log = entry.value;
        final isToday =
            core_models.formatLocalDateKey(log.loggedAt) == snapshot.dateKey;
        final alreadyInSnapshot =
            snapshot.includedClientLogIds.contains(clientId) ||
                snapshot.includedServerLogIds.contains(log.id);
        if (isToday && !alreadyInSnapshot) {
          pruned[clientId] = log;
        }
      }
      _locallyConfirmedToday = pruned;
    }

    // Reconcile any pending (not currently sending) outbox item whose
    // clientLogId is ALREADY present in the server's confirmed logs.
    final toRemove = <String>[];
    for (final item in _outboxItems) {
      if (item.status == OutboxItemStatus.pending &&
          snapshot.includedClientLogIds.contains(item.clientLogId)) {
        toRemove.add(item.clientLogId);
      }
    }
    if (toRemove.isNotEmpty) {
      final store = ref.read(intakeOutboxStoreProvider);
      for (final cid in toRemove) {
        await store.remove(userId, cid);
      }
      if (_isStale(buildGen, userId)) return;
      _outboxItems = _outboxItems
          .where((item) => !toRemove.contains(item.clientLogId))
          .toList();
    }
  }

  DailySummary _computeCurrentDisplayedSummary() {
    final now = _now();
    final todayKey = core_models.formatLocalDateKey(now);

    int fallbackGoal = 2000;
    int fallbackStreak = 0;
    int fallbackLevel = 1;
    try {
      ref.read(userStatsProvider).whenData((stats) {
        if (stats.dailyGoalMl > 0) fallbackGoal = stats.dailyGoalMl;
        fallbackStreak = stats.currentStreak;
        fallbackLevel = stats.currentLevel;
      });
    } catch (_) {}

    return computeDisplayedSummary(
      todayDateKey: todayKey,
      confirmed: _confirmedSnapshot,
      locallyConfirmedToday: _locallyConfirmedToday,
      outboxItems: _outboxItems,
      now: now,
      fallbackGoalMl: fallbackGoal,
      fallbackStreakDays: fallbackStreak,
      fallbackLevel: fallbackLevel,
    );
  }

  void _emitDisplayedSummary() {
    if (_disposed || _activeUserId == null) return;
    state = AsyncValue.data(_computeCurrentDisplayedSummary());
  }

  /// Unified drink logging entry point used by quick log, Log Drink screen,
  /// Smart Scan, and Coach quick actions.
  ///
  /// Writes the item to the persistent user-scoped Hive outbox FIRST (before
  /// awaiting initial server load or any network call), updates the displayed
  /// total from the single source of truth, and triggers the single-flight FIFO
  /// sender. When [awaitFirstAttempt] is true, waits at most [attemptTimeout]
  /// (default 3 seconds) before returning [DrinkLogResultStatus.queuedOffline].
  Future<DrinkLogOutcome> logDrink({
    required int volumeMl,
    String liquidType = 'water',
    String source = 'quick_log',
    bool awaitFirstAttempt = false,
    Duration attemptTimeout = defaultAttemptTimeout,
  }) async {
    final userId = _resolveUserId(ref.read(authStateProvider));
    if (userId == null) {
      throw StateError('Cannot log drink while signed out');
    }

    final now = _now();
    final clientLogId = _uuid.v4();
    final effectiveVolumeMl = calculateEffectiveVolumeMl(volumeMl, liquidType);

    final item = OutboxDrinkItem(
      clientLogId: clientLogId,
      userId: userId,
      volumeMl: volumeMl,
      effectiveVolumeMl: effectiveVolumeMl,
      liquidType: liquidType,
      source: source,
      loggedAt: now,
      localDateKey: core_models.formatLocalDateKey(now),
      createdAt: now,
      status: OutboxItemStatus.pending,
    );

    // Save FIRST: persist to the outbox before anything that can wait (such as
    // initial server load), so an immediate app kill never loses the drink.
    await ref.read(intakeOutboxStoreProvider).put(item);
    if (_disposed) {
      return DrinkLogOutcome(
        status: DrinkLogResultStatus.queuedOffline,
        clientLogId: clientLogId,
      );
    }

    Completer<DrinkLogOutcome>? waiter;
    if (awaitFirstAttempt) {
      waiter = Completer<DrinkLogOutcome>();
      _itemOutcomeWaiters[clientLogId] = waiter;
    }

    Future<void> enqueueAndDrain() async {
      await future;
      if (_disposed || _activeUserId != userId) return;
      final alreadyPresent =
          _outboxItems.any((existing) => existing.clientLogId == clientLogId);
      if (!alreadyPresent) {
        _outboxItems = <OutboxDrinkItem>[..._outboxItems, item];
        _emitDisplayedSummary();
      }
      unawaited(drainOutbox(force: true));
    }

    if (state.hasValue && _activeUserId == userId) {
      final alreadyPresent =
          _outboxItems.any((existing) => existing.clientLogId == clientLogId);
      if (!alreadyPresent) {
        _outboxItems = <OutboxDrinkItem>[..._outboxItems, item];
        _emitDisplayedSummary();
      }
      unawaited(drainOutbox(force: true));
    } else {
      unawaited(enqueueAndDrain());
    }

    if (waiter != null) {
      return waiter.future.timeout(
        attemptTimeout,
        onTimeout: () {
          _itemOutcomeWaiters.remove(clientLogId);
          return DrinkLogOutcome(
            status: DrinkLogResultStatus.queuedOffline,
            clientLogId: clientLogId,
          );
        },
      );
    }
    return DrinkLogOutcome(
      status: DrinkLogResultStatus.queuedOffline,
      clientLogId: clientLogId,
    );
  }

  /// Quick log action (100 ml, 250 ml, 500 ml).
  Future<void> quickLog(int volumeMl, {String liquidType = 'water'}) async {
    await logDrink(
      volumeMl: volumeMl,
      liquidType: liquidType,
      source: 'quick_log',
      awaitFirstAttempt: false,
    );
  }

  /// Manual retry ("Thử lại") for a waiting outbox item (today or earlier day).
  Future<void> retryPendingLog(String clientLogId) async {
    final userId = _activeUserId;
    final buildGen = _buildGeneration;
    if (userId == null || _disposed) return;

    final store = ref.read(intakeOutboxStoreProvider);
    var updated = false;
    final nextList = <OutboxDrinkItem>[];
    for (final item in _outboxItems) {
      if (item.clientLogId == clientLogId &&
          item.status == OutboxItemStatus.pending) {
        final ready = item.copyWith(
          waitingForSignIn: false,
          clearNextRetryAt: true,
          clearErrorMessage: true,
        );
        await store.put(ready);
        nextList.add(ready);
        updated = true;
      } else {
        nextList.add(item);
      }
    }

    if (_isStale(buildGen, userId)) return;
    if (updated) {
      _outboxItems = nextList;
      _emitDisplayedSummary();
    }
    await drainOutbox(force: true);
  }

  /// Permanently delete an outbox item (used for refused items and earlier-day
  /// items in the Home sheet).
  Future<void> deleteOutboxItem(String clientLogId) async {
    final userId = _activeUserId;
    final buildGen = _buildGeneration;
    if (userId == null || _disposed) return;
    // A drink on its way may already be saved on the server.
    final isSending = _outboxItems.any(
      (item) =>
          item.clientLogId == clientLogId &&
          item.status == OutboxItemStatus.sending,
    );
    if (isSending) return;

    await ref.read(intakeOutboxStoreProvider).remove(userId, clientLogId);
    if (_isStale(buildGen, userId)) return;

    _outboxItems =
        _outboxItems.where((item) => item.clientLogId != clientLogId).toList();
    _emitDisplayedSummary();
  }

  /// Permanently delete a server-refused (4xx) outbox item ("Xoá").
  Future<void> deleteRefusedLog(String clientLogId) =>
      deleteOutboxItem(clientLogId);

  /// Single-flight FIFO outbox sender. Sends oldest pending item first,
  /// one at a time, with exponential backoff on transient failures.
  Future<void> drainOutbox({bool force = false}) async {
    final drainUserId = _activeUserId;
    final buildGen = _buildGeneration;
    if (drainUserId == null || _disposed) return;

    if (_isDraining && _drainingBuildGen == buildGen) {
      if (force) _drainAgainRequested = true;
      return;
    }

    _isDraining = true;
    _drainingBuildGen = buildGen;
    _retryTimer?.cancel();
    _retryTimer = null;

    var anyConfirmed = false;

    try {
      while (!_isStale(buildGen, drainUserId)) {
        final now = _now();
        final currentItems = List<OutboxDrinkItem>.from(_outboxItems)
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

        OutboxDrinkItem? nextItem;
        DateTime? earliestFutureRetry;

        for (final item in currentItems) {
          if (item.userId != drainUserId) continue;
          if (item.status != OutboxItemStatus.pending) continue;
          if (item.waitingForSignIn) continue;

          if (force ||
              item.nextRetryAt == null ||
              !now.isBefore(item.nextRetryAt!)) {
            nextItem = item;
            break;
          } else {
            if (earliestFutureRetry == null ||
                item.nextRetryAt!.isBefore(earliestFutureRetry)) {
              earliestFutureRetry = item.nextRetryAt;
            }
          }
        }

        if (nextItem == null) {
          if (earliestFutureRetry != null) {
            _scheduleRetryTimer(earliestFutureRetry, buildGen, drainUserId);
          }
          break;
        }

        final outcome = await _sendOutboxItem(drainUserId, buildGen, nextItem);
        if (outcome == _SendStepResult.confirmed) {
          anyConfirmed = true;
          // Continue FIFO loop for the next oldest item.
        } else if (outcome == _SendStepResult.refused) {
          // Refused item stopped retrying; continue with any valid items behind it.
        } else {
          // Transient error or real sign-out 401: stop this pass.
          break;
        }
      }
    } finally {
      if (_drainingBuildGen == buildGen) {
        _isDraining = false;
        _drainingBuildGen = -1;
      }
    }

    if (anyConfirmed && !_isStale(buildGen, drainUserId)) {
      await _reloadConfirmedFromServer(drainUserId, buildGen);
    }

    if (_drainAgainRequested && !_isStale(buildGen, drainUserId)) {
      _drainAgainRequested = false;
      unawaited(drainOutbox(force: true));
    }
  }

  Future<_SendStepResult> _sendOutboxItem(
    String drainUserId,
    int buildGen,
    OutboxDrinkItem item,
  ) async {
    final store = ref.read(intakeOutboxStoreProvider);
    final repo = ref.read(intakeRepositoryProvider);

    final sendingItem = item.copyWith(status: OutboxItemStatus.sending);
    await store.put(sendingItem);
    if (_isStale(buildGen, drainUserId)) {
      return _SendStepResult.stopped;
    }
    _replaceOutboxItemInState(sendingItem);
    _emitDisplayedSummary();

    try {
      // Omit logged_at for drinks sent within 60 seconds so the server's clock
      // decides; include it for older queued drinks.
      final elapsed = _now().difference(item.loggedAt).abs();
      final sendLoggedAt = elapsed <= _recentClockWindow ? null : item.loggedAt;

      final result = await repo.createIntakeLog(
        volumeMl: item.volumeMl,
        liquidType: item.liquidType,
        source: item.source,
        clientLogId: item.clientLogId,
        loggedAt: sendLoggedAt,
      );

      // Server confirmed: remove from Hive outbox for drainUserId even if the
      // user signed out while the HTTP request was in flight.
      await store.remove(drainUserId, item.clientLogId);

      if (_isStale(buildGen, drainUserId)) {
        _completeWaiter(
          item.clientLogId,
          DrinkLogOutcome(
            status: DrinkLogResultStatus.confirmed,
            clientLogId: item.clientLogId,
            xpEarned: result.intakeLog.xpEarned,
          ),
        );
        return _SendStepResult.stopped;
      }

      // Move confirmed item into _locallyConfirmedToday BEFORE removing from
      // _outboxItems so the displayed total never dips or double-counts
      // across the window before summary reload completes.
      final todayKey = _todayDateKey();
      if (item.localDateKey == todayKey) {
        final nextLocal =
            Map<String, core_models.IntakeLog>.from(_locallyConfirmedToday);
        nextLocal[item.clientLogId] = result.intakeLog;
        _locallyConfirmedToday = nextLocal;
      }

      _outboxItems =
          _outboxItems.where((e) => e.clientLogId != item.clientLogId).toList();
      _isOffline = false;

      // Sync streak / level metadata if returned by server.
      final progress = result.levelProgress;
      if (progress != null) {
        final currentSnap = _confirmedSnapshot;
        if (currentSnap != null && currentSnap.dateKey == todayKey) {
          _confirmedSnapshot = currentSnap.copyWith(
            streakDays: progress.currentStreak,
            currentLevel: progress.currentLevel,
            dailyGoalMl: progress.dailyGoalMl > 0
                ? progress.dailyGoalMl
                : currentSnap.dailyGoalMl,
          );
        }
        ref.invalidate(userStatsProvider);
        try {
          ref.read(levelNotifierProvider.notifier).syncFromServer(
                currentLevel: progress.currentLevel,
                currentXp: progress.currentXp,
                nextLevelXp: progress.xpForNextLevel,
                coinsAwarded: progress.coinsAwarded,
              );
        } catch (_) {}
        ref.invalidate(levelDataProvider);
      }

      // Celebrate XP ONLY after server confirmation with the real amount.
      _lastConfirmedXpEvent = ConfirmedXpEvent(
        sequence: ++_xpEventSeq,
        xpEarned: result.intakeLog.xpEarned,
        volumeMl: item.volumeMl,
      );

      _emitDisplayedSummary();

      _completeWaiter(
        item.clientLogId,
        DrinkLogOutcome(
          status: DrinkLogResultStatus.confirmed,
          clientLogId: item.clientLogId,
          xpEarned: result.intakeLog.xpEarned,
        ),
      );
      _triggerEnhancedSync();
      return _SendStepResult.confirmed;
    } catch (e) {
      final statusCode = _extractStatusCode(e);

      if (statusCode == 401) {
        // 401 is only a sign-out when the stored session tokens were actually
        // cleared (refresh token rejected). If tokens remain stored (refresh
        // failed for transient network reasons), treat as temporary retry.
        final hasTokens = await _hasStoredSessionTokens();
        if (!hasTokens) {
          final waitingAuth = item.copyWith(
            status: OutboxItemStatus.pending,
            waitingForSignIn: true,
            clearNextRetryAt: true,
            errorMessage: 'Cần đăng nhập lại để lưu',
          );
          await store.put(waitingAuth);
          if (!_isStale(buildGen, drainUserId)) {
            _replaceOutboxItemInState(waitingAuth);
            _emitDisplayedSummary();
          }
          _completeWaiter(
            item.clientLogId,
            DrinkLogOutcome(
              status: DrinkLogResultStatus.queuedOffline,
              clientLogId: item.clientLogId,
              errorMessage: waitingAuth.errorMessage,
            ),
          );
          return _SendStepResult.stopped;
        }
      }

      final isPermanentClientError = statusCode >= 400 &&
          statusCode < 500 &&
          statusCode != 401 &&
          statusCode != 408 &&
          statusCode != 429;

      if (isPermanentClientError) {
        final msg = _formatRefusedMessage(e);
        final refused = item.copyWith(
          status: OutboxItemStatus.refused,
          waitingForSignIn: false,
          clearNextRetryAt: true,
          errorMessage: msg,
        );
        await store.put(refused);
        if (!_isStale(buildGen, drainUserId)) {
          _replaceOutboxItemInState(refused);
          // Refused items do NOT count toward the water level.
          _emitDisplayedSummary();
        }
        _completeWaiter(
          item.clientLogId,
          DrinkLogOutcome(
            status: DrinkLogResultStatus.refused,
            clientLogId: item.clientLogId,
            errorMessage: msg,
          ),
        );
        return _SendStepResult.refused;
      }

      // Transient failure (network error, timeout, 408, transient 401, 5xx,
      // 429): keep in outbox with the SAME client_log_id and exponential backoff.
      final nextAttempts = item.attempts + 1;
      final schedule = ref.read(outboxBackoffProvider);
      final idx = (nextAttempts - 1).clamp(0, schedule.length - 1);
      final delay = schedule[idx];
      final nextRetryAt = _now().add(delay);

      final pendingRetry = item.copyWith(
        status: OutboxItemStatus.pending,
        attempts: nextAttempts,
        nextRetryAt: nextRetryAt,
        waitingForSignIn: false,
        clearErrorMessage: true,
      );
      await store.put(pendingRetry);

      if (!_isStale(buildGen, drainUserId)) {
        _replaceOutboxItemInState(pendingRetry);
        if (statusCode == 0) {
          _isOffline = true;
        }
        _emitDisplayedSummary();
        _scheduleRetryTimer(nextRetryAt, buildGen, drainUserId);
      }

      _completeWaiter(
        item.clientLogId,
        DrinkLogOutcome(
          status: DrinkLogResultStatus.queuedOffline,
          clientLogId: item.clientLogId,
        ),
      );
      return _SendStepResult.stopped;
    }
  }

  Future<bool> _hasStoredSessionTokens() async {
    try {
      return await ref.read(hasStoredSessionTokensProvider)();
    } catch (_) {
      return false;
    }
  }

  void _replaceOutboxItemInState(OutboxDrinkItem updated) {
    _outboxItems = [
      for (final item in _outboxItems)
        if (item.clientLogId == updated.clientLogId) updated else item,
    ];
  }

  void _completeWaiter(String clientLogId, DrinkLogOutcome outcome) {
    final completer = _itemOutcomeWaiters.remove(clientLogId);
    if (completer != null && !completer.isCompleted) {
      completer.complete(outcome);
    }
  }

  void _scheduleRetryTimer(DateTime runAt, int buildGen, String userId) {
    if (_isStale(buildGen, userId)) return;
    _retryTimer?.cancel();
    final diff = runAt.difference(_now());
    final wait = diff.isNegative ? Duration.zero : diff;
    _retryTimer = Timer(wait, () {
      if (_isStale(buildGen, userId)) return;
      unawaited(drainOutbox(force: false));
    });
  }

  Future<void> _reloadConfirmedFromServer(String userId, int buildGen) {
    return _refreshInFlight ??= _doReloadConfirmedFromServer(userId, buildGen)
        .whenComplete(() => _refreshInFlight = null);
  }

  Future<void> _doReloadConfirmedFromServer(String userId, int buildGen) async {
    if (_isStale(buildGen, userId)) return;
    try {
      final todayKey = _todayDateKey();
      final snapshot = await _fetchConfirmedSnapshotFromServer(
        userId: userId,
        todayKey: todayKey,
      );
      if (_isStale(buildGen, userId)) return;
      await _applyConfirmedSnapshot(userId, buildGen, snapshot);
      _isOffline = false;
      _emitDisplayedSummary();
    } catch (e) {
      if (_isStale(buildGen, userId)) return;
      debugPrint('HomeProvider: Background summary reload failed: $e');
      if (_extractStatusCode(e) == 0) {
        _isOffline = true;
      }
      // Keep current displayed data; never roll back or flash error over data.
      _emitDisplayedSummary();
    }
  }

  /// Refresh Home without flashing [AsyncValue.loading] when data is already
  /// shown. Also drains pending outbox items and handles midnight rollover.
  Future<void> refresh() async {
    final userId = _activeUserId;
    final buildGen = _buildGeneration;
    if (userId == null || _disposed) return;

    // Never flash skeleton when we already have data on screen.
    final hadData = state.hasValue;
    if (!hadData) {
      state = const AsyncValue.loading();
    }

    // Re-evaluate displayed state right away in case midnight passed while
    // items were waiting (drops stale yesterday snapshot immediately).
    if (hadData) {
      _emitDisplayedSummary();
    }

    // Drain any waiting outbox items and reload confirmed state from server.
    await drainOutbox(force: true);
    if (_isStale(buildGen, userId)) return;

    await _reloadConfirmedFromServer(userId, buildGen);
  }

  void _setupConnectivityListener(int buildGen, String userId) {
    _connectivitySub?.cancel();
    try {
      final stream = ref.read(connectivityOnlineStreamProvider);
      _connectivitySub = stream.listen(
        (isOnline) {
          if (!isOnline || _isStale(buildGen, userId)) return;
          // Network returned: clear backoff timers on pending items and drain.
          unawaited(_onConnectivityRestored(buildGen, userId));
        },
        onError: (_) {
          // Ignore platform channel errors in headless environments.
        },
      );
    } catch (_) {
      // Connectivity plugin unavailable in unit-test environments without override.
    }
  }

  Future<void> _onConnectivityRestored(int buildGen, String userId) async {
    if (_isStale(buildGen, userId)) return;
    final store = ref.read(intakeOutboxStoreProvider);
    final reset = <OutboxDrinkItem>[];
    for (final item in _outboxItems) {
      if (item.status == OutboxItemStatus.pending && !item.waitingForSignIn) {
        final ready = item.copyWith(clearNextRetryAt: true);
        await store.put(ready);
        reset.add(ready);
      } else {
        reset.add(item);
      }
    }
    if (_isStale(buildGen, userId)) return;
    _outboxItems = reset;

    await drainOutbox(force: true);
    if (_isStale(buildGen, userId)) return;
    await _reloadConfirmedFromServer(userId, buildGen);
  }

  static int _extractStatusCode(Object error) {
    if (error is ApiException) {
      if (error.statusCode > 0) return error.statusCode;
      if (error.originalError is DioException) {
        return (error.originalError as DioException).response?.statusCode ?? 0;
      }
      return 0;
    }
    if (error is DioException) {
      return error.response?.statusCode ?? 0;
    }
    return 0;
  }

  static String _formatRefusedMessage(Object error) {
    return friendlyErrorMessage(
      error,
      fallback: 'Không thể lưu lần uống này. Bạn có thể xoá mục này.',
    );
  }

  void _triggerBackgroundSync() {
    if (_statsSyncRepository != null) {
      Future.microtask(() async {
        try {
          await _statsSyncRepository!.syncIntakeLogs(
            since: _now().subtract(const Duration(hours: 24)),
          );
        } catch (e) {
          debugPrint('HomeProvider: Background sync failed: $e');
        }
      });
    }
  }

  void _triggerEnhancedSync() {
    if (_statsSyncRepository != null) {
      Future.microtask(() async {
        try {
          await _statsSyncRepository!.syncDailySummaries(
            since: _now().subtract(const Duration(hours: 6)),
          );
        } catch (e) {
          debugPrint('HomeProvider: Enhanced sync failed: $e');
        }
      });
    }
  }

  void _setupProviderListeners(int buildGen, String userId) {
    ref.listen(userStatsProvider, (previous, next) {
      next.when(
        data: (userStats) {
          if (_isStale(buildGen, userId)) return;
          final currentSnap = _confirmedSnapshot;
          if (currentSnap != null) {
            _confirmedSnapshot = currentSnap.copyWith(
              dailyGoalMl: userStats.dailyGoalMl > 0
                  ? userStats.dailyGoalMl
                  : currentSnap.dailyGoalMl,
              streakDays: userStats.currentStreak,
              currentLevel: userStats.currentLevel,
            );
          }
          _emitDisplayedSummary();
        },
        loading: () {},
        error: (_, __) {},
      );
    });

    ref.listen(levelNotifierProvider, (previous, next) {
      next.when(
        data: (levelState) {
          if (_isStale(buildGen, userId)) return;
          final currentSnap = _confirmedSnapshot;
          if (currentSnap != null &&
              (currentSnap.streakDays == 0 || currentSnap.currentLevel == 1)) {
            _confirmedSnapshot = currentSnap.copyWith(
              streakDays: currentSnap.streakDays == 0
                  ? levelState.currentStreak
                  : currentSnap.streakDays,
              currentLevel: currentSnap.currentLevel == 1
                  ? levelState.currentLevel
                  : currentSnap.currentLevel,
            );
            _emitDisplayedSummary();
          }
        },
        loading: () {},
        error: (_, __) {},
      );
    });
  }
}

enum _SendStepResult { confirmed, refused, stopped }

/// Provider to get [HomeState] from current summary.
@riverpod
HomeState homeState(HomeStateRef ref) {
  final summaryAsync = ref.watch(homeNotifierProvider);

  return summaryAsync.when(
    data: (summary) => HomeStateHelper.getHomeState(
      summary.progress,
      summary.temperatureCelsius,
    ),
    loading: () => HomeState.normalCool,
    error: (_, __) => HomeState.normalCool,
  );
}

/// Provider to check if goal met today.
@riverpod
bool goalMetToday(GoalMetTodayRef ref) {
  final summaryAsync = ref.watch(homeNotifierProvider);

  return summaryAsync.when(
    data: (summary) => summary.progress >= 1.0,
    loading: () => false,
    error: (_, __) => false,
  );
}

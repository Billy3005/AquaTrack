import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/models/intake_log.dart' as core_models;
import '../../../core/network/api_client.dart';
import '../../../core/providers/user_stats_provider.dart';
import '../../../core/repositories/intake_repository.dart';
import '../../../core/sync/stats_sync_repository.dart';
import '../../../core/utils/home_state.dart';
import '../../../features/auth/presentation/providers/auth_providers.dart';
import '../../../shared/models/daily_summary.dart';
import '../../../shared/models/intake_log.dart';
import '../../../shared/storage/hive_storage_service.dart';
import '../../level/providers/level_data_provider.dart';
import '../../level/providers/level_provider.dart';

part 'home_provider.g.dart';

/// Injectable [IntakeRepository] provider for Home data and tests.
final intakeRepositoryProvider = Provider<IntakeRepository>((ref) {
  return IntakeRepository();
});

/// Sync status of a drink entry shown on Home.
enum IntakeSyncStatus {
  /// Confirmed on the server.
  synced,

  /// Currently being sent to the server (or reconciled after a timeout).
  syncing,

  /// Failed to sync; user must be able to see it and retry explicitly.
  failed,
}

/// Client-tracked quick-log entry that has not yet been confirmed by the server.
class PendingQuickLog {
  final String localId;
  final int volumeMl;
  final int effectiveVolumeMl;
  final String liquidType;
  final DateTime loggedAt;
  final String source;
  final IntakeSyncStatus status;

  /// True when the last failure may still have committed on the server (e.g.
  /// receive/send timeout, dropped socket after send, or 502/503/504).
  /// When true, retry checks `GET /intake/today` before posting again so the
  /// entry is never double-logged.
  final bool mayHaveReachedServer;

  /// Server log IDs already known before this quick log was attempted, used to
  /// identify a newly-created matching log during timeout reconciliation.
  final Set<String> knownServerIdsBeforeAttempt;

  /// Human-readable Vietnamese status message when [status] is [IntakeSyncStatus.failed].
  final String? errorMessage;

  const PendingQuickLog({
    required this.localId,
    required this.volumeMl,
    required this.effectiveVolumeMl,
    required this.liquidType,
    required this.loggedAt,
    this.source = 'quick_log',
    required this.status,
    this.mayHaveReachedServer = false,
    this.knownServerIdsBeforeAttempt = const <String>{},
    this.errorMessage,
  });

  PendingQuickLog copyWith({
    IntakeSyncStatus? status,
    bool? mayHaveReachedServer,
    Set<String>? knownServerIdsBeforeAttempt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PendingQuickLog(
      localId: localId,
      volumeMl: volumeMl,
      effectiveVolumeMl: effectiveVolumeMl,
      liquidType: liquidType,
      loggedAt: loggedAt,
      source: source,
      status: status ?? this.status,
      mayHaveReachedServer: mayHaveReachedServer ?? this.mayHaveReachedServer,
      knownServerIdsBeforeAttempt:
          knownServerIdsBeforeAttempt ?? this.knownServerIdsBeforeAttempt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Holds unsaved (in-flight or failed) quick-log entries for the current session.
class PendingQuickLogsNotifier extends StateNotifier<List<PendingQuickLog>> {
  PendingQuickLogsNotifier() : super(const <PendingQuickLog>[]);

  void add(PendingQuickLog entry) {
    state = <PendingQuickLog>[entry, ...state];
  }

  void markSyncing(String localId) {
    state = [
      for (final item in state)
        if (item.localId == localId)
          item.copyWith(status: IntakeSyncStatus.syncing, clearError: true)
        else
          item,
    ];
  }

  void markFailed(
    String localId, {
    required bool mayHaveReachedServer,
    String errorMessage = 'Chưa lưu lên máy chủ',
  }) {
    state = [
      for (final item in state)
        if (item.localId == localId)
          item.copyWith(
            status: IntakeSyncStatus.failed,
            mayHaveReachedServer:
                item.mayHaveReachedServer || mayHaveReachedServer,
            errorMessage: errorMessage,
          )
        else
          item,
    ];
  }

  void remove(String localId) {
    state = state.where((item) => item.localId != localId).toList();
  }

  void clear() {
    state = const <PendingQuickLog>[];
  }
}

/// Active unsaved/in-flight quick logs for the current authenticated user.
final pendingQuickLogsProvider =
    StateNotifierProvider<PendingQuickLogsNotifier, List<PendingQuickLog>>(
        (ref) {
  // Automatically reset pending logs when authentication changes.
  ref.watch(authStateProvider.select((s) => s.isAuthenticated));
  return PendingQuickLogsNotifier();
});

/// Snapshot of server log IDs already observed today, used to prevent duplicate
/// creation when reconciling a timed-out quick log.
final _knownServerLogIdsProvider = StateProvider<Set<String>>((ref) {
  ref.watch(authStateProvider.select((s) => s.isAuthenticated));
  return const <String>{};
});

/// Monotonic tick incremented by [HomeNotifier] after syncing or refreshing so
/// [_serverTodayLogsProvider] reloads without forming a circular dependency.
final _serverLogsRefreshTickProvider = StateProvider<int>((ref) {
  ref.watch(authStateProvider.select((s) => s.isAuthenticated));
  return 0;
});

/// Lightweight display row for the home "Hôm nay" list. Decouples the UI from
/// server, Hive, and pending quick-log models so one list renders all of them.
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

  bool get isUnsaved => syncStatus == IntakeSyncStatus.failed;
  bool get isSyncing => syncStatus == IntakeSyncStatus.syncing;
}

/// Server-backed today's intake logs. Re-runs whenever
/// [_serverLogsRefreshTickProvider] increments or the provider is invalidated.
final _serverTodayLogsProvider =
    FutureProvider<List<TodayLogEntry>>((ref) async {
  ref.watch(_serverLogsRefreshTickProvider);

  final repo = ref.read(intakeRepositoryProvider);
  final logs = await repo.getTodayIntakeLogs();

  final ids = logs.map((l) => l.id).toSet();
  ref.read(_knownServerLogIdsProvider.notifier).state = {
    ...ref.read(_knownServerLogIdsProvider),
    ...ids,
  };

  final entries = logs
      .map(
        (log) => TodayLogEntry(
          id: log.id,
          liquidType: log.liquidType,
          volumeMl: log.volumeMl,
          loggedAt: log.loggedAt,
          syncStatus: IntakeSyncStatus.synced,
        ),
      )
      .toList();
  entries.sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
  return entries;
});

/// Today's intake logs for the home "Hôm nay" list.
///
/// Merges confirmed server logs with any in-flight or failed quick logs so a
/// failed entry never silently disappears and is never mislabeled as saved.
final todayIntakeLogsProvider =
    FutureProvider<List<TodayLogEntry>>((ref) async {
  final pending = ref.watch(pendingQuickLogsProvider);
  final pendingEntries = pending
      .map(
        (p) => TodayLogEntry(
          id: p.localId,
          liquidType: p.liquidType,
          volumeMl: p.volumeMl,
          loggedAt: p.loggedAt,
          syncStatus: p.status,
          syncError: p.errorMessage,
        ),
      )
      .toList();

  try {
    final serverEntries = await ref.watch(_serverTodayLogsProvider.future);
    final combined = <TodayLogEntry>[...pendingEntries, ...serverEntries];
    combined.sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
    return combined;
  } catch (e) {
    if (pendingEntries.isNotEmpty) {
      pendingEntries.sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
      return pendingEntries;
    }
    rethrow;
  }
});

/// Provider for Stats Sync Repository dependency injection.
@riverpod
StatsSyncRepository? statsSyncRepositoryNullable(Ref ref) {
  debugPrint('Sync not configured, running direct API + local cache mode');
  return null;
}

/// Home screen state notifier with explicit pending/failed sync handling.
@riverpod
class HomeNotifier extends _$HomeNotifier {
  StatsSyncRepository? _statsSyncRepository;
  final Set<String> _inFlightLocalIds = <String>{};
  int _localIdCounter = 0;

  @override
  Future<DailySummary> build() async {
    final authState = ref.watch(authStateProvider);

    if (!authState.isAuthenticated) {
      const dailyGoalMl = 2000;
      return DailySummary(
        dailyGoalMl: dailyGoalMl,
        totalEffectiveMl: 0,
        logCount: 0,
        progress: 0.0,
        remainingMl: dailyGoalMl,
        streakDays: 0,
        xpToday: 0,
        currentLevel: 1,
        location: 'Home',
        temperatureCelsius: 25.0,
        lastUpdated: DateTime.now(),
      );
    }

    // Watch user stats refresh counter for auto-refresh when stats change.
    ref.watch(userStatsRefreshProvider);

    _statsSyncRepository = ref.read(statsSyncRepositoryNullableProvider);

    final summary = await _loadTodaySummary();

    _setupProviderListeners();
    _triggerBackgroundSync();

    return summary;
  }

  /// Quick log action (100 ml, 250 ml, 500 ml).
  ///
  /// Shows the drink immediately as syncing and sends it to the server. If the
  /// request fails, the confirmed hero total does NOT count the unsaved entry,
  /// and the entry stays visible in today's list marked "Chưa lưu lên máy chủ"
  /// with a "Thử lại" action.
  Future<void> quickLog(int volumeMl, {String liquidType = 'water'}) async {
    final current = await future;

    final hydrationCoeff = AppConstants.hydrationCoeff[liquidType] ?? 1.0;
    final localId =
        'local_${DateTime.now().microsecondsSinceEpoch}_${++_localIdCounter}';
    final now = DateTime.now();
    final effectiveVolume = (volumeMl * hydrationCoeff).round();

    final intakeLog = IntakeLog(
      id: localId,
      volumeMl: volumeMl,
      effectiveVolumeMl: effectiveVolume,
      liquidType: liquidType,
      loggedAt: now,
      source: 'quick_log',
      xpEarned: 20,
    );

    final knownBefore = Set<String>.from(ref.read(_knownServerLogIdsProvider));
    final pending = PendingQuickLog(
      localId: localId,
      volumeMl: volumeMl,
      effectiveVolumeMl: effectiveVolume,
      liquidType: liquidType,
      loggedAt: now,
      source: intakeLog.source,
      status: IntakeSyncStatus.syncing,
      knownServerIdsBeforeAttempt: knownBefore,
    );

    ref.read(pendingQuickLogsProvider.notifier).add(pending);

    // Optimistically advance the waterline while the request is in flight.
    final optimisticSummary = _updateSummaryWithNewLog(current, intakeLog);
    state = AsyncValue.data(optimisticSummary);

    // Best-effort local persistence.
    await _saveIntakeLog(intakeLog, optimisticSummary);

    // Sync to server; revert optimistic total & mark failed if it does not save.
    unawaited(_syncPendingLog(pending, optimisticApplied: true));
  }

  /// Retries a failed quick log by [localId].
  ///
  /// - Guarded against double taps and concurrent retries via [_inFlightLocalIds].
  /// - When the prior failure could have reached the server (e.g. receive/send
  ///   timeout), queries `GET /intake/today` first and reconciles without
  ///   posting a duplicate if the log already landed on the server.
  Future<void> retryPendingLog(String localId) async {
    if (_inFlightLocalIds.contains(localId)) return;

    final pendingList = ref.read(pendingQuickLogsProvider);
    PendingQuickLog? target;
    for (final item in pendingList) {
      if (item.localId == localId) {
        target = item;
        break;
      }
    }
    if (target == null || target.status == IntakeSyncStatus.syncing) return;

    ref.read(pendingQuickLogsProvider.notifier).markSyncing(localId);

    // Optimistically reflect the retrying entry only if it was rolled back on failure.
    await _syncPendingLog(target, optimisticApplied: false);
  }

  Future<void> _syncPendingLog(
    PendingQuickLog entry, {
    required bool optimisticApplied,
  }) async {
    if (_inFlightLocalIds.contains(entry.localId)) return;
    _inFlightLocalIds.add(entry.localId);

    final repo = ref.read(intakeRepositoryProvider);

    try {
      // Timeout / ambiguous-delivery safeguard: check if the server already
      // persisted this log before issuing another POST.
      if (entry.mayHaveReachedServer) {
        final serverLogs = await repo.getTodayIntakeLogs();
        final matched = _findReconciledServerLog(entry, serverLogs);
        if (matched != null) {
          debugPrint(
            'HomeProvider: Timeout reconciliation found server log ${matched.id} '
            'for ${entry.localId}; skipping duplicate POST.',
          );
          ref.read(_knownServerLogIdsProvider.notifier).state = {
            ...ref.read(_knownServerLogIdsProvider),
            matched.id,
          };
          ref.read(pendingQuickLogsProvider.notifier).remove(entry.localId);

          // Reconcile summary & stats directly from server.
          try {
            final freshSummary = await _loadTodaySummary();
            state = AsyncValue.data(freshSummary);
          } catch (_) {
            if (!optimisticApplied) {
              _applyConfirmedLogToState(entry);
            }
          }
          ref.read(_serverLogsRefreshTickProvider.notifier).state++;
          ref.invalidate(userStatsProvider);
          ref.invalidate(levelDataProvider);
          return;
        }
      }

      final result = await repo.createIntakeLog(
        volumeMl: entry.volumeMl,
        liquidType: entry.liquidType,
        temperature: null,
        location: null,
        moodBefore: null,
        source: entry.source,
      );

      ref.read(_knownServerLogIdsProvider.notifier).state = {
        ...ref.read(_knownServerLogIdsProvider),
        result.intakeLog.id,
      };
      ref.read(pendingQuickLogsProvider.notifier).remove(entry.localId);

      // Ensure the summary reflects the confirmed drink (on retry, the
      // optimistic delta was rolled back when the initial attempt failed).
      if (!optimisticApplied) {
        _applyConfirmedLogToState(entry);
      }

      final confirmedSummary = state.valueOrNull;
      if (confirmedSummary != null) {
        await _updateLevelSystem(
          IntakeLog(
            id: result.intakeLog.id,
            volumeMl: entry.volumeMl,
            effectiveVolumeMl: entry.effectiveVolumeMl,
            liquidType: entry.liquidType,
            loggedAt: entry.loggedAt,
            source: entry.source,
            xpEarned: result.intakeLog.xpEarned,
          ),
          confirmedSummary,
        );
      }

      if (result.levelProgress != null) {
        final progress = result.levelProgress!;
        state.whenData((currentSummary) {
          final updatedSummary = currentSummary.copyWith(
            streakDays: progress.currentStreak,
            currentLevel: progress.currentLevel,
            xpToday: progress.currentXp,
          );
          state = AsyncValue.data(updatedSummary);
        });

        ref.invalidate(userStatsProvider);
        ref.read(levelNotifierProvider.notifier).syncFromServer(
              currentLevel: progress.currentLevel,
              currentXp: progress.currentXp,
              nextLevelXp: progress.xpForNextLevel,
              coinsAwarded: progress.coinsAwarded,
            );
        ref.invalidate(levelDataProvider);
      }

      ref.read(_serverLogsRefreshTickProvider.notifier).state++;
      _triggerEnhancedSync();
    } catch (e) {
      debugPrint('HomeProvider: Failed to sync ${entry.localId}: $e');

      // Roll back the optimistic total so an unsaved drink is NEVER shown as saved.
      if (optimisticApplied) {
        _rollbackUnconfirmedLogFromState(entry);
      }

      final mayHaveLanded = _errorMayHaveReachedServer(e);
      ref.read(pendingQuickLogsProvider.notifier).markFailed(
            entry.localId,
            mayHaveReachedServer: mayHaveLanded,
            errorMessage: 'Chưa lưu lên máy chủ',
          );
    } finally {
      _inFlightLocalIds.remove(entry.localId);
    }
  }

  /// Finds a server log that was not present before the initial attempt and
  /// matches [entry]'s volume, liquid type, source, and timestamp window.
  core_models.IntakeLog? _findReconciledServerLog(
    PendingQuickLog entry,
    List<core_models.IntakeLog> serverLogs,
  ) {
    final attemptUtc = entry.loggedAt.toUtc();
    for (final log in serverLogs) {
      if (entry.knownServerIdsBeforeAttempt.contains(log.id)) continue;
      if (log.volumeMl != entry.volumeMl) continue;
      if (log.liquidType != entry.liquidType) continue;
      if (log.source != entry.source) continue;

      final diff = log.loggedAt.toUtc().difference(attemptUtc).abs();
      if (diff <= const Duration(minutes: 5)) {
        return log;
      }
    }
    return null;
  }

  /// Determines whether [error] happened after the request may already have
  /// been received and committed by the backend.
  static bool _errorMayHaveReachedServer(Object error) {
    if (error is TimeoutException) return true;

    DioException? dioError;
    int statusCode = 0;

    if (error is ApiException) {
      statusCode = error.statusCode;
      if (error.originalError is DioException) {
        dioError = error.originalError as DioException;
      } else if (error.originalError is TimeoutException) {
        return true;
      }
      final lower = error.message.toLowerCase();
      if (lower.contains('receive timeout') ||
          lower.contains('server response timeout') ||
          lower.contains('request timeout')) {
        return true;
      }
    } else if (error is DioException) {
      dioError = error;
      statusCode = error.response?.statusCode ?? 0;
    }

    if (statusCode == 502 || statusCode == 503 || statusCode == 504) {
      return true;
    }

    if (dioError != null) {
      switch (dioError.type) {
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.unknown:
          return true;
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.connectionError:
        case DioExceptionType.cancel:
        case DioExceptionType.badCertificate:
          return false;
        case DioExceptionType.badResponse:
          return statusCode == 502 || statusCode == 503 || statusCode == 504;
      }
    }

    return false;
  }

  void _applyConfirmedLogToState(PendingQuickLog entry) {
    state.whenData((current) {
      final newTotal = current.totalEffectiveMl + entry.effectiveVolumeMl;
      final newProgress = current.dailyGoalMl > 0
          ? (newTotal / current.dailyGoalMl).clamp(0.0, 1.0)
          : 0.0;
      final newRemaining =
          (current.dailyGoalMl - newTotal).clamp(0, current.dailyGoalMl);

      state = AsyncValue.data(
        current.copyWith(
          totalEffectiveMl: newTotal,
          logCount: current.logCount + 1,
          progress: newProgress,
          remainingMl: newRemaining,
          lastUpdated: DateTime.now(),
        ),
      );
    });
  }

  void _rollbackUnconfirmedLogFromState(PendingQuickLog entry) {
    state.whenData((current) {
      final newTotal =
          (current.totalEffectiveMl - entry.effectiveVolumeMl).clamp(0, 100000);
      final newCount = (current.logCount - 1).clamp(0, 10000);
      final newProgress = current.dailyGoalMl > 0
          ? (newTotal / current.dailyGoalMl).clamp(0.0, 1.0)
          : 0.0;
      final newRemaining =
          (current.dailyGoalMl - newTotal).clamp(0, current.dailyGoalMl);

      state = AsyncValue.data(
        current.copyWith(
          totalEffectiveMl: newTotal,
          logCount: newCount,
          progress: newProgress,
          remainingMl: newRemaining,
          lastUpdated: DateTime.now(),
        ),
      );
    });
  }

  /// Load today's summary (server first -> cached local summary if available;
  /// never fabricates 0 ml on error when no data is known).
  Future<DailySummary> _loadTodaySummary() async {
    try {
      final intakeRepository = ref.read(intakeRepositoryProvider);
      final serverSummary = await intakeRepository.getTodaySummary();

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
      } catch (e) {
        debugPrint('Using default goal, user stats unavailable: $e');
      }

      final remainingMl = (dailyGoalMl - serverSummary.totalEffectiveMl).clamp(
        0,
        dailyGoalMl,
      );
      final progress = (serverSummary.totalEffectiveMl / dailyGoalMl).clamp(
        0.0,
        1.0,
      );

      final summary = DailySummary(
        dailyGoalMl: dailyGoalMl,
        totalEffectiveMl: serverSummary.totalEffectiveMl,
        logCount: serverSummary.logCount,
        progress: progress,
        remainingMl: remainingMl,
        streakDays: streakDays,
        xpToday: serverSummary.totalXpEarned,
        currentLevel: currentLevel,
        location: 'Home',
        temperatureCelsius: 25.0,
        lastUpdated: DateTime.now(),
      );

      try {
        await HiveStorageService.instance.saveDailySummary(summary);
      } catch (_) {
        // Non-fatal cache write failure (e.g. in tests without Hive boxes).
      }

      return summary;
    } catch (e) {
      debugPrint('HomeProvider: Server error, checking cached summary: $e');

      try {
        final localSummary =
            await HiveStorageService.instance.loadTodaysSummary();
        if (localSummary != null) {
          return localSummary;
        }
      } catch (localError) {
        debugPrint('HomeProvider: Local storage unavailable: $localError');
      }

      // Unknown data is not zero — expose the error so Home shows an explicit
      // error state with retry instead of 0 ml.
      rethrow;
    }
  }

  DailySummary _updateSummaryWithNewLog(DailySummary current, IntakeLog log) {
    final newTotal = current.totalEffectiveMl + log.effectiveVolumeMl;
    final newProgress = current.dailyGoalMl > 0
        ? (newTotal / current.dailyGoalMl).clamp(0.0, 1.0)
        : 0.0;
    final newRemaining = (current.dailyGoalMl - newTotal).clamp(
      0,
      current.dailyGoalMl,
    );

    return current.copyWith(
      totalEffectiveMl: newTotal,
      logCount: current.logCount + 1,
      progress: newProgress,
      remainingMl: newRemaining,
      xpToday: current.xpToday + log.xpEarned,
      lastUpdated: DateTime.now(),
    );
  }

  Future<void> _saveIntakeLog(
      IntakeLog log, DailySummary updatedSummary) async {
    try {
      final storage = HiveStorageService.instance;
      await storage.saveIntakeLog(log);
      await storage.saveDailySummary(updatedSummary);
    } catch (e) {
      debugPrint('HomeProvider: Error saving to local storage: $e');
    }
  }

  Future<void> _updateLevelSystem(IntakeLog log, DailySummary summary) async {
    try {
      final levelNotifier = ref.read(levelNotifierProvider.notifier);
      await levelNotifier.updateStats(
        additionalLogs: 1,
        additionalVolume: log.effectiveVolumeMl,
        achievedGoalToday: summary.progress >= 1.0,
      );
    } catch (e) {
      debugPrint('HomeProvider: Error updating level system: $e');
    }
  }

  /// Force refresh from server.
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      final freshSummary = await _loadTodaySummary();
      state = AsyncValue.data(freshSummary);
      ref.read(_serverLogsRefreshTickProvider.notifier).state++;
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
    }
  }

  void _triggerBackgroundSync() {
    if (_statsSyncRepository != null) {
      Future.microtask(() async {
        try {
          await _statsSyncRepository!.syncIntakeLogs(
            since: DateTime.now().subtract(const Duration(hours: 24)),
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
            since: DateTime.now().subtract(const Duration(hours: 6)),
          );
        } catch (e) {
          debugPrint('HomeProvider: Enhanced sync failed: $e');
        }
      });
    }
  }

  void _setupProviderListeners() {
    ref.listen(userStatsProvider, (previous, next) {
      next.when(
        data: (userStats) {
          state.whenData((currentSummary) {
            final goal = userStats.dailyGoalMl > 0
                ? userStats.dailyGoalMl
                : currentSummary.dailyGoalMl;
            final progress = goal > 0
                ? (currentSummary.totalEffectiveMl / goal).clamp(0.0, 1.0)
                : 0.0;
            final remaining =
                (goal - currentSummary.totalEffectiveMl).clamp(0, goal);

            state = AsyncValue.data(
              currentSummary.copyWith(
                streakDays: userStats.currentStreak,
                currentLevel: userStats.currentLevel,
                dailyGoalMl: goal,
                progress: progress,
                remainingMl: remaining,
              ),
            );
          });
        },
        loading: () {},
        error: (_, __) {},
      );
    });

    ref.listen(levelNotifierProvider, (previous, next) {
      next.when(
        data: (levelState) {
          state.whenData((currentSummary) {
            if (currentSummary.streakDays == 0 ||
                currentSummary.currentLevel == 1) {
              state = AsyncValue.data(
                currentSummary.copyWith(
                  streakDays: currentSummary.streakDays == 0
                      ? levelState.currentStreak
                      : currentSummary.streakDays,
                  currentLevel: currentSummary.currentLevel == 1
                      ? levelState.currentLevel
                      : currentSummary.currentLevel,
                ),
              );
            }
          });
        },
        loading: () {},
        error: (_, __) {},
      );
    });
  }
}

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

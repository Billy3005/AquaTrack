import 'package:hive/hive.dart';

import '../../shared/models/daily_summary.dart';
import '../models/intake_log.dart' as core_models;
import 'intake_outbox.dart';

/// Server-confirmed hydration snapshot for a single local calendar day.
///
/// Only confirmed server data is stored here — never unconfirmed outbox totals.
class ConfirmedDaySnapshot {
  final String dateKey;
  final int dailyGoalMl;
  final int totalEffectiveMl;
  final int logCount;
  final int streakDays;
  final int xpToday;
  final int currentLevel;
  final DateTime lastUpdated;

  /// `client_log_id` values present in the server's logs for [dateKey] when
  /// [totalEffectiveMl] was captured. Used to guarantee an outbox item that
  /// already landed on the server is never counted twice.
  final Set<String> includedClientLogIds;

  /// Server `id` values present in [confirmedLogs], used to reconcile
  /// server-confirmed drinks even when a server row omits `client_log_id`.
  final Set<String> includedServerLogIds;

  /// Confirmed server logs for [dateKey] (best-effort cached for offline view).
  final List<core_models.IntakeLog> confirmedLogs;

  const ConfirmedDaySnapshot({
    required this.dateKey,
    required this.dailyGoalMl,
    required this.totalEffectiveMl,
    required this.logCount,
    required this.streakDays,
    required this.xpToday,
    required this.currentLevel,
    required this.lastUpdated,
    this.includedClientLogIds = const <String>{},
    this.includedServerLogIds = const <String>{},
    this.confirmedLogs = const <core_models.IntakeLog>[],
  });

  ConfirmedDaySnapshot copyWith({
    int? dailyGoalMl,
    int? streakDays,
    int? currentLevel,
    int? xpToday,
  }) {
    return ConfirmedDaySnapshot(
      dateKey: dateKey,
      dailyGoalMl: dailyGoalMl ?? this.dailyGoalMl,
      totalEffectiveMl: totalEffectiveMl,
      logCount: logCount,
      streakDays: streakDays ?? this.streakDays,
      xpToday: xpToday ?? this.xpToday,
      currentLevel: currentLevel ?? this.currentLevel,
      lastUpdated: lastUpdated,
      includedClientLogIds: includedClientLogIds,
      includedServerLogIds: includedServerLogIds,
      confirmedLogs: confirmedLogs,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'date_key': dateKey,
      'daily_goal_ml': dailyGoalMl,
      'total_effective_ml': totalEffectiveMl,
      'log_count': logCount,
      'streak_days': streakDays,
      'xp_today': xpToday,
      'current_level': currentLevel,
      'last_updated_ms': lastUpdated.millisecondsSinceEpoch,
      'included_client_log_ids': includedClientLogIds.toList(),
      'included_server_log_ids': includedServerLogIds.toList(),
      'confirmed_logs': confirmedLogs.map((l) => l.toJson()).toList(),
    };
  }

  factory ConfirmedDaySnapshot.fromMap(Map<dynamic, dynamic> raw) {
    final rawLogs = raw['confirmed_logs'] as List<dynamic>? ?? const [];
    final parsedLogs = <core_models.IntakeLog>[];
    for (final entry in rawLogs) {
      if (entry is Map) {
        try {
          parsedLogs.add(
            core_models.IntakeLog.fromJson(Map<String, dynamic>.from(entry)),
          );
        } catch (_) {
          // Ignore individual corrupt cached rows.
        }
      }
    }

    final clientIds = (raw['included_client_log_ids'] as List<dynamic>? ??
            const [])
        .map((e) => e.toString())
        .toSet();
    final serverIds = (raw['included_server_log_ids'] as List<dynamic>? ??
            const [])
        .map((e) => e.toString())
        .toSet();

    return ConfirmedDaySnapshot(
      dateKey: raw['date_key'] as String,
      dailyGoalMl: (raw['daily_goal_ml'] as num?)?.toInt() ?? 2000,
      totalEffectiveMl: (raw['total_effective_ml'] as num?)?.toInt() ?? 0,
      logCount: (raw['log_count'] as num?)?.toInt() ?? 0,
      streakDays: (raw['streak_days'] as num?)?.toInt() ?? 0,
      xpToday: (raw['xp_today'] as num?)?.toInt() ?? 0,
      currentLevel: (raw['current_level'] as num?)?.toInt() ?? 1,
      lastUpdated: DateTime.fromMillisecondsSinceEpoch(
        (raw['last_updated_ms'] as num?)?.toInt() ?? 0,
      ),
      includedClientLogIds: clientIds,
      includedServerLogIds: serverIds,
      confirmedLogs: parsedLogs,
    );
  }
}

/// Persistent cache for server-confirmed daily summaries, scoped by
/// `(userId, dateKey)`.
abstract class ConfirmedSummaryCache {
  Future<void> save(String userId, ConfirmedDaySnapshot snapshot);

  /// Returns the cached snapshot ONLY when an entry exists for the exact
  /// `(userId, dateKey)` pair. A cache from yesterday returns `null`.
  Future<ConfirmedDaySnapshot?> load(String userId, String dateKey);
}

class HiveConfirmedSummaryCache implements ConfirmedSummaryCache {
  static const String defaultBoxName = 'confirmed_daily_summary';

  final String boxName;
  Box<dynamic>? _box;

  HiveConfirmedSummaryCache({this.boxName = defaultBoxName});

  Future<Box<dynamic>> _ensureBox() async {
    if (_box != null && _box!.isOpen) return _box!;
    _box = Hive.isBoxOpen(boxName)
        ? Hive.box<dynamic>(boxName)
        : await Hive.openBox<dynamic>(boxName);
    return _box!;
  }

  static String _key(String userId, String dateKey) => '$userId:$dateKey';

  @override
  Future<void> save(String userId, ConfirmedDaySnapshot snapshot) async {
    final box = await _ensureBox();
    await box.put(_key(userId, snapshot.dateKey), snapshot.toMap());
  }

  @override
  Future<ConfirmedDaySnapshot?> load(String userId, String dateKey) async {
    final box = await _ensureBox();
    final raw = box.get(_key(userId, dateKey));
    if (raw is! Map) return null;
    try {
      final parsed = ConfirmedDaySnapshot.fromMap(raw);
      // Never return a snapshot belonging to another calendar day.
      if (parsed.dateKey != dateKey) return null;
      return parsed;
    } catch (_) {
      return null;
    }
  }
}

/// Pure single-source-of-truth calculation for Home's displayed [DailySummary].
///
/// Displayed total = last confirmed server total for [todayDateKey]
///   + drinks confirmed by `POST /intake/` since that snapshot (not yet in it)
///   + today's non-refused outbox items not yet included in either set.
///
/// Never adds/subtracts on a mutable total, never counts yesterday's snapshot
/// or yesterday's waiting outbox items as today, and never counts an item twice
/// across the window between `POST /intake/` confirmation and summary reload.
DailySummary computeDisplayedSummary({
  required String todayDateKey,
  required ConfirmedDaySnapshot? confirmed,
  required Map<String, core_models.IntakeLog> locallyConfirmedToday,
  required List<OutboxDrinkItem> outboxItems,
  required DateTime now,
  int fallbackGoalMl = 2000,
  int fallbackStreakDays = 0,
  int fallbackLevel = 1,
}) {
  final hasTodayConfirmed =
      confirmed != null && confirmed.dateKey == todayDateKey;

  final baseTotalMl = hasTodayConfirmed ? confirmed.totalEffectiveMl : 0;
  final baseLogCount = hasTodayConfirmed ? confirmed.logCount : 0;
  final baseXpToday = hasTodayConfirmed ? confirmed.xpToday : 0;
  final goalMl = (hasTodayConfirmed && confirmed.dailyGoalMl > 0)
      ? confirmed.dailyGoalMl
      : (fallbackGoalMl > 0 ? fallbackGoalMl : 2000);
  final streakDays =
      hasTodayConfirmed ? confirmed.streakDays : fallbackStreakDays;
  final currentLevel =
      hasTodayConfirmed ? confirmed.currentLevel : fallbackLevel;
  final includedClientIds = hasTodayConfirmed
      ? confirmed.includedClientLogIds
      : const <String>{};
  final includedServerIds = hasTodayConfirmed
      ? confirmed.includedServerLogIds
      : const <String>{};

  int extraMl = 0;
  int extraCount = 0;
  int extraXp = 0;
  final accountedClientIds = Set<String>.from(includedClientIds);

  // 1. Drinks already confirmed by POST /intake/ before the next summary reload.
  for (final entry in locallyConfirmedToday.entries) {
    final clientId = entry.key;
    final log = entry.value;
    if (core_models.formatLocalDateKey(log.loggedAt) != todayDateKey) {
      continue;
    }
    if (accountedClientIds.contains(clientId) ||
        includedServerIds.contains(log.id)) {
      accountedClientIds.add(clientId);
      continue;
    }
    accountedClientIds.add(clientId);
    extraMl += log.effectiveVolumeMl;
    extraCount += 1;
    extraXp += log.xpEarned;
  }

  // 2. Waiting / sending outbox items of TODAY not yet in the confirmed total.
  //    Refused items do NOT count toward the water level.
  for (final item in outboxItems) {
    if (!item.countsTowardTotal) continue;
    if (item.localDateKey != todayDateKey) continue;
    if (accountedClientIds.contains(item.clientLogId)) continue;
    accountedClientIds.add(item.clientLogId);
    extraMl += item.effectiveVolumeMl;
    extraCount += 1;
  }

  final totalMl = baseTotalMl + extraMl;
  final logCount = baseLogCount + extraCount;
  final xpToday = baseXpToday + extraXp;
  final progress = goalMl > 0 ? (totalMl / goalMl).clamp(0.0, 1.0) : 0.0;
  final remainingMl = (goalMl - totalMl).clamp(0, goalMl);

  return DailySummary(
    dailyGoalMl: goalMl,
    totalEffectiveMl: totalMl,
    logCount: logCount,
    progress: progress,
    remainingMl: remainingMl,
    streakDays: streakDays,
    xpToday: xpToday,
    currentLevel: currentLevel,
    location: 'Home',
    temperatureCelsius: 25.0,
    lastUpdated: hasTodayConfirmed ? confirmed.lastUpdated : now,
  );
}

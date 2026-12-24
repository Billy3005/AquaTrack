import 'package:hive/hive.dart';

import '../models/intake_log.dart' show formatLocalDateKey;

/// Lifecycle state of an entry in the persistent drink outbox.
enum OutboxItemStatus {
  /// Queued locally; waiting for network, backoff, or sign-in.
  pending,

  /// Currently being sent to the server.
  sending,

  /// Permanently rejected by the server (4xx other than 401/429).
  /// Stopped retrying and excluded from the user's water total until deleted.
  refused,
}

/// One unsaved drink persisted in the user-scoped Hive outbox.
class OutboxDrinkItem {
  final String clientLogId;
  final String userId;
  final int volumeMl;
  final int effectiveVolumeMl;
  final String liquidType;
  final String source;
  final DateTime loggedAt;

  /// Local calendar day (`YYYY-MM-DD`) when the user logged this drink.
  /// Stored explicitly so crossing midnight never reassigns yesterday's
  /// waiting drink into today's hero total.
  final String localDateKey;

  final DateTime createdAt;
  final OutboxItemStatus status;
  final int attempts;
  final DateTime? nextRetryAt;
  final bool waitingForSignIn;
  final String? errorMessage;

  const OutboxDrinkItem({
    required this.clientLogId,
    required this.userId,
    required this.volumeMl,
    required this.effectiveVolumeMl,
    required this.liquidType,
    required this.source,
    required this.loggedAt,
    required this.localDateKey,
    required this.createdAt,
    this.status = OutboxItemStatus.pending,
    this.attempts = 0,
    this.nextRetryAt,
    this.waitingForSignIn = false,
    this.errorMessage,
  });

  bool get countsTowardTotal => status != OutboxItemStatus.refused;

  OutboxDrinkItem copyWith({
    OutboxItemStatus? status,
    int? attempts,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    bool? waitingForSignIn,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return OutboxDrinkItem(
      clientLogId: clientLogId,
      userId: userId,
      volumeMl: volumeMl,
      effectiveVolumeMl: effectiveVolumeMl,
      liquidType: liquidType,
      source: source,
      loggedAt: loggedAt,
      localDateKey: localDateKey,
      createdAt: createdAt,
      status: status ?? this.status,
      attempts: attempts ?? this.attempts,
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      waitingForSignIn: waitingForSignIn ?? this.waitingForSignIn,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'client_log_id': clientLogId,
      'user_id': userId,
      'volume_ml': volumeMl,
      'effective_volume_ml': effectiveVolumeMl,
      'liquid_type': liquidType,
      'source': source,
      'logged_at_ms': loggedAt.millisecondsSinceEpoch,
      'local_date_key': localDateKey,
      'created_at_ms': createdAt.millisecondsSinceEpoch,
      'status': status.name,
      'attempts': attempts,
      'next_retry_at_ms': nextRetryAt?.millisecondsSinceEpoch,
      'waiting_for_sign_in': waitingForSignIn,
      'error_message': errorMessage,
    };
  }

  factory OutboxDrinkItem.fromMap(Map<dynamic, dynamic> raw) {
    final loggedAt = DateTime.fromMillisecondsSinceEpoch(
      (raw['logged_at_ms'] as num).toInt(),
    );
    final createdAt = DateTime.fromMillisecondsSinceEpoch(
      (raw['created_at_ms'] as num).toInt(),
    );
    final statusName =
        raw['status'] as String? ?? OutboxItemStatus.pending.name;
    final parsedStatus = OutboxItemStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => OutboxItemStatus.pending,
    );
    final nextRetryMs = raw['next_retry_at_ms'] as num?;

    return OutboxDrinkItem(
      clientLogId: raw['client_log_id'] as String,
      userId: raw['user_id'] as String,
      volumeMl: (raw['volume_ml'] as num).toInt(),
      effectiveVolumeMl: (raw['effective_volume_ml'] as num).toInt(),
      liquidType: raw['liquid_type'] as String? ?? 'water',
      source: raw['source'] as String? ?? 'quick_log',
      loggedAt: loggedAt,
      localDateKey:
          (raw['local_date_key'] as String?) ?? formatLocalDateKey(loggedAt),
      createdAt: createdAt,
      status: parsedStatus,
      attempts: (raw['attempts'] as num?)?.toInt() ?? 0,
      nextRetryAt: nextRetryMs != null
          ? DateTime.fromMillisecondsSinceEpoch(nextRetryMs.toInt())
          : null,
      waitingForSignIn: raw['waiting_for_sign_in'] as bool? ?? false,
      errorMessage: raw['error_message'] as String?,
    );
  }
}

/// Persistent storage interface for the user-scoped drink outbox.
abstract class IntakeOutboxStore {
  /// Load all unsent/refused items for [userId], ordered oldest-first by
  /// [OutboxDrinkItem.createdAt]. Any item left in [OutboxItemStatus.sending]
  /// from an interrupted process is normalized back to [OutboxItemStatus.pending].
  Future<List<OutboxDrinkItem>> loadForUser(String userId);

  /// Persist [item] before any network attempt.
  Future<void> put(OutboxDrinkItem item);

  /// Remove an item only after the server confirmed it or the user explicitly
  /// deleted a refused item.
  Future<void> remove(String userId, String clientLogId);
}

/// Hive-backed implementation of [IntakeOutboxStore].
///
/// Stores plain maps in a dedicated `'intake_outbox'` box keyed by
/// `'$userId:$clientLogId'`. Signing out never clears this box, so unsent
/// drinks survive sign-out and app restarts without ever leaking across users.
class HiveIntakeOutboxStore implements IntakeOutboxStore {
  static const String defaultBoxName = 'intake_outbox';

  final String boxName;
  Box<dynamic>? _box;

  HiveIntakeOutboxStore({this.boxName = defaultBoxName});

  Future<Box<dynamic>> _ensureBox() async {
    if (_box != null && _box!.isOpen) return _box!;
    _box = Hive.isBoxOpen(boxName)
        ? Hive.box<dynamic>(boxName)
        : await Hive.openBox<dynamic>(boxName);
    return _box!;
  }

  static String _key(String userId, String clientLogId) =>
      '$userId:$clientLogId';

  @override
  Future<List<OutboxDrinkItem>> loadForUser(String userId) async {
    final box = await _ensureBox();
    final prefix = '$userId:';
    final items = <OutboxDrinkItem>[];

    for (final key in box.keys) {
      if (!key.toString().startsWith(prefix)) continue;
      final value = box.get(key);
      if (value is! Map) continue;
      try {
        var item = OutboxDrinkItem.fromMap(value);
        if (item.userId != userId) continue;
        // Process died while sending: restore to pending so the same
        // client_log_id is retried idempotently on restart.
        if (item.status == OutboxItemStatus.sending) {
          item = item.copyWith(status: OutboxItemStatus.pending);
          await box.put(key, item.toMap());
        }
        items.add(item);
      } catch (_) {
        // Ignore malformed legacy entries rather than crashing Home.
      }
    }

    items.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return items;
  }

  @override
  Future<void> put(OutboxDrinkItem item) async {
    final box = await _ensureBox();
    await box.put(_key(item.userId, item.clientLogId), item.toMap());
  }

  @override
  Future<void> remove(String userId, String clientLogId) async {
    final box = await _ensureBox();
    await box.delete(_key(userId, clientLogId));
  }
}

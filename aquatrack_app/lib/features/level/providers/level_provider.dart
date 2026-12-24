import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/repositories/level_repository.dart';
import '../../../core/utils/level_name.dart';
import '../../../features/auth/presentation/providers/auth_providers.dart';

part 'level_provider.g.dart';

/// Provider for LevelRepository dependency injection
@riverpod
LevelRepository levelRepository(Ref ref) {
  return LevelRepository();
}

/// A level-up that just happened, carried on [LevelState] until the shell
/// shows the celebration and clears it. Set by [LevelNotifier.syncFromServer]
/// whenever the server's new level exceeds the previous one, so it fires for
/// both water logs and achievement claims from one place.
class LevelUpEvent {
  final int fromLevel;
  final int toLevel;
  final int currentXp;
  final int xpForNextLevel;
  final int coinsAwarded;
  final String rankName;

  const LevelUpEvent({
    required this.fromLevel,
    required this.toLevel,
    required this.currentXp,
    required this.xpForNextLevel,
    required this.coinsAwarded,
    required this.rankName,
  });
}

/// The user's level as the server last reported it. Never estimated locally:
/// the XP curve lives in the backend (`app/core/leveling.py`).
class LevelState {
  final int currentLevel;

  /// XP earned inside the current level, not the lifetime total.
  final int currentXP;

  /// XP the whole current level takes.
  final int nextLevelXP;

  /// Pending celebration; null unless the last sync crossed a level boundary.
  final LevelUpEvent? pendingLevelUp;

  const LevelState({
    required this.currentLevel,
    required this.currentXP,
    required this.nextLevelXP,
    this.pendingLevelUp,
  });

  LevelState copyWith({
    int? currentLevel,
    int? currentXP,
    int? nextLevelXP,
    LevelUpEvent? pendingLevelUp,
    bool clearPendingLevelUp = false,
  }) {
    return LevelState(
      currentLevel: currentLevel ?? this.currentLevel,
      currentXP: currentXP ?? this.currentXP,
      nextLevelXP: nextLevelXP ?? this.nextLevelXP,
      pendingLevelUp:
          clearPendingLevelUp ? null : (pendingLevelUp ?? this.pendingLevelUp),
    );
  }
}

/// Holds the server's level. A failed load is an error, not "level 1, 0 XP":
/// screens leave the XP bar out until the real numbers are known.
@riverpod
class LevelNotifier extends _$LevelNotifier {
  @override
  Future<LevelState> build() {
    final authState = ref.watch(authStateProvider);
    if (!authState.isAuthenticated) {
      throw StateError('Level needs a signed-in user');
    }
    return _load();
  }

  Future<LevelState> _load() async {
    final response = await ref.read(levelRepositoryProvider).getCurrentLevel();
    final info = response.data;
    if (!response.isSuccess || info == null) {
      throw Exception(response.error ?? 'Level could not be loaded');
    }
    return LevelState(
      currentLevel: info.currentLevel,
      currentXP: info.currentXP,
      nextLevelXP: info.xpForNextLevel,
    );
  }

  /// Apply the level the server returned with a drink log or a claim, without
  /// a reload, so Home, Level and Profile always agree.
  Future<void> syncFromServer({
    required int currentLevel,
    required int currentXp,
    required int nextLevelXp,
    int coinsAwarded = 0,
  }) async {
    LevelState? before;
    try {
      before = await future;
    } catch (_) {
      // The first load failed. These numbers are still good; there is just no
      // earlier level to compare them with.
    }

    final event = before != null && currentLevel > before.currentLevel
        ? LevelUpEvent(
            fromLevel: before.currentLevel,
            toLevel: currentLevel,
            currentXp: currentXp,
            xpForNextLevel: nextLevelXp,
            coinsAwarded: coinsAwarded,
            rankName: levelNameFor(currentLevel),
          )
        : null;

    _set(
      LevelState(
        currentLevel: currentLevel,
        currentXP: currentXp,
        nextLevelXP: nextLevelXp,
        pendingLevelUp: event,
      ),
    );
  }

  /// Dismiss the pending level-up after the celebration has been shown.
  Future<void> clearLevelUp() async {
    final current = state.valueOrNull;
    if (current == null) return;
    _set(current.copyWith(clearPendingLevelUp: true));
  }

  /// Re-pull the level in place (no loading flash). Called when the level-up
  /// celebration closes so the XP bar settles on the persisted value.
  Future<void> reloadFromApi() async {
    try {
      _set(await _load());
    } catch (e) {
      debugPrint('LevelNotifier: reload failed: $e');
    }
  }

  /// The callers do not wait for these updates, so the provider may be gone by
  /// the time the server answers.
  void _set(LevelState next) {
    try {
      state = AsyncValue.data(next);
    } on StateError catch (e) {
      debugPrint('LevelNotifier: update after dispose ignored: $e');
    }
  }
}

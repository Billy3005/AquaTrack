import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/utils/friendly_error.dart';
import '../models/quest.dart';

class ClaimResult {
  final int rewardCoin;
  final int rewardXp;

  const ClaimResult({required this.rewardCoin, required this.rewardXp});

  factory ClaimResult.fromJson(Map<String, dynamic> json) => ClaimResult(
        rewardCoin: (json['reward_coin'] as num?)?.toInt() ?? 0,
        rewardXp: (json['reward_xp'] as num?)?.toInt() ?? 0,
      );
}

/// Outcome of calling [QuestsNotifier.claim], distinguishing a skipped
/// duplicate tap from a real server/network failure.
enum ClaimOutcomeStatus { claimed, skippedInFlight, failed }

class ClaimOutcome {
  final ClaimOutcomeStatus status;
  final ClaimResult? result;
  final String? errorMessage;

  const ClaimOutcome._({
    required this.status,
    this.result,
    this.errorMessage,
  });

  const ClaimOutcome.claimed(ClaimResult result)
      : this._(status: ClaimOutcomeStatus.claimed, result: result);

  const ClaimOutcome.skippedInFlight()
      : this._(status: ClaimOutcomeStatus.skippedInFlight);

  const ClaimOutcome.failed(String message)
      : this._(status: ClaimOutcomeStatus.failed, errorMessage: message);
}

/// State for the missions screen.
class QuestsState {
  final QuestsData? data;
  final bool isLoading;
  final String? error;
  final String? claimingId; // quest currently being claimed (for spinners)

  const QuestsState({
    this.data,
    this.isLoading = false,
    this.error,
    this.claimingId,
  });

  QuestsState copyWith({
    QuestsData? data,
    bool? isLoading,
    String? error,
    String? claimingId,
    bool clearError = false,
    bool clearClaiming = false,
  }) {
    return QuestsState(
      data: data ?? this.data,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
      claimingId: clearClaiming ? null : (claimingId ?? this.claimingId),
    );
  }
}

class QuestsNotifier extends StateNotifier<QuestsState> {
  QuestsNotifier(this._api, [QuestsState initial = const QuestsState()])
      : super(initial);

  final ApiClient? _api;

  static const String _loadFallback =
      'Không tải được nhiệm vụ. Kiểm tra kết nối mạng rồi thử lại.';
  static const String _claimFallback =
      'Chưa thể nhận thưởng lúc này. Vui lòng thử lại.';

  Future<void> load() async {
    final api = _api;
    if (api == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await api.get<QuestsData>(
        '/quests/',
        fromJson: (d) => QuestsData.fromJson(d as Map<String, dynamic>),
      );
      if (res.isSuccess && res.data != null) {
        state = state.copyWith(data: res.data, isLoading: false);
      } else {
        final msg = isUserFacingVietnameseMessage(res.message)
            ? res.message.trim()
            : _loadFallback;
        state = state.copyWith(isLoading: false, error: msg);
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: friendlyErrorMessage(e, fallback: _loadFallback),
      );
    }
  }

  /// Claim a Done quest's reward, then refresh so progress/balances update.
  /// Returns [ClaimOutcome.skippedInFlight] when a claim is already in flight
  /// so rapid double-taps do not display an error message.
  Future<ClaimOutcome> claim(String questId) async {
    final api = _api;
    if (state.claimingId != null) {
      return const ClaimOutcome.skippedInFlight();
    }
    if (api == null) {
      return const ClaimOutcome.failed(_claimFallback);
    }
    state = state.copyWith(claimingId: questId, clearError: true);
    try {
      final res = await api.post<ClaimResult>(
        '/quests/$questId/claim',
        fromJson: (d) =>
            ClaimResult.fromJson((d as Map).cast<String, dynamic>()),
      );
      if (res.isSuccess && res.data != null) {
        await load();
        state = state.copyWith(clearClaiming: true);
        return ClaimOutcome.claimed(res.data!);
      }
      final msg = isUserFacingVietnameseMessage(res.message)
          ? res.message.trim()
          : _claimFallback;
      state = state.copyWith(clearClaiming: true, error: msg);
      return ClaimOutcome.failed(msg);
    } catch (e) {
      final msg = friendlyErrorMessage(e, fallback: _claimFallback);
      state = state.copyWith(clearClaiming: true, error: msg);
      return ClaimOutcome.failed(msg);
    }
  }
}

final questsProvider =
    StateNotifierProvider<QuestsNotifier, QuestsState>((ref) {
  return QuestsNotifier(ref.watch(apiClientProvider));
});

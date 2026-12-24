import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/constants/app_constants.dart';
import '../../home/providers/home_provider.dart';

part 'log_drink_provider.g.dart';

/// Log Drink screen state
class LogDrinkState {
  final String selectedDrinkType;
  final int amountMl;
  final bool isLoading;

  const LogDrinkState({
    this.selectedDrinkType = 'water',
    this.amountMl = 250,
    this.isLoading = false,
  });

  LogDrinkState copyWith({
    String? selectedDrinkType,
    int? amountMl,
    bool? isLoading,
  }) {
    return LogDrinkState(
      selectedDrinkType: selectedDrinkType ?? this.selectedDrinkType,
      amountMl: amountMl ?? this.amountMl,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  /// Calculate effective amount with hydration coefficient
  int get effectiveAmountMl {
    final coeff = AppConstants.hydrationCoeff[selectedDrinkType] ?? 1.0;
    return (amountMl * coeff).round();
  }

  /// Calculate XP gained for this log
  int get xpGained {
    return AppConstants.xpEvents['log_drink'] ?? 10;
  }
}

/// Log Drink screen notifier
@riverpod
class LogDrinkNotifier extends _$LogDrinkNotifier {
  @override
  LogDrinkState build() {
    return const LogDrinkState();
  }

  /// Select drink type
  void selectDrinkType(String drinkType) {
    state = state.copyWith(selectedDrinkType: drinkType);
  }

  /// Set amount (from stepper or presets)
  void setAmount(int amount) {
    state = state.copyWith(amountMl: amount);
  }

  /// Submit log via the persistent user-scoped outbox so drinks from Log Drink
  /// and Smart Scan get a UUID `client_log_id` and survive offline/timeouts.
  Future<DrinkLogOutcome?> submitLog({String source = 'manual_log'}) async {
    if (state.amountMl <= 0) return null;

    state = state.copyWith(isLoading: true);

    try {
      final outcome = await ref.read(homeNotifierProvider.notifier).logDrink(
            volumeMl: state.amountMl,
            liquidType: state.selectedDrinkType,
            source: source,
            awaitFirstAttempt: true,
          );

      if (outcome.status == DrinkLogResultStatus.refused) {
        state = state.copyWith(isLoading: false);
      } else {
        state = const LogDrinkState();
      }
      return outcome;
    } catch (e) {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  /// Reset form
  void reset() {
    state = const LogDrinkState();
  }
}

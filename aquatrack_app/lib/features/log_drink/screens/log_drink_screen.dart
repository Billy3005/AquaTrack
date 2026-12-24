import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/utils/friendly_error.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../home/providers/home_provider.dart';
import '../../home/widgets/home_formatters.dart';
import '../providers/log_drink_provider.dart';
import '../widgets/amount_stepper.dart';
import '../widgets/drink_type_chips.dart';

/// Log drink screen ("Mực nước"): amount first, drink type second, one save button.
class LogDrinkScreen extends ConsumerWidget {
  const LogDrinkScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logState = ref.watch(logDrinkNotifierProvider);
    final formattedAmount = HomeFormatters.formatMl(logState.amountMl);
    final formattedEffective =
        HomeFormatters.formatMl(logState.effectiveAmountMl);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xs,
              ),
              child: AppScreenHeader(
                title: 'Ghi đồ uống',
                onBack: () => context.pop(),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AppSectionHeader(title: 'Lượng nước'),
                    const SizedBox(height: AppSpacing.sm),
                    AmountStepper(
                      currentAmount: logState.amountMl,
                      onAmountChanged: (amount) {
                        ref
                            .read(logDrinkNotifierProvider.notifier)
                            .setAmount(amount);
                      },
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    const AppSectionHeader(title: 'Loại đồ uống'),
                    const SizedBox(height: AppSpacing.sm),
                    DrinkTypeChips(
                      selectedType: logState.selectedDrinkType,
                      onTypeSelected: (type) {
                        ref
                            .read(logDrinkNotifierProvider.notifier)
                            .selectDrinkType(type);
                      },
                    ),
                    if (logState.hasDifferentEffectiveAmount) ...[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Tính là $formattedEffective ml nước',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.cyanLight,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    AppButton.primary(
                      label: 'Ghi $formattedAmount ml',
                      expand: true,
                      isLoading: logState.isLoading,
                      onPressed: logState.isLoading
                          ? null
                          : () => _logDrink(context, ref, formattedAmount),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logDrink(
    BuildContext context,
    WidgetRef ref,
    String formattedAmount,
  ) async {
    try {
      final outcome =
          await ref.read(logDrinkNotifierProvider.notifier).submitLog();
      if (!context.mounted || outcome == null) return;

      if (outcome.status == DrinkLogResultStatus.refused) {
        AppSnackBar.showError(
          context,
          outcome.errorMessage ?? 'Không thể lưu lần uống này.',
        );
        return;
      }

      if (outcome.status == DrinkLogResultStatus.confirmed) {
        final msg = outcome.xpEarned > 0
            ? 'Đã ghi $formattedAmount ml. +${outcome.xpEarned} XP'
            : 'Đã ghi $formattedAmount ml.';
        AppSnackBar.showSuccess(context, msg);
      } else {
        AppSnackBar.showInfo(
          context,
          'Đã lưu trên máy. Sẽ gửi khi có mạng.',
        );
      }

      context.pop();
    } catch (e) {
      if (context.mounted) {
        AppSnackBar.showError(
          context,
          friendlyErrorMessage(
            e,
            fallback: 'Không thể lưu lần uống này. Thử lại nhé.',
          ),
        );
      }
    }
  }
}

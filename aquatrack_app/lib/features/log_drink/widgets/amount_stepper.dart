import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/hydration/drink_volume.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../home/widgets/home_formatters.dart';

/// Amount selector: tappable numeric readout (50..5000 ml), 48 dp `-`/`+`
/// steppers, and quick presets (150, 250, 350, 500 ml).
class AmountStepper extends StatelessWidget {
  final int currentAmount;
  final ValueChanged<int> onAmountChanged;

  const AmountStepper({
    super.key,
    required this.currentAmount,
    required this.onAmountChanged,
  });

  static const int stepAmount = 50;
  static const int minAmount = kMinDrinkVolumeMl;
  static const int maxAmount = kMaxDrinkVolumeMl;
  static const List<int> presets = kDrinkVolumePresets;

  void _openCustomInputSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.overlay,
      builder: (_) => _CustomAmountSheet(
        initialAmount: currentAmount,
        onConfirm: onAmountChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final formatted = HomeFormatters.formatMl(currentAmount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSurface(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.lg,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _StepperCircleButton(
                icon: Icons.remove_rounded,
                semanticLabel: 'Giảm $stepAmount mililit',
                enabled: currentAmount > minAmount,
                onTap: () {
                  HapticFeedback.lightImpact();
                  onAmountChanged(
                    (currentAmount - stepAmount).clamp(minAmount, maxAmount),
                  );
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Semantics(
                  button: true,
                  label: '$currentAmount mililit. Chạm để nhập số khác.',
                  child: Material(
                    color: AppColors.surfaceLight,
                    borderRadius: AppRadius.surfaceAll,
                    child: InkWell(
                      onTap: () => _openCustomInputSheet(context),
                      borderRadius: AppRadius.surfaceAll,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: AppSpacing.minTouchTarget,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.sm,
                          ),
                          child: ExcludeSemantics(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    formatted,
                                    maxLines: 1,
                                    style: AppTextStyles.waterAmount,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xxs),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'ml',
                                      style: AppTextStyles.labelMedium.copyWith(
                                        color: AppColors.cyanLight,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xxs),
                                    const Icon(
                                      Icons.edit_outlined,
                                      size: 14,
                                      color: AppColors.textSecondary,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _StepperCircleButton(
                icon: Icons.add_rounded,
                semanticLabel: 'Tăng $stepAmount mililit',
                enabled: currentAmount < maxAmount,
                onTap: () {
                  HapticFeedback.lightImpact();
                  onAmountChanged(
                    (currentAmount + stepAmount).clamp(minAmount, maxAmount),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final preset in presets)
              AppPillChoice(
                label: '${HomeFormatters.formatMl(preset)} ml',
                selected: currentAmount == preset,
                semanticLabel: 'Chọn $preset mililit',
                onTap: () {
                  HapticFeedback.selectionClick();
                  onAmountChanged(preset);
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _StepperCircleButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final bool enabled;
  final VoidCallback onTap;

  const _StepperCircleButton({
    required this.icon,
    required this.semanticLabel,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: Material(
        color: enabled ? AppColors.surfaceLight : AppColors.surface,
        shape: CircleBorder(
          side: BorderSide(
            color: enabled ? AppColors.borderColor : AppColors.disabled,
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: AppSpacing.minTouchTarget,
            height: AppSpacing.minTouchTarget,
            child: Icon(
              icon,
              size: 24,
              color: enabled ? AppColors.textPrimary : AppColors.disabled,
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomAmountSheet extends StatefulWidget {
  final int initialAmount;
  final ValueChanged<int> onConfirm;

  const _CustomAmountSheet({
    required this.initialAmount,
    required this.onConfirm,
  });

  @override
  State<_CustomAmountSheet> createState() => _CustomAmountSheetState();
}

class _CustomAmountSheetState extends State<_CustomAmountSheet> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.initialAmount}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null ||
        parsed < kMinDrinkVolumeMl ||
        parsed > kMaxDrinkVolumeMl) {
      setState(() {
        _error =
            'Nhập số từ $kMinDrinkVolumeMl đến ${HomeFormatters.formatMl(kMaxDrinkVolumeMl)} ml.';
      });
      return;
    }
    widget.onConfirm(parsed);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: AppBottomSheetScaffold(
        title: 'Nhập lượng nước',
        subtitle:
            'Từ $kMinDrinkVolumeMl đến ${HomeFormatters.formatMl(kMaxDrinkVolumeMl)} ml.',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: AppTextStyles.headlineSmall.copyWith(
                fontFeatures: AppTextStyles.tabularFigures,
              ),
              decoration: InputDecoration(
                suffixText: 'ml',
                suffixStyle: AppTextStyles.bodyMedium,
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.md),
            AppButton.primary(
              label: 'Xong',
              expand: true,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

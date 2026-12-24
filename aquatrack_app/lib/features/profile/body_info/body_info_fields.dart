import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';
import 'body_info.dart';

/// Form sections shared by onboarding and "Sửa thông tin", so the same
/// question always looks and reads the same.

class BodySection extends StatelessWidget {
  final String title;
  final String? hint;
  final Widget child;

  const BodySection({
    super.key,
    required this.title,
    this.hint,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(title: title),
          if (hint != null) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(hint!, style: AppTextStyles.bodyMedium),
          ],
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }
}

/// Short answers as wrapping pills. Selected ones carry a check mark, so the
/// state does not rely on colour.
class OptionPills extends StatelessWidget {
  final List<BodyOption> options;
  final Set<String> selected;
  final ValueChanged<String> onTap;

  const OptionPills({
    super.key,
    required this.options,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final option in options)
          AppPillChoice(
            label: option.label,
            selected: selected.contains(option.id),
            icon: selected.contains(option.id) ? Icons.check_rounded : null,
            onTap: () => onTap(option.id),
          ),
      ],
    );
  }
}

/// One answer out of several that need a line of explanation.
class OptionList extends StatelessWidget {
  final List<BodyOption> options;
  final String selected;
  final ValueChanged<String> onChanged;

  const OptionList({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final option in options)
            MergeSemantics(
              child: Semantics(
                inMutuallyExclusiveGroup: true,
                checked: option.id == selected,
                child: AppListRow(
                  title: option.label,
                  subtitle: option.description,
                  showDivider: option != options.last,
                  leading: Icon(
                    option.icon,
                    color: option.id == selected
                        ? AppColors.cyan
                        : AppColors.textSecondary,
                  ),
                  trailing: Icon(
                    option.id == selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: option.id == selected
                        ? AppColors.cyan
                        : AppColors.textSecondary,
                  ),
                  onTap: () => onChanged(option.id),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A number set roughly with the slider and exactly with the buttons.
class MeasureField extends StatelessWidget {
  final String label;
  final String unit;
  final double value;
  final double min;
  final double max;
  final double step;
  final ValueChanged<double> onChanged;

  const MeasureField({
    super.key,
    required this.label,
    required this.unit,
    required this.value,
    required this.min,
    required this.max,
    this.step = 1,
    required this.onChanged,
  });

  void _set(double next) {
    final snapped = (next / step).round() * step;
    final clamped = snapped.clamp(min, max).toDouble();
    if (clamped != value) onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppSurface(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.xxs,
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: AppTextStyles.bodyMedium),
                      Text.rich(
                        TextSpan(
                          text: formatKg(value),
                          style: AppTextStyles.displaySmall,
                          children: [
                            TextSpan(
                              text: ' $unit',
                              style: AppTextStyles.titleSmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _StepButton(
                  icon: Icons.remove_rounded,
                  tooltip: 'Giảm ${label.toLowerCase()}',
                  onPressed: value > min ? () => _set(value - step) : null,
                ),
                const SizedBox(width: AppSpacing.xs),
                _StepButton(
                  icon: Icons.add_rounded,
                  tooltip: 'Tăng ${label.toLowerCase()}',
                  onPressed: value < max ? () => _set(value + step) : null,
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
            ),
            // Merged so the slider itself carries the name.
            MergeSemantics(
              child: Semantics(
                label: label,
                child: Slider(
                  value: value,
                  min: min,
                  max: max,
                  semanticFormatterCallback: (v) => '${formatKg(v)} $unit',
                  onChanged: _set,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small whole-number counter for habits.
class CountField extends StatelessWidget {
  final String label;
  final String unit;
  final int value;
  final int max;
  final bool showDivider;
  final ValueChanged<int> onChanged;

  const CountField({
    super.key,
    required this.label,
    required this.unit,
    required this.value,
    this.max = 10,
    this.showDivider = false,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AppListRow(
      title: label,
      subtitle: '$value $unit',
      showDivider: showDivider,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepButton(
            icon: Icons.remove_rounded,
            tooltip: 'Giảm ${label.toLowerCase()}',
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
          ),
          const SizedBox(width: AppSpacing.xs),
          _StepButton(
            icon: Icons.add_rounded,
            tooltip: 'Tăng ${label.toLowerCase()}',
            onPressed: value < max ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon),
      onPressed: onPressed == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onPressed!();
            },
      style: IconButton.styleFrom(
        backgroundColor: AppColors.surfaceLight,
        foregroundColor: AppColors.textPrimary,
        disabledForegroundColor: AppColors.disabled,
        minimumSize: const Size.square(AppSpacing.minTouchTarget),
      ),
    );
  }
}

/// The three body measurements with their server-side limits.
class MeasureFields extends StatelessWidget {
  final BodyInfo info;
  final ValueChanged<BodyInfo> onChanged;

  const MeasureFields({super.key, required this.info, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MeasureField(
          label: 'Tuổi',
          unit: 'tuổi',
          value: info.age.toDouble(),
          min: BodyInfo.minAge.toDouble(),
          max: BodyInfo.maxAge.toDouble(),
          onChanged: (v) => onChanged(info.copyWith(age: v.round())),
        ),
        MeasureField(
          label: 'Chiều cao',
          unit: 'cm',
          value: info.height.toDouble(),
          min: BodyInfo.minHeight,
          max: BodyInfo.maxHeight,
          onChanged: (v) => onChanged(info.copyWith(height: v.round())),
        ),
        MeasureField(
          label: 'Cân nặng',
          unit: 'kg',
          value: info.weight,
          min: BodyInfo.minWeight,
          max: BodyInfo.maxWeight,
          step: 0.5,
          onChanged: (v) => onChanged(info.copyWith(weight: v)),
        ),
      ],
    );
  }
}

/// Shown for kidney or heart disease (ADR 0012).
class MedicalNotice extends StatelessWidget {
  const MedicalNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      borderColor: AppColors.warning,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, color: AppColors.warning),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Với bệnh thận hoặc tim mạch, hãy uống theo lượng nước bác sĩ '
              'chỉ định. Con số trong app chỉ là mức chung, không phải giới '
              'hạn điều trị.',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

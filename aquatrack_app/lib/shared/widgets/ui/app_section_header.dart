import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Left-aligned sentence-case section heading with optional meta or action.
///
/// Wraps gracefully onto a second line on narrow viewports and large text
/// scales so it never overflows horizontally.
class AppSectionHeader extends StatelessWidget {
  final String title;
  final String? trailingText;
  final Widget? trailing;

  const AppSectionHeader({
    super.key,
    required this.title,
    this.trailingText,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final trailingWidget = trailing ??
        (trailingText != null
            ? Text(
                trailingText!,
                style: AppTextStyles.labelMedium.copyWith(
                  color: AppColors.textSecondary,
                  fontFeatures: AppTextStyles.tabularFigures,
                ),
              )
            : null);

    return Semantics(
      container: true,
      header: true,
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xxs,
          children: [
            Text(
              title,
              style: AppTextStyles.titleLarge,
              softWrap: true,
            ),
            if (trailingWidget != null) trailingWidget,
          ],
        ),
      ),
    );
  }
}

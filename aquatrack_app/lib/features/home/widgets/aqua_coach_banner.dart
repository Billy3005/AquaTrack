import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';

/// Quiet AI Coach line on Home. Flat navy surface with a single rule-based
/// sentence and one tap into the Coach chat screen.
class AquaCoachBanner extends StatelessWidget {
  final String message;
  final bool isHot;
  final VoidCallback onTap;

  const AquaCoachBanner({
    super.key,
    required this.message,
    required this.isHot,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accentColor = isHot ? AppColors.streakOrange : AppColors.cyan;

    return AppSurface(
      onTap: onTap,
      semanticLabel: 'Aqua AI: $message. Chạm để mở trò chuyện',
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isHot ? Icons.wb_sunny_outlined : Icons.water_drop_outlined,
                size: 18,
                color: accentColor,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Aqua AI',
                  style: AppTextStyles.labelSmall.copyWith(
                    color: isHot ? AppColors.streakOrange : AppColors.cyanLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  softWrap: true,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          const ExcludeSemantics(
            child: Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

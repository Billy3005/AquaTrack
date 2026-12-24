import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import 'app_button.dart';
import 'app_surface.dart';

/// Actionable error state explaining what happened and offering a retry button.
class AppErrorState extends StatelessWidget {
  final String title;
  final String message;
  final String retryLabel;
  final VoidCallback? onRetry;
  final bool isRetrying;

  const AppErrorState({
    super.key,
    required this.title,
    required this.message,
    this.retryLabel = 'Thử lại',
    this.onRetry,
    this.isRetrying = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: AppSurface(
        backgroundColor: AppColors.surface,
        borderColor: AppColors.error.withValues(alpha: 0.45),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 28,
                color: AppColors.error,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(title, style: AppTextStyles.titleLarge, softWrap: true),
              const SizedBox(height: AppSpacing.xxs),
              Text(message, style: AppTextStyles.bodyMedium, softWrap: true),
              if (onRetry != null) ...[
                const SizedBox(height: AppSpacing.md),
                AppButton.secondary(
                  label: retryLabel,
                  onPressed: onRetry,
                  isLoading: isRetrying,
                  icon: Icons.refresh_rounded,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

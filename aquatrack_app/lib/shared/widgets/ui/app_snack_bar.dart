import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Consistent, high-contrast snack bar helper for Wafubi.
class AppSnackBar {
  AppSnackBar._();

  /// Shows a neutral informational snack bar on a raised navy surface.
  static void showInfo(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    _show(
      context,
      message: message,
      backgroundColor: AppColors.surfaceLight,
      borderColor: AppColors.borderColor,
      icon: Icons.info_outline_rounded,
      iconColor: AppColors.cyanLight,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  /// Shows a confirmation snack bar.
  static void showSuccess(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    _show(
      context,
      message: message,
      backgroundColor: AppColors.surfaceLight,
      borderColor: AppColors.cyan,
      icon: Icons.check_circle_outline_rounded,
      iconColor: AppColors.cyanLight,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  /// Shows a high-contrast error snack bar explaining what failed and offering
  /// an optional recovery action.
  static void showError(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 4),
  }) {
    _show(
      context,
      message: message,
      backgroundColor: AppColors.errorFill,
      borderColor: AppColors.error,
      icon: Icons.error_outline_rounded,
      iconColor: AppColors.textPrimary,
      actionColor: AppColors.textPrimary,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    );
  }

  static void _show(
    BuildContext context, {
    required String message,
    required Color backgroundColor,
    required Color borderColor,
    required IconData icon,
    required Color iconColor,
    Color actionColor = AppColors.cyanLight,
    String? actionLabel,
    VoidCallback? onAction,
    required Duration duration,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration,
          // With a button, Flutter would otherwise keep it up until it is swiped
          // away, on top of whatever screen comes next.
          persist: false,
          behavior: SnackBarBehavior.floating,
          backgroundColor: backgroundColor,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.surfaceAll,
            side: BorderSide(color: borderColor, width: 1),
          ),
          content: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  softWrap: true,
                ),
              ),
            ],
          ),
          action: actionLabel != null && onAction != null
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: actionColor,
                  onPressed: onAction,
                )
              : null,
        ),
      );
  }
}

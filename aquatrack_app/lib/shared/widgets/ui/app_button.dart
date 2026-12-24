import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Visual hierarchy of an [AppButton].
enum AppButtonVariant {
  /// High-emphasis cyan pill button (`#00B4D8` fill, `#0D1B2A` label).
  primary,

  /// Medium-emphasis raised navy pill button (`#1A3050` fill, subtle border).
  secondary,

  /// Low-emphasis text-only pill button (`#00B4D8` label).
  text,
}

/// Accessible pill button with loading, disabled, and visible focus states.
///
/// Enforces a minimum 48 dp touch target and wraps long Vietnamese labels
/// cleanly without overflowing at large text scales.
class AppButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool isLoading;
  final IconData? icon;
  final bool expand;
  final String? semanticLabel;

  /// Text buttons only: drops the side padding so the label lines up with the
  /// edge of the content around it.
  final bool flush;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.isLoading = false,
    this.icon,
    this.expand = false,
    this.semanticLabel,
    this.flush = false,
  });

  const AppButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.expand = false,
    this.semanticLabel,
  })  : variant = AppButtonVariant.primary,
        flush = false;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.expand = false,
    this.semanticLabel,
  })  : variant = AppButtonVariant.secondary,
        flush = false;

  const AppButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.expand = false,
    this.semanticLabel,
    this.flush = false,
  }) : variant = AppButtonVariant.text;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.isLoading;

    final Color bg;
    final Color fg;
    BorderSide side = BorderSide.none;

    switch (widget.variant) {
      case AppButtonVariant.primary:
        bg = enabled ? AppColors.cyan : AppColors.surfaceLight;
        fg = enabled ? AppColors.onCyan : AppColors.disabled;
        break;
      case AppButtonVariant.secondary:
        bg = enabled ? AppColors.surfaceLight : AppColors.surface;
        fg = enabled ? AppColors.textPrimary : AppColors.disabled;
        side = BorderSide(
          color: enabled ? AppColors.borderColor : AppColors.disabled,
          width: 1,
        );
        break;
      case AppButtonVariant.text:
        bg = Colors.transparent;
        fg = enabled ? AppColors.cyan : AppColors.disabled;
        break;
    }

    if (_focused && enabled) {
      side = const BorderSide(color: AppColors.cyanLight, width: 2);
    }

    final child = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.variant == AppButtonVariant.text
            ? (widget.flush ? AppSpacing.xxs : AppSpacing.md)
            : AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.isLoading) ...[
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(fg),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
          ] else if (widget.icon != null) ...[
            Icon(widget.icon, size: 18, color: fg),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              softWrap: true,
              style: AppTextStyles.buttonTextMedium.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.semanticLabel ??
          (widget.isLoading ? '${widget.label}, đang xử lý' : widget.label),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: widget.expand ? double.infinity : AppSpacing.minTouchTarget,
          minHeight: AppSpacing.minTouchTarget,
        ),
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.pill,
            side: side,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? widget.onPressed : null,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: AppRadius.pill,
            focusColor: AppColors.cyanLight.withValues(alpha: 0.16),
            // The outer label already says this; reading the text too would repeat it.
            child: ExcludeSemantics(
              child: Center(
                widthFactor: widget.expand ? null : 1,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

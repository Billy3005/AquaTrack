import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Pill-shaped toggle or quick-action choice with a 48 dp touch target.
///
/// Supports selected, prominent (solid cyan fill), disabled, and visible focus
/// states, plus long wrapping Vietnamese labels.
class AppPillChoice extends StatefulWidget {
  final String label;
  final bool selected;
  final bool prominent;
  final bool enabled;
  final IconData? icon;
  final VoidCallback? onTap;
  final String? semanticLabel;

  const AppPillChoice({
    super.key,
    required this.label,
    this.selected = false,
    this.prominent = false,
    this.enabled = true,
    this.icon,
    this.onTap,
    this.semanticLabel,
  });

  @override
  State<AppPillChoice> createState() => _AppPillChoiceState();
}

class _AppPillChoiceState extends State<AppPillChoice> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && widget.onTap != null;

    final Color bg;
    final Color fg;
    final Color borderColor;
    double borderWidth = 1;

    if (!active) {
      bg = AppColors.surface;
      fg = AppColors.disabled;
      borderColor = AppColors.disabled;
    } else if (widget.prominent) {
      bg = AppColors.cyan;
      fg = AppColors.onCyan;
      borderColor = _focused ? AppColors.cyanLight : AppColors.cyan;
      borderWidth = _focused ? 2 : 1;
    } else if (widget.selected) {
      bg = AppColors.surfaceLight;
      fg = AppColors.cyanLight;
      borderColor = AppColors.cyan;
      borderWidth = 1.5;
    } else {
      bg = AppColors.surface;
      fg = AppColors.textPrimary;
      borderColor = _focused ? AppColors.cyanLight : AppColors.borderColor;
      borderWidth = _focused ? 2 : 1;
    }

    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      enabled: active,
      label: widget.semanticLabel ?? widget.label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTouchTarget,
          minWidth: AppSpacing.minTouchTarget,
        ),
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.pill,
            side: BorderSide(color: borderColor, width: borderWidth),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: active ? widget.onTap : null,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: AppRadius.pill,
            focusColor: AppColors.cyanLight.withValues(alpha: 0.16),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 10,
              ),
              // The outer label already says this; reading the text too would repeat it.
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, size: 17, color: fg),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        softWrap: true,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.labelLarge.copyWith(
                          color: fg,
                          fontFeatures: AppTextStyles.tabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

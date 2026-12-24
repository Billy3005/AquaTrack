import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Structured list row with 48 dp minimum height, visible focus highlight,
/// disabled state, and wrapping Vietnamese text support.
class AppListRow extends StatefulWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final bool showDivider;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  const AppListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.showDivider = false,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.sm,
    ),
    this.semanticLabel,
  });

  @override
  State<AppListRow> createState() => _AppListRowState();
}

class _AppListRowState extends State<AppListRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null && widget.enabled;
    final titleColor =
        widget.enabled ? AppColors.textPrimary : AppColors.disabled;
    final subtitleColor =
        widget.enabled ? AppColors.textSecondary : AppColors.disabled;

    final rowContent = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
      child: Padding(
        padding: widget.padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.leading != null) ...[
              widget.leading!,
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    style: AppTextStyles.titleMedium.copyWith(
                      color: titleColor,
                      fontWeight: FontWeight.w500,
                    ),
                    softWrap: true,
                  ),
                  if (widget.subtitleWidget != null) ...[
                    const SizedBox(height: 2),
                    widget.subtitleWidget!,
                  ] else if (widget.subtitle != null &&
                      widget.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle!,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: subtitleColor,
                      ),
                      softWrap: true,
                    ),
                  ],
                ],
              ),
            ),
            if (widget.trailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              widget.trailing!,
            ],
          ],
        ),
      ),
    );

    // A row with its own label is read as that label only.
    final labelledContent = ExcludeSemantics(
      excluding: widget.semanticLabel != null,
      child: rowContent,
    );

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.onTap != null)
          DecoratedBox(
            decoration: BoxDecoration(
              border: _focused
                  ? Border.all(color: AppColors.cyanLight, width: 2)
                  : null,
              borderRadius: AppRadius.surfaceAll,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: interactive ? widget.onTap : null,
                onFocusChange: (value) => setState(() => _focused = value),
                focusColor: AppColors.cyanLight.withValues(alpha: 0.14),
                child: labelledContent,
              ),
            ),
          )
        else
          labelledContent,
        if (widget.showDivider)
          const Divider(
            height: 1,
            thickness: 1,
            color: AppColors.dividerColor,
            indent: AppSpacing.md,
            endIndent: AppSpacing.md,
          ),
      ],
    );

    return Semantics(
      container: true,
      button: widget.onTap != null,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      child: body,
    );
  }
}

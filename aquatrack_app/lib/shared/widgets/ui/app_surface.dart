import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';

/// Quiet flat navy content surface (`#112236`, or `#1A3050` when [raised]).
///
/// Uses [AppRadius.surface] (16 px) with no decorative gradients or drop
/// shadows. When [onTap] is provided, enforces a 48 dp minimum touch target,
/// visible focus outline, and button semantics.
class AppSurface extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool raised;
  final bool showBorder;
  final Color? borderColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final bool enabled;
  final String? semanticLabel;

  const AppSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.raised = false,
    this.showBorder = true,
    this.borderColor,
    this.backgroundColor,
    this.onTap,
    this.enabled = true,
    this.semanticLabel,
  });

  @override
  State<AppSurface> createState() => _AppSurfaceState();
}

class _AppSurfaceState extends State<AppSurface> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.backgroundColor ??
        (widget.raised ? AppColors.surfaceLight : AppColors.surface);
    final interactive = widget.onTap != null && widget.enabled;

    final BorderSide side;
    if (_focused && interactive) {
      side = const BorderSide(color: AppColors.cyanLight, width: 2);
    } else if (widget.showBorder) {
      side = BorderSide(
        color: widget.borderColor ?? AppColors.borderColor,
        width: 1,
      );
    } else {
      side = BorderSide.none;
    }

    final shape = RoundedRectangleBorder(
      borderRadius: AppRadius.surfaceAll,
      side: side,
    );

    if (widget.onTap == null) {
      // One card, one stop: its text never runs into the card next to it.
      return Semantics(
        container: true,
        child: Material(
          color: bg,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      );
    }

    return Semantics(
      container: true,
      button: true,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTouchTarget,
        ),
        child: Material(
          color: bg,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: interactive ? widget.onTap : null,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: AppRadius.surfaceAll,
            focusColor: AppColors.cyanLight.withValues(alpha: 0.14),
            child: ExcludeSemantics(
              excluding: widget.semanticLabel != null,
              child: Padding(padding: widget.padding, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

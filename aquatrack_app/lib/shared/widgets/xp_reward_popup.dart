import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';

/// Floating "+N XP" reward feedback rendered in the nearest [Overlay].
///
/// Uses XP purple tokens (`AppColors.xpPurpleLight`) and bundled typography.
/// Respects [AppMotion.reduceMotion] by showing a stationary confirmation pill
/// briefly without vertical travel.
class XpRewardPopup {
  static void show(BuildContext context, {required int amount, String? label}) {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _XpRewardOverlay(
        amount: amount,
        label: label,
        onDone: () {
          if (entry.mounted) {
            entry.remove();
          }
        },
      ),
    );
    overlay.insert(entry);
  }
}

class _XpRewardOverlay extends StatefulWidget {
  final int amount;
  final String? label;
  final VoidCallback onDone;

  const _XpRewardOverlay({
    required this.amount,
    required this.label,
    required this.onDone,
  });

  @override
  State<_XpRewardOverlay> createState() => _XpRewardOverlayState();
}

class _XpRewardOverlayState extends State<_XpRewardOverlay>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _t;
  Timer? _reducedMotionTimer;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    if (AppMotion.reduceMotion(context)) {
      _reducedMotionTimer = Timer(
        const Duration(milliseconds: 1800),
        widget.onDone,
      );
    } else {
      final controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1800),
      );
      controller.addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onDone();
        }
      });
      _controller = controller;
      _t = controller;
      controller.forward();
    }
  }

  @override
  void dispose() {
    _reducedMotionTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: AppRadius.pill,
        border: Border.all(
          color: AppColors.xpPurpleLight.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '+${widget.amount} XP',
              style: AppTextStyles.headlineMedium.copyWith(
                color: AppColors.xpPurpleLight,
                fontFeatures: AppTextStyles.tabularFigures,
              ),
            ),
            if (widget.label != null && widget.label!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                widget.label!,
                textAlign: TextAlign.center,
                style: AppTextStyles.labelSmall.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ],
        ),
      ),
    );

    final announced = IgnorePointer(
      child: Semantics(
        container: true,
        liveRegion: true,
        excludeSemantics: true,
        label:
            'Nhận ${widget.amount} XP${widget.label != null ? ', ${widget.label}' : ''}',
        child: Center(child: card),
      ),
    );

    final anim = _t;
    if (anim == null) {
      return Positioned(
        top: size.height * 0.4,
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        child: announced,
      );
    }

    return AnimatedBuilder(
      animation: anim,
      builder: (context, _) {
        // In fast, still long enough to read, then out.
        final v = anim.value;
        final opacity = math.min(v / 0.1, (1 - v) / 0.2).clamp(0.0, 1.0);
        final rise = AppMotion.standardCurve.transform(v) * 56;
        return Positioned(
          top: size.height * 0.42 - rise,
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          child: Opacity(
            opacity: opacity,
            alwaysIncludeSemantics: true,
            child: announced,
          ),
        );
      },
    );
  }
}

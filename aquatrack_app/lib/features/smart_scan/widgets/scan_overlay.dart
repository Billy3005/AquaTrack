import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Camera framing overlay for Smart Scan ("Mực nước").
///
/// Uses a clean oval cutout over the dark camera scrim, respects reduced
/// motion, and shows plain Vietnamese framing guidance (no "AI ·" badge or
/// bare confidence percentages).
class ScanOverlay extends StatefulWidget {
  /// Non-null once a drink has been detected; switches the frame to a calm
  /// confirmed state and pauses the sweep animation.
  final double? detectedConfidence;

  const ScanOverlay({super.key, this.detectedConfidence});

  @override
  State<ScanOverlay> createState() => _ScanOverlayState();
}

class _ScanOverlayState extends State<ScanOverlay>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  void _syncMotion(BuildContext context) {
    final reduce = AppMotion.reduceMotion(context);
    final detected = widget.detectedConfidence != null;
    if (reduce || detected) {
      _controller?.stop();
      _controller?.dispose();
      _controller = null;
    } else {
      _controller ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2200),
      )..repeat(reverse: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion(context);
  }

  @override
  void didUpdateWidget(ScanOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.detectedConfidence != null) !=
        (widget.detectedConfidence != null)) {
      _syncMotion(context);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final detected = widget.detectedConfidence != null;
    final ovalWidth = math.min(
        size.width * (detected ? 0.50 : 0.66), detected ? 190.0 : 250.0);
    final ovalHeight = ovalWidth * 1.25;
    final centerY = detected ? size.height * 0.27 : size.height * 0.5;
    final controller = _controller;

    return IgnorePointer(
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _OvalMaskPainter(
                ovalWidth: ovalWidth,
                ovalHeight: ovalHeight,
                centerY: centerY,
              ),
            ),
          ),
          Positioned(
            left: (size.width - ovalWidth) / 2,
            top: centerY - ovalHeight / 2,
            width: ovalWidth,
            height: ovalHeight,
            child: controller == null
                ? CustomPaint(
                    painter: _OvalFramePainter(
                      sweep: null,
                      detected: detected,
                    ),
                    child: detected
                        ? Center(
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                color: AppColors.cyan,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                color: AppColors.onCyan,
                                size: 32,
                              ),
                            ),
                          )
                        : null,
                  )
                : AnimatedBuilder(
                    animation: controller,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _OvalFramePainter(
                          sweep: controller.value,
                          detected: false,
                        ),
                      );
                    },
                  ),
          ),
          if (!detected)
            Center(
              child: Padding(
                padding: EdgeInsets.only(top: ovalHeight + AppSpacing.xl),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.overlay,
                    borderRadius: AppRadius.pill,
                    border: Border.all(color: AppColors.borderColor),
                  ),
                  child: Text(
                    'Đặt ly hoặc chai vào khung rồi chụp',
                    style: AppTextStyles.labelMedium.copyWith(
                      color: AppColors.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OvalMaskPainter extends CustomPainter {
  final double ovalWidth;
  final double ovalHeight;
  final double centerY;

  _OvalMaskPainter({
    required this.ovalWidth,
    required this.ovalHeight,
    required this.centerY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.58);
    final full = Path()..addRect(Offset.zero & size);
    final ovalRect = Rect.fromCenter(
      center: Offset(size.width / 2, centerY),
      width: ovalWidth,
      height: ovalHeight,
    );
    final cutout = Path()..addOval(ovalRect);
    final masked = Path.combine(PathOperation.difference, full, cutout);
    canvas.drawPath(masked, paint);
  }

  @override
  bool shouldRepaint(covariant _OvalMaskPainter oldDelegate) =>
      oldDelegate.ovalWidth != ovalWidth ||
      oldDelegate.ovalHeight != ovalHeight ||
      oldDelegate.centerY != centerY;
}

class _OvalFramePainter extends CustomPainter {
  final double? sweep;
  final bool detected;

  _OvalFramePainter({required this.sweep, required this.detected});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final accent = detected ? AppColors.cyanLight : AppColors.cyan;

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = accent;
    canvas.drawOval(rect.deflate(1), ringPaint);

    if (!detected && sweep != null) {
      final y = rect.height * (0.14 + sweep! * 0.72);
      final normalizedY =
          ((y - rect.center.dy) / (rect.height / 2)).clamp(-1.0, 1.0);
      final halfSpan = (rect.width / 2) *
          math.sqrt(math.max(0.0, 1.0 - normalizedY * normalizedY));
      if (halfSpan > 8) {
        final sweepPaint = Paint()
          ..color = AppColors.cyanLight.withValues(alpha: 0.75)
          ..strokeWidth = 2;
        canvas.drawLine(
          Offset(rect.center.dx - halfSpan + 6, y),
          Offset(rect.center.dx + halfSpan - 6, y),
          sweepPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _OvalFramePainter oldDelegate) =>
      oldDelegate.sweep != sweep || oldDelegate.detected != detected;
}

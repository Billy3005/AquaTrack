import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Still body of water with a bright waterline, fading into the page
/// background at the bottom. Matches the Home vessel.
class WaterBackdropPainter extends CustomPainter {
  /// Distance from the top edge to the waterline.
  final double surfaceY;

  /// Wave offset in radians.
  final double phase;

  const WaterBackdropPainter({required this.surfaceY, this.phase = 0.4});

  @override
  void paint(Canvas canvas, Size size) {
    if (surfaceY >= size.height) return;

    final crest = Path();
    const segments = 60;
    for (var i = 0; i <= segments; i++) {
      final x = size.width * i / segments;
      final y = surfaceY + math.sin(i / segments * 2.2 * math.pi + phase) * 2.5;
      i == 0 ? crest.moveTo(x, y) : crest.lineTo(x, y);
    }
    final body = Path.from(crest)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.waterBody, AppColors.background],
        ).createShader(
          Rect.fromLTRB(0, surfaceY, size.width, size.height),
        ),
    );
    canvas.drawPath(
      crest,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.cyanLight,
    );
  }

  @override
  bool shouldRepaint(covariant WaterBackdropPainter old) =>
      old.surfaceY != surfaceY || old.phase != phase;
}

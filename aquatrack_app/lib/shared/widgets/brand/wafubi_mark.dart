import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// The Wafubi mark: two arms holding a water drop.
///
/// Same geometry as `assets/branding/app_icon.svg` (1024 grid) without the
/// gradient plate, so it can float on navy or on water.
class WafubiMark extends StatelessWidget {
  final double size;

  const WafubiMark({super.key, this.size = 88});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: const CustomPaint(painter: _WafubiMarkPainter()),
      ),
    );
  }
}

class _WafubiMarkPainter extends CustomPainter {
  const _WafubiMarkPainter();

  // The artwork fills 143..881 of the 1024 grid; crop to it.
  static const double _origin = 140;
  static const double _extent = 744;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _extent, size.height / _extent);
    canvas.translate(-_origin, -_origin);

    const radius = Radius.circular(320);
    final arm = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 98;

    canvas.drawPath(
      Path()
        ..moveTo(377, 802)
        ..arcToPoint(const Offset(832, 512), radius: radius, clockwise: false)
        ..arcToPoint(const Offset(377, 222), radius: radius, clockwise: false),
      arm..color = AppColors.cyan,
    );
    canvas.drawPath(
      Path()
        ..moveTo(647, 802)
        ..arcToPoint(const Offset(192, 512), radius: radius)
        ..arcToPoint(const Offset(647, 222), radius: radius),
      arm..color = AppColors.textPrimary,
    );

    final fist = Paint()..color = AppColors.cyan;
    canvas.drawCircle(const Offset(377, 222), 58, fist);
    canvas.drawCircle(const Offset(377, 802), 58, fist);
    fist.color = AppColors.textPrimary;
    canvas.drawCircle(const Offset(647, 222), 58, fist);
    canvas.drawCircle(const Offset(647, 802), 58, fist);

    canvas.drawPath(
      Path()
        ..moveTo(512, 336)
        ..cubicTo(512, 336, 646, 480, 646, 574)
        ..arcToPoint(
          const Offset(378, 574),
          radius: const Radius.circular(134),
          largeArc: true,
        )
        ..cubicTo(378, 480, 512, 336, 512, 336)
        ..close(),
      Paint()..color = AppColors.cyanLight,
    );
  }

  @override
  bool shouldRepaint(covariant _WafubiMarkPainter oldDelegate) => false;
}

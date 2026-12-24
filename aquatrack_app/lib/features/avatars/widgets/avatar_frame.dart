import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Decorative frames drawn around an avatar bubble.
enum AvatarFrameStyle { ripple, bubbles, lotus, coral, ice, koi }

/// Paints [frame] around [child]. [size] is the full footprint including the
/// frame, so swapping frames never moves the surrounding layout.
class AvatarFrame extends StatelessWidget {
  /// Frame footprint relative to the avatar bubble it surrounds.
  static const double scale = 1.34;

  final AvatarFrameStyle frame;
  final double size;
  final Widget Function(double bubbleSize) builder;

  const AvatarFrame({
    super.key,
    required this.frame,
    required this.size,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _FramePainter(frame, front: false),
        foregroundPainter: _FramePainter(frame, front: true),
        child: Center(child: builder(size / scale)),
      ),
    );
  }
}

/// Artwork colours. They belong to the drawings, not to the app theme.
abstract final class _Ink {
  static const deep = Color(0xFF0077B6);
  static const water = Color(0xFF00B4D8);
  static const foam = Color(0xFF90E0EF);
  static const white = Color(0xFFF4FBFF);
  static const leafDark = Color(0xFF1F7A5C);
  static const leaf = Color(0xFF3DAA7D);
  static const leafLight = Color(0xFF8AD9AE);
  static const petalDark = Color(0xFFE0679A);
  static const petal = Color(0xFFF6A5C4);
  static const petalLight = Color(0xFFFFE1EC);
  static const pollen = Color(0xFFFFD166);
  static const coralDark = Color(0xFFC9444F);
  static const coral = Color(0xFFFF7A6B);
  static const coralLight = Color(0xFFFFB199);
  static const iceDark = Color(0xFF5BA6D6);
  static const ice = Color(0xFFA9DCF5);
  static const koiRed = Color(0xFFF2542D);
  static const koiInk = Color(0xFF22324A);
}

/// All drawings use a unit space: the bubble has radius 1, centred on (0, 0).
class _FramePainter extends CustomPainter {
  final AvatarFrameStyle frame;

  /// Whether this pass paints the parts that overlap the avatar's edge.
  final bool front;

  const _FramePainter(this.frame, {required this.front});

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.width / 2 / AvatarFrame.scale);
    switch (frame) {
      case AvatarFrameStyle.ripple:
        if (!front) _ripple(canvas);
      case AvatarFrameStyle.bubbles:
        front ? _bubbles(canvas) : _ring(canvas, _Ink.deep, _Ink.foam);
      case AvatarFrameStyle.lotus:
        front ? _lotus(canvas) : _ring(canvas, _Ink.leafDark, _Ink.leafLight);
      case AvatarFrameStyle.coral:
        if (front) _coral(canvas);
      case AvatarFrameStyle.ice:
        if (!front) _ice(canvas);
      case AvatarFrameStyle.koi:
        front ? _koiPair(canvas) : _ring(canvas, _Ink.deep, _Ink.water);
    }
    canvas.restore();
  }

  Offset _polar(double degrees, double radius) {
    final a = degrees * math.pi / 180;
    return Offset(math.cos(a) * radius, math.sin(a) * radius);
  }

  void _ring(Canvas canvas, Color from, Color to) {
    final rect = Rect.fromCircle(center: Offset.zero, radius: 1.07);
    canvas.drawCircle(
      Offset.zero,
      1.07,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.075
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [from, to],
        ).createShader(rect),
    );
  }

  // Three stacked rosettes of wave crests, like cut paper.
  void _ripple(Canvas canvas) {
    void layer(double radius, double lift, double phase, Color color) {
      const crests = 11;
      final path = Path();
      for (var i = 0; i <= 330; i++) {
        final t = i / 330 * crests;
        final p = (t + phase) % 1;
        // A crest rises slowly and falls quickly, so the ring seems to turn.
        final h = p < 0.68
            ? math.sin(p / 0.68 * math.pi / 2)
            : math.cos((p - 0.68) / 0.32 * math.pi / 2);
        final o = _polar(i / 330 * 360, radius + lift * h);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path..close(), Paint()..color = color);
    }

    layer(1.18, 0.12, 0, _Ink.deep);
    layer(1.10, 0.11, 0.38, _Ink.water);
    layer(1.02, 0.10, 0.74, _Ink.foam);
  }

  void _bubbles(Canvas canvas) {
    // angle, distance, radius: large at the bottom, thinning as they rise.
    const spots = [
      (112.0, 1.10, 0.200),
      (78.0, 1.13, 0.130),
      (143.0, 1.12, 0.125),
      (56.0, 1.08, 0.170),
      (165.0, 1.09, 0.080),
      (33.0, 1.13, 0.090),
      (96.0, 1.25, 0.060),
      (184.0, 1.13, 0.105),
      (14.0, 1.08, 0.060),
      (204.0, 1.08, 0.055),
      (-6.0, 1.15, 0.075),
      (-28.0, 1.09, 0.045),
      (228.0, 1.13, 0.045),
      (-50.0, 1.13, 0.035),
      (130.0, 1.25, 0.045),
      (42.0, 1.24, 0.045),
    ];
    for (final (angle, distance, r) in spots) {
      final c = _polar(angle, distance);
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas
        ..drawCircle(
          c,
          r,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(-0.35, -0.4),
              radius: 1.05,
              colors: [_Ink.foam, _Ink.water, _Ink.deep],
              stops: [0, 0.55, 1],
            ).createShader(rect),
        )
        ..drawCircle(
          c,
          r * 0.94,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.12
            ..color = _Ink.foam,
        )
        ..drawCircle(
          c + Offset(-r * 0.34, -r * 0.38),
          r * 0.2,
          Paint()..color = _Ink.white,
        );
    }
  }

  void _lotus(Canvas canvas) {
    void pad(double angle, double distance, double r, double turn) {
      final c = _polar(angle, distance);
      final rect = Rect.fromCircle(center: Offset.zero, radius: r);
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..rotate(turn * math.pi / 180);
      final leaf = Path()
        ..moveTo(0, 0)
        ..arcTo(rect, 0.28, math.pi * 2 - 0.56, false)
        ..close();
      canvas.drawPath(
        leaf,
        Paint()
          ..shader = const RadialGradient(
            colors: [_Ink.leafLight, _Ink.leaf, _Ink.leafDark],
            stops: [0, 0.55, 1],
          ).createShader(rect),
      );
      final vein = Paint()
        ..color = _Ink.leafDark
        ..strokeWidth = r * 0.06
        ..strokeCap = StrokeCap.round;
      for (var i = 1; i < 7; i++) {
        final a = i * math.pi * 2 / 7;
        canvas.drawLine(
          Offset.zero,
          Offset(math.cos(a), math.sin(a)) * r * 0.74,
          vein,
        );
      }
      canvas.restore();
    }

    pad(152, 1.10, 0.17, 150);
    pad(28, 1.10, 0.17, 20);
    pad(176, 1.12, 0.10, 200);
    pad(4, 1.12, 0.10, -30);
    pad(122, 1.10, 0.23, 110);
    pad(58, 1.10, 0.23, 60);
    pad(-58, 1.08, 0.13, -70);
    pad(-36, 1.10, 0.08, 10);

    void petal(double degrees, double length, double width, List<Color> tint) {
      canvas
        ..save()
        ..rotate(degrees * math.pi / 180);
      final shape = Path()
        ..moveTo(0, 0)
        ..cubicTo(
            -width, -length * 0.35, -width * 0.8, -length * 0.8, 0, -length)
        ..cubicTo(width * 0.8, -length * 0.8, width, -length * 0.35, 0, 0)
        ..close();
      canvas
        ..drawPath(
          shape,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: tint,
            ).createShader(Rect.fromLTRB(-width, -length, width, 0)),
        )
        ..restore();
    }

    canvas
      ..save()
      ..translate(0, 1.24);
    for (final d in const [-78.0, 78.0, -52.0, 52.0, -26.0, 26.0, 0.0]) {
      petal(d, 0.40, 0.13, const [_Ink.petalDark, _Ink.petal]);
    }
    for (final d in const [-58.0, 58.0, -30.0, 30.0, 0.0]) {
      petal(d, 0.29, 0.10, const [_Ink.petal, _Ink.petalLight]);
    }
    canvas
      ..drawCircle(const Offset(0, -0.05), 0.055, Paint()..color = _Ink.pollen)
      ..restore();
  }

  void _coral(Canvas canvas) {
    void stroke(Path path, double width, Color color) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = width
          ..color = color,
      );
    }

    // side: 1 grows to the right from the bottom, -1 to the left.
    void colony(int side, double reach, List<(double, double)> twigs) {
      double at(double along) => 90 - side * along;

      final twigPaths = Path();
      for (final (along, length) in twigs) {
        final root = _polar(at(along), 1.07);
        final knee = _polar(at(along + 7), 1.07 + length * 0.55);
        final tip = _polar(at(along + 9), 1.07 + length);
        final fork = _polar(at(along + 17), 1.07 + length * 0.86);
        twigPaths
          ..moveTo(root.dx, root.dy)
          ..quadraticBezierTo(knee.dx, knee.dy, tip.dx, tip.dy)
          ..moveTo(knee.dx, knee.dy)
          ..lineTo(fork.dx, fork.dy);
      }
      stroke(twigPaths, 0.085, _Ink.coralDark);
      stroke(twigPaths, 0.055, _Ink.coral);

      // The trunk tapers along the ring.
      const steps = 160;
      for (final (extra, color) in const [
        (0.03, _Ink.coralDark),
        (0.0, _Ink.coral),
      ]) {
        for (var i = 0; i <= steps; i++) {
          final t = i / steps;
          canvas.drawCircle(
            _polar(at(t * reach), 1.07),
            0.062 * (1 - t * 0.62) + extra / 2,
            Paint()..color = color,
          );
        }
      }
      for (final (along, length) in twigs) {
        canvas.drawCircle(
          _polar(at(along + 9), 1.07 + length),
          0.026,
          Paint()..color = _Ink.coralLight,
        );
      }
    }

    colony(1, 138, const [
      (16, 0.17),
      (36, 0.20),
      (58, 0.18),
      (80, 0.16),
      (102, 0.13),
      (122, 0.09),
    ]);
    colony(-1, 118, const [
      (14, 0.18),
      (33, 0.16),
      (54, 0.20),
      (76, 0.15),
      (98, 0.11),
    ]);

    // Starfish where the two colonies meet.
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final o = _polar(-90 + i * 36 + 8, i.isEven ? 0.20 : 0.088) +
          const Offset(0, 1.09);
      i == 0 ? star.moveTo(o.dx, o.dy) : star.lineTo(o.dx, o.dy);
    }
    star.close();
    stroke(star, 0.075, const Color(0xFFD98A1F));
    canvas.drawPath(star, Paint()..color = const Color(0xFFD98A1F));
    stroke(star, 0.035, _Ink.pollen);
    canvas.drawPath(star, Paint()..color = _Ink.pollen);
    for (var i = 0; i < 5; i++) {
      canvas.drawCircle(
        _polar(-90 + i * 72 + 8, 0.10) + const Offset(0, 1.09),
        0.016,
        Paint()..color = const Color(0xFFD98A1F),
      );
    }
  }

  void _ice(Canvas canvas) {
    // Shards grouped into six clusters, echoing a snowflake.
    const cluster = [
      (-22.0, 0.10, 6.0),
      (22.0, 0.10, 6.0),
      (-11.0, 0.19, 7.0),
      (11.0, 0.19, 7.0),
      (0.0, 0.33, 7.5),
    ];
    for (var k = 0; k < 6; k++) {
      final base = -90.0 + k * 60;
      for (final (offset, length, half) in cluster) {
        final a = base + offset;
        final left = _polar(a - half, 1.0);
        final right = _polar(a + half, 1.0);
        final shoulderL = _polar(a - half * 0.8, 1.0 + length * 0.55);
        final shoulderR = _polar(a + half * 0.8, 1.0 + length * 0.55);
        final tip = _polar(a, 1.0 + length);
        final root = _polar(a, 0.98);
        canvas
          ..drawPath(
            Path()..addPolygon([root, left, shoulderL, tip], true),
            Paint()..color = _Ink.white,
          )
          ..drawPath(
            Path()..addPolygon([root, tip, shoulderR, right], true),
            Paint()..color = offset == 0 ? _Ink.ice : _Ink.iceDark,
          );
      }
    }
    canvas.drawCircle(
      Offset.zero,
      1.025,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.08
        ..color = _Ink.ice,
    );
  }

  void _koiPair(Canvas canvas) {
    _koi(canvas, 48, const [
      (0.17, 0.05, 0.10, 0.10),
      (0.47, -0.06, 0.13, 0.10),
      (0.58, -0.02, 0.07, 0.07),
      (0.80, 0.03, 0.07, 0.06),
    ]);
    canvas
      ..save()
      ..rotate(math.pi);
    _koi(canvas, 48, const [
      (0.10, 0.0, 0.055, 0.07),
      (0.36, 0.07, 0.14, 0.10),
      (0.50, 0.03, 0.06, 0.07),
      (0.70, -0.05, 0.09, 0.07),
    ]);
    canvas.restore();
  }

  /// One koi swimming along the ring, nose at [noseAngle], body trailing back.
  /// Each patch is (position along, side offset, half length, half width).
  void _koi(
    Canvas canvas,
    double noseAngle,
    List<(double, double, double, double)> patches,
  ) {
    const length = 84.0;
    const track = 1.10;
    Offset at(double t, double side) =>
        _polar(noseAngle + t * length, track + side);
    // Round snout, widest at the shoulders, slim before the tail.
    double girth(double t) {
      const wide = 0.128;
      if (t < 0.3) {
        final u = 1 - t / 0.3;
        return wide * math.sqrt(1 - math.pow(u, 2.3));
      }
      final u = (t - 0.3) / 0.7;
      return wide * (1 - 0.80 * u * u * (3 - 2 * u));
    }

    Path outline() {
      const steps = 60;
      final path = Path();
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        final o = at(t, girth(t));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      for (var i = steps; i >= 0; i--) {
        final t = i / steps;
        final o = at(t, -girth(t));
        path.lineTo(o.dx, o.dy);
      }
      return path..close();
    }

    final fin = Paint()..color = _Ink.petalLight.withValues(alpha: 0.92);
    // Pectoral fins, then the split tail.
    for (final s in const [1.0, -1.0]) {
      final a = at(0.24, 0.10 * s);
      final b = at(0.43, 0.225 * s);
      final c = at(0.36, 0.09 * s);
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..quadraticBezierTo(
              at(0.30, 0.235 * s).dx, at(0.30, 0.235 * s).dy, b.dx, b.dy)
          ..quadraticBezierTo(
              at(0.40, 0.13 * s).dx, at(0.40, 0.13 * s).dy, c.dx, c.dy)
          ..close(),
        fin,
      );
      final root = at(0.90, 0);
      final far = at(1.22, 0.15 * s);
      canvas.drawPath(
        Path()
          ..moveTo(root.dx, root.dy)
          ..quadraticBezierTo(
              at(1.02, 0.15 * s).dx, at(1.02, 0.15 * s).dy, far.dx, far.dy)
          ..quadraticBezierTo(at(1.10, 0.03 * s).dx, at(1.10, 0.03 * s).dy,
              at(1.07, 0).dx, at(1.07, 0).dy)
          ..close(),
        fin,
      );
    }

    final body = outline();
    canvas.drawPath(body, Paint()..color = _Ink.white);
    canvas
      ..save()
      ..clipPath(body);
    for (final (along, side, long, wide) in patches) {
      final blotch = Path();
      for (var i = 0; i < 40; i++) {
        final a = i / 40 * math.pi * 2;
        final wobble = 1 + 0.10 * math.sin(a * 3 + along * 20);
        final o = at(
          along + math.cos(a) * long * wobble,
          side + math.sin(a) * wide * wobble,
        );
        i == 0 ? blotch.moveTo(o.dx, o.dy) : blotch.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(blotch..close(), Paint()..color = _Ink.koiRed);
    }
    canvas.restore();

    for (final s in const [1.0, -1.0]) {
      canvas.drawCircle(
        at(0.085, 0.066 * s),
        0.017,
        Paint()..color = _Ink.koiInk,
      );
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.frame != frame || old.front != front;
}

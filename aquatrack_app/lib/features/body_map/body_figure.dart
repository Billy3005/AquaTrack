import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import 'body_art.dart';

/// Body that fills with water up to [level] (0 to 1). Tapping a part reports
/// its id; tapping the body elsewhere reports `skin`.
class BodyFigure extends StatelessWidget {
  final double level;
  final String? selected;
  final ValueChanged<String> onSelect;

  const BodyFigure({
    super.key,
    required this.level,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: bodyArtSize.aspectRatio,
      child: LayoutBuilder(
        builder: (context, constraints) => GestureDetector(
          onTapUp: (details) {
            final scale = bodyArtSize.width / constraints.maxWidth;
            final part = bodyPartAt(details.localPosition * scale);
            if (part != null) onSelect(part);
          },
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: level.clamp(0, 1).toDouble()),
            duration: AppMotion.resolve(context, AppMotion.waterRise),
            curve: AppMotion.waterCurve,
            builder: (context, value, _) => RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _BodyPainter(level: value, selected: selected),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final Path _outline = parseArtPath(bodyOutline);

final Map<String, _OrganPaths> _organs = {
  for (final entry in organArt.entries) entry.key: _OrganPaths(entry.value),
};

class _OrganPaths {
  final List<Path> fills;
  final List<Path> lines;
  final List<(Path, double)> tubes;

  _OrganPaths(OrganArt art)
      : fills = [for (final d in art.fills) parseArtPath(d)],
        lines = [for (final d in art.lines) parseArtPath(d)],
        tubes = [for (final (d, width) in art.tubes) (parseArtPath(d), width)];

  /// Generous on purpose: a bone or kidney is far smaller than a fingertip.
  bool near(Offset point) => fills.any(
        (path) =>
            path.contains(point) ||
            path.getBounds().inflate(10).contains(point),
      );
}

/// Finds the part under [point], given in artwork coordinates.
String? bodyPartAt(Offset point) {
  final frontToBack = _organs.keys.toList().reversed;
  for (final id in frontToBack) {
    if (_organs[id]!.fills.any((path) => path.contains(point))) return id;
  }
  for (final id in frontToBack) {
    if (_organs[id]!.near(point)) return id;
  }
  return _outline.contains(point) ? 'skin' : null;
}

class _BodyPainter extends CustomPainter {
  final double level;
  final String? selected;

  const _BodyPainter({required this.level, required this.selected});

  static const _bubbles = [
    (Offset(150, 400), 3.0),
    (Offset(262, 388), 2.5),
    (Offset(182, 470), 2.5),
    (Offset(214, 398), 2.0),
    (Offset(122, 520), 3.0),
    (Offset(276, 500), 2.5),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const bounds = Rect.fromLTWH(0, 0, 400, 600);
    canvas.save();
    canvas.scale(size.width / bodyArtSize.width);
    canvas.saveLayer(bounds, Paint());

    canvas.drawPath(
      _outline,
      Paint()
        ..shader = _vertical(bounds, AppColors.bodyTop, AppColors.bodyBottom),
    );
    if (level > 0) _paintWater(canvas);
    final skin = selected == 'skin';
    canvas.drawPath(
      _outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = skin ? 3.5 : 1.8
        ..color = skin
            ? AppColors.textPrimary
            : AppColors.cyanLight.withValues(alpha: 0.6),
    );
    _organs.forEach((id, organ) => _paintOrgan(canvas, id, organ));

    // Fade the cut-off arms and hips into the page.
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          const Offset(0, 516),
          const Offset(0, 588),
          [AppColors.background, AppColors.background.withValues(alpha: 0)],
        ),
    );
    canvas.restore();
    canvas.restore();
  }

  void _paintWater(Canvas canvas) {
    final y = bodyArtSize.height - level * (bodyArtSize.height - bodyArtTop);
    Path crest(double at, double height) {
      final path = Path()..moveTo(0, at);
      for (var x = 8.0; x <= 400; x += 8) {
        path.lineTo(x, at - math.sin(x / 400 * 2 * math.pi) * height);
      }
      return path;
    }

    Path below(Path top) => Path.from(top)
      ..lineTo(400, 600)
      ..lineTo(0, 600)
      ..close();

    canvas.save();
    canvas.clipPath(_outline);
    canvas.drawPath(
      below(crest(y - 5, -5)),
      Paint()..color = AppColors.cyan.withValues(alpha: 0.35),
    );
    final front = crest(y, 5);
    canvas.drawPath(
      below(front),
      Paint()
        ..shader = _vertical(
          Rect.fromLTRB(0, y, 400, 601),
          AppColors.bodyWaterTop,
          AppColors.bodyWaterBottom,
        ),
    );
    canvas.drawPath(
      front,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = AppColors.cyanLight,
    );
    for (final (center, radius) in _bubbles) {
      if (center.dy < y + 20) continue;
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = AppColors.cyanLight.withValues(alpha: 0.35),
      );
    }
    canvas.restore();
  }

  void _paintOrgan(Canvas canvas, String id, _OrganPaths organ) {
    final active = id == selected;
    final dim = !active && selected != null && selected != 'skin';
    final (top, bottom) = active
        ? (AppColors.textPrimary, AppColors.organActiveBottom)
        : dim
            ? (AppColors.organDimTop, AppColors.organDimBottom)
            : (AppColors.organTop, AppColors.organBottom);

    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..color = color;

    if (active) {
      final color = AppColors.cyanLight.withValues(alpha: 0.75);
      const blur = MaskFilter.blur(BlurStyle.normal, 9);
      for (final path in organ.fills) {
        canvas.drawPath(path, stroke(color, 8)..maskFilter = blur);
      }
      for (final (path, width) in organ.tubes) {
        canvas.drawPath(path, stroke(color, width + 6)..maskFilter = blur);
      }
    }
    for (final (path, width) in organ.tubes) {
      canvas.drawPath(path, stroke(AppColors.organEdge, width + 3));
    }
    for (final (path, width) in organ.tubes) {
      canvas.drawPath(path, stroke(top, width));
    }
    for (final path in organ.fills) {
      canvas.drawPath(path, stroke(AppColors.organEdge, 3));
      canvas.drawPath(
        path,
        Paint()..shader = _vertical(path.getBounds(), top, bottom),
      );
    }
    for (final path in organ.lines) {
      canvas.drawPath(
        path,
        stroke(AppColors.organDetail.withValues(alpha: 0.75), 2.2),
      );
    }
  }

  Shader _vertical(Rect rect, Color top, Color bottom) =>
      ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [top, bottom]);

  @override
  bool shouldRepaint(_BodyPainter old) =>
      old.level != level || old.selected != selected;
}

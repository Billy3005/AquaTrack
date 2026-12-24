import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Standard viewport sizes verified across all Wafubi screens.
const List<Size> kWafubiTestSizes = <Size>[
  Size(320, 568),
  Size(360, 800),
  Size(412, 915),
  Size(800, 1280),
];

/// Standard text scale factors verified across all Wafubi screens.
const List<double> kWafubiTestTextScales = <double>[1.0, 1.3, 2.0];

/// Pumps [builder] across every combination of [sizes] and [textScales],
/// asserting zero layout/render exceptions (including RenderFlex overflows).
///
/// Wraps each configuration in a unique [KeyedSubtree] so [ProviderScope] and
/// widget state reset cleanly on every iteration.
Future<void> expectResponsiveMatrix(
  WidgetTester tester, {
  required Widget Function(double textScale) builder,
  List<Size> sizes = kWafubiTestSizes,
  List<double> textScales = kWafubiTestTextScales,
  Future<void> Function(WidgetTester tester, Size size, double textScale)?
      verify,
  Duration settleDuration = const Duration(milliseconds: 60),
}) async {
  addTearDown(tester.view.reset);
  var iteration = 0;

  for (final size in sizes) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;

    for (final scale in textScales) {
      iteration++;
      await tester.pumpWidget(
        KeyedSubtree(
          key: ValueKey<String>(
              'matrix_${size.width}x${size.height}_$scale#$iteration'),
          child: builder(scale),
        ),
      );
      await tester.pump(settleDuration);
      await tester.pump(settleDuration);

      final exception = tester.takeException();
      expect(
        exception,
        isNull,
        reason:
            'Unexpected exception at ${size.width.toInt()}x${size.height.toInt()} '
            '(textScale $scale): $exception',
      );

      if (verify != null) {
        await verify(tester, size, scale);
      }
    }
  }
}

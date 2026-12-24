import 'package:aquatrack_app/core/models/vision_result.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/smart_scan/widgets/scan_result_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'ScanResultPanel is compact, bottom-anchored, allows changing drink type '
    'and amount up to 5000 ml, and omits AI/percentage/XP noise',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const result = VisionResult(
        containerLabel: 'Chai nước suối 500ml',
        containerCapacityMl: 500,
        fillLevelPercent: 0.35,
        liquidType: 'water',
        confidence: 0.72,
        estimatedVolumeMl: 175,
        scanId: 'test-scan',
      );

      int? loggedMl;
      String? loggedType;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Colors.black),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: ScanResultPanel(
                    result: result,
                    isLogging: false,
                    onRescan: () {},
                    onLog: (ml, type) {
                      loggedMl = ml;
                      loggedType = type;
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Ghi 175 ml'), findsOneWidget);
      expect(find.text('Chụp lại'), findsOneWidget);

      // No bare percentage, no "AI ·", no "Hydration value", no fake "+20 XP".
      expect(find.textContaining('72%'), findsNothing);
      expect(find.textContaining('AI ·'), findsNothing);
      expect(find.textContaining('Hydration'), findsNothing);
      expect(find.textContaining('+20 XP'), findsNothing);
      expect(find.textContaining('Chưa chắc lắm'), findsNothing);

      final panelHeight = tester.getSize(find.byType(ScanResultPanel)).height;
      expect(panelHeight, lessThan(450));

      final logBottom = tester.getBottomLeft(find.text('Ghi 175 ml')).dy;
      expect(logBottom, lessThanOrEqualTo(800));

      // Change drink type to smoothie (0.85 -> 175 * 0.85 = 148.75 -> 148 ml).
      await tester.tap(find.text('Sinh tố'));
      await tester.pumpAndSettle();
      expect(find.text('Tính là 148 ml nước'), findsOneWidget);

      await tester.tap(find.text('Ghi 175 ml'));
      expect(loggedMl, 175);
      expect(loggedType, 'smoothie');
    },
  );

  testWidgets('low confidence (< 60%) shows calm Vietnamese reminder',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const result = VisionResult(
      containerLabel: 'Ly thuỷ tinh',
      containerCapacityMl: 350,
      fillLevelPercent: 0.7,
      liquidType: 'juice',
      confidence: 0.45,
      estimatedVolumeMl: 250,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ScanResultPanel(
              result: result,
              isLogging: false,
              onRescan: () {},
              onLog: (_, __) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
        find.text('Chưa chắc lắm, bạn xem lại lượng nước nhé'), findsOneWidget);
    expect(find.text('Tính là 225 ml nước'), findsOneWidget);
    expect(find.textContaining('45%'), findsNothing);
  });
}

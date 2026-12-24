import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/log_drink/providers/log_drink_provider.dart';
import 'package:aquatrack_app/features/log_drink/screens/log_drink_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrapScreen({
    double width = 360,
    double height = 800,
    double textScale = 1.0,
    ProviderContainer? container,
  }) {
    final child = MaterialApp(
      theme: AppTheme.darkTheme,
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: w!,
      ),
      home: const LogDrinkScreen(),
    );
    if (container != null) {
      return UncontrolledProviderScope(container: container, child: child);
    }
    return ProviderScope(child: child);
  }

  group('LogDrinkScreen (Mực nước)', () {
    testWidgets(
        'renders amount first, presets 150/250/350/500, no PREVIEW/XP promise, '
        'and shows effective ml line only for juice and smoothie',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrapScreen());
      await tester.pumpAndSettle();

      expect(find.text('Ghi đồ uống'), findsOneWidget);
      expect(find.text('150 ml'), findsOneWidget);
      expect(find.text('250 ml'), findsOneWidget);
      expect(find.text('350 ml'), findsOneWidget);
      expect(find.text('500 ml'), findsOneWidget);
      expect(find.text('Ghi 250 ml'), findsOneWidget);

      // No preview card, no English "hydration", no fake "+20 XP" promise.
      expect(find.textContaining('PREVIEW'), findsNothing);
      expect(find.textContaining('hydration'), findsNothing);
      expect(find.textContaining('+20 XP'), findsNothing);
      expect(find.textContaining('Tính là'), findsNothing);

      // Amount section sits above Drink type section.
      final amountY = tester.getTopLeft(find.text('Lượng nước')).dy;
      final typeY = tester.getTopLeft(find.text('Loại đồ uống')).dy;
      expect(amountY, lessThan(typeY));

      // Selecting juice shows "Tính là 225 ml nước" (250 * 0.90 = 225).
      await tester.tap(find.text('Nước ép'));
      await tester.pumpAndSettle();
      expect(find.text('Tính là 225 ml nước'), findsOneWidget);

      // Selecting smoothie shows truncated "Tính là 212 ml nước" (250 * 0.85 = 212.5 -> 212).
      await tester.ensureVisible(find.text('Sinh tố'));
      await tester.tap(find.text('Sinh tố'));
      await tester.pumpAndSettle();
      expect(find.text('Tính là 212 ml nước'), findsOneWidget);

      // Back to tea (100%): effective line disappears.
      await tester.tap(find.text('Trà'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tính là'), findsNothing);
    });

    testWidgets(
        'tapping amount lets user type up to 5000 ml and rejects out of range',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(wrapScreen(container: container));
      await tester.pumpAndSettle();

      await tester.tap(find.text('250'));
      await tester.pumpAndSettle();

      expect(find.text('Nhập lượng nước'), findsOneWidget);

      // Out-of-range value rejected cleanly.
      await tester.enterText(find.byType(TextField), '6000');
      await tester.tap(find.text('Xong'));
      await tester.pumpAndSettle();
      expect(find.textContaining('5.000'), findsWidgets);

      // Valid value 3500 ml accepted.
      await tester.enterText(find.byType(TextField), '3500');
      await tester.tap(find.text('Xong'));
      await tester.pumpAndSettle();

      expect(container.read(logDrinkNotifierProvider).amountMl, 3500);
      expect(find.text('Ghi 3.500 ml'), findsOneWidget);
    });

    testWidgets('fits 320 dp width at text scale 1.3 with zero overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrapScreen(width: 320, height: 640, textScale: 1.3),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Sinh tố'));
      await tester.tap(find.text('Sinh tố'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}

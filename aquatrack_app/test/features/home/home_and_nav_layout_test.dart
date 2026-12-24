import 'dart:ui' show Tristate;

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/home/widgets/quick_log_bar.dart';
import 'package:aquatrack_app/shared/widgets/bottom_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_helpers.dart';

void main() {
  const viewports = <Size>[
    Size(320, 568),
    Size(360, 800),
    Size(412, 915),
    Size(800, 1280),
  ];

  const textScales = <double>[1.0, 1.3, 2.0];

  group('Home and BottomNav responsive layout matrix', () {
    for (final size in viewports) {
      for (final scale in textScales) {
        testWidgets(
            'no overflow, no exception, main actions reachable at '
            '${size.width.toInt()}x${size.height.toInt()} scale $scale',
            (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            buildHomeHarness(
              summaryLoader: () async => buildSummary(),
              textScale: scale,
              disableAnimations: true,
            ),
          );
          await tester.pumpAndSettle();

          expect(
            tester.takeException(),
            isNull,
            reason:
                'Unexpected exception/overflow at ${size.width}x${size.height} scale=$scale',
          );

          // At 360x800 scale 1.0, "Ghi 250 ml" must be visible without scrolling.
          if (size == const Size(360, 800) && scale == 1.0) {
            final navTop = tester.getRect(find.byType(WafubiBottomNavBar)).top;
            final primaryRect = tester.getRect(find.text('Ghi 250 ml'));
            expect(
              primaryRect.bottom,
              lessThanOrEqualTo(navTop),
              reason: '"Ghi 250 ml" must be visible above the fold at 360x800',
            );
          }

          // At 320x568 scale 1.3, top line stays one row and quick chips form
          // balanced two-column pairs (never an orphaned "Khác").
          if (size == const Size(320, 568) && scale == 1.3) {
            final streakY = tester.getCenter(find.text('12 ngày')).dy;
            final levelY = tester.getCenter(find.text('Cấp 7')).dy;
            expect(
              (streakY - levelY).abs(),
              lessThan(6.0),
              reason: 'Top line must stay on a single row at 320x568 scale 1.3',
            );

            final quickBar = find.byType(QuickLogBar);
            final chip100Y = tester
                .getCenter(
                  find.descendant(of: quickBar, matching: find.text('100 ml')),
                )
                .dy;
            final chip500Y = tester
                .getCenter(
                  find.descendant(of: quickBar, matching: find.text('500 ml')),
                )
                .dy;
            final chipOtherY = tester
                .getCenter(
                  find.descendant(of: quickBar, matching: find.text('Khác')),
                )
                .dy;
            final chipScanY = tester
                .getCenter(
                  find.descendant(of: quickBar, matching: find.text('Quét')),
                )
                .dy;
            expect((chip100Y - chip500Y).abs(), lessThan(4.0));
            expect((chipOtherY - chipScanY).abs(), lessThan(4.0));
          }

          // Main Home actions exist and are reachable (scrolling if needed at 2.0x).
          final primaryLogBtn = find.text('Ghi 250 ml');
          expect(primaryLogBtn, findsOneWidget);
          await tester.ensureVisible(primaryLogBtn);
          expect(
              tester.getSize(primaryLogBtn).height, greaterThanOrEqualTo(14));

          final customBtn = find.text('Khác');
          expect(customBtn, findsOneWidget);
          await tester.ensureVisible(customBtn);

          // Smart Scan button is mounted and reachable.
          final smartScanBtn = find.byTooltip('Quét ly nước');
          expect(smartScanBtn, findsOneWidget);
          await tester.ensureVisible(smartScanBtn);
          final scanRect = tester.getRect(smartScanBtn);
          expect(scanRect.right, lessThanOrEqualTo(size.width));
          expect(scanRect.bottom, lessThanOrEqualTo(size.height));

          // Formula info entry point is reachable.
          expect(find.byTooltip('Công thức mục tiêu nước'), findsOneWidget);

          // All 5 primary tabs + Thêm are present inside the bottom nav bar.
          for (final label in const [
            'Nước',
            'Coach',
            'Nhiệm vụ',
            'Bạn bè',
            'Hồ sơ',
            'Thêm',
          ]) {
            final tabFinder = find.descendant(
              of: find.byType(WafubiBottomNavBar),
              matching: find.text(label),
            );
            expect(tabFinder, findsOneWidget);
            final rect = tester.getRect(tabFinder);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(size.width));
            expect(rect.bottom, lessThanOrEqualTo(size.height));
          }

          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('Bottom navigation insets, icons, and semantics', () {
    testWidgets('uses SafeArea inset without extra 32 px hardcoded gap',
        (tester) async {
      for (final bottomInset in const <double>[0, 24, 48]) {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(412, 915),
                padding: EdgeInsets.only(bottom: bottomInset),
                viewPadding: EdgeInsets.only(bottom: bottomInset),
              ),
              child: Scaffold(
                body: const SizedBox.expand(),
                bottomNavigationBar: WafubiBottomNavBar(
                  selectedIndex: 0,
                  onMoreRoute: false,
                  tabKeys: const [null, null, null, null, null],
                  onSelectTab: (_) {},
                  onOpenMore: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final navBarHeight =
            tester.getSize(find.byType(WafubiBottomNavBar)).height;
        // Without the old 32 px hardcoded bottom padding, bar height is roughly
        // 60–68 px + bottomInset (never ~92 px + bottomInset).
        expect(
          navBarHeight,
          lessThanOrEqualTo(bottomInset + 76),
          reason:
              'Bottom nav height ($navBarHeight) too tall for inset $bottomInset',
        );
        expect(
          navBarHeight,
          greaterThanOrEqualTo(bottomInset + 48),
          reason: 'Bottom nav must satisfy 48 dp minimum touch target',
        );
      }
    });

    testWidgets(
        'selected tab uses filled icon and selected semantics; others use outlined',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: const SizedBox.expand(),
              bottomNavigationBar: WafubiBottomNavBar(
                selectedIndex: 0,
                onMoreRoute: false,
                tabKeys: const [null, null, null, null, null],
                onSelectTab: (_) {},
                onOpenMore: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tab 0 (Nước) selected -> filled icon; Tabs 1..4 unselected -> outlined icons.
        expect(find.byIcon(Icons.water_drop), findsOneWidget);
        expect(find.byIcon(Icons.water_drop_outlined), findsNothing);
        expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
        expect(find.byIcon(Icons.flag_outlined), findsOneWidget);
        expect(find.byIcon(Icons.people_outline), findsOneWidget);
        expect(find.byIcon(Icons.person_outline), findsOneWidget);

        // Semantics selected flag is set accurately.
        final waterSemantics =
            tester.getSemantics(find.bySemanticsLabel('Nước'));
        expect(waterSemantics.flagsCollection.isSelected, Tristate.isTrue);

        final chatSemantics =
            tester.getSemantics(find.bySemanticsLabel('Coach'));
        expect(chatSemantics.flagsCollection.isSelected, Tristate.isFalse);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('all bottom nav tab labels share identical uniform font size',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: const SizedBox.expand(),
              bottomNavigationBar: WafubiBottomNavBar(
                selectedIndex: 0,
                onMoreRoute: false,
                tabKeys: const [null, null, null, null, null],
                onSelectTab: (_) {},
                onOpenMore: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final heights = [
        for (final label in const [
          'Nước',
          'Coach',
          'Nhiệm vụ',
          'Bạn bè',
          'Hồ sơ',
          'Thêm',
        ])
          tester.getSize(find.text(label)).height,
      ];
      for (final h in heights) {
        expect(
          (h - heights.first).abs(),
          lessThan(0.5),
          reason: 'All nav labels must render at the same uniform text size',
        );
      }
      expect(tester.takeException(), isNull);
    });
  });
}

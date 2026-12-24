import 'package:aquatrack_app/core/providers/user_stats_provider.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/body_map/body_art.dart';
import 'package:aquatrack_app/features/body_map/body_figure.dart';
import 'package:aquatrack_app/features/body_map/body_map_screen.dart';
import 'package:aquatrack_app/features/body_map/body_parts.dart';
import 'package:aquatrack_app/features/home/providers/home_provider.dart';
import 'package:aquatrack_app/shared/models/daily_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auth/auth_screens_test.dart' show tapText;
import '../home/home_test_helpers.dart';

Widget bodyMapApp({
  Future<DailySummary> Function()? load,
  double scale = 1,
}) =>
    ProviderScope(
      overrides: [
        homeNotifierProvider.overrideWith(
          () => StubHomeNotifier(
            load ??
                () async => DailySummary.mock().copyWith(
                      dailyGoalMl: 2000,
                      totalEffectiveMl: 900,
                    ),
          ),
        ),
        userStatsProvider.overrideWith((ref) => throw Exception('offline')),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: const BodyMapScreen(),
        ),
      ),
    );

void main() {
  test('every part is drawn inside the figure and can be tapped', () {
    final outline = parseArtPath(bodyOutline).getBounds();
    expect(outline.top, closeTo(bodyArtTop, 1));
    expect(
      {...organArt.keys, 'skin'},
      bodyParts.map((part) => part.id).toSet(),
    );
    const taps = {
      'brain': Offset(225, 78),
      'heart': Offset(214, 325),
      'lungs': Offset(145, 310),
      'kidneys': Offset(250, 435),
      'muscles': Offset(75, 320),
      'bones': Offset(328, 320),
      'skin': Offset(200, 130),
    };
    taps.forEach((id, point) => expect(bodyPartAt(point), id));
    expect(bodyPartAt(const Offset(200, 545)), 'kidneys', reason: 'bladder');
    expect(bodyPartAt(const Offset(10, 60)), isNull);
  });

  testWidgets('fits every size and text scale', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in const [
      Size(320, 568),
      Size(360, 800),
      Size(412, 915),
      Size(800, 1280),
    ]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          KeyedSubtree(key: UniqueKey(), child: bodyMapApp(scale: scale)),
        );
        await tester.pumpAndSettle();
        for (final part in bodyParts) {
          await tapText(tester, part.name);
          await tester.pumpAndSettle();
          expect(find.text('${part.waterPercent}%'), findsOneWidget);
        }
        expect(tester.takeException(), isNull, reason: '$size x$scale');
      }
    }
  });

  testWidgets('tapping the drawing answers on screen, even on a short phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(bodyMapApp());
    await tester.pumpAndSettle();
    expect(find.text('Hôm nay bạn đã uống 900 trên 2.000 ml.'), findsOneWidget);

    final figure = tester.getRect(find.byType(BodyFigure));
    final scale = figure.width / bodyArtSize.width;
    await tester.tapAt(figure.topLeft + const Offset(225, 78) * scale);
    await tester.pumpAndSettle();
    final fact = find.text('Dịch não tuỷ bao quanh, nâng đỡ và bảo vệ não.');
    expect(tester.getRect(fact).bottom, lessThanOrEqualTo(568));
  });

  testWidgets('still explains the body when today cannot be loaded',
      (tester) async {
    await tester.pumpWidget(
      bodyMapApp(load: () async => throw Exception('offline')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chưa tải được lượng nước hôm nay.'), findsOneWidget);
    await tapText(tester, 'Thận');
    await tester.pumpAndSettle();
    expect(find.text('79%'), findsOneWidget);
  });
}

import 'package:aquatrack_app/core/providers/weather_provider.dart';
import 'package:aquatrack_app/core/services/location_service.dart';
import 'package:aquatrack_app/core/services/weather_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test_helpers.dart';

class _FakeLocation implements LocationService {
  final bool answer;
  int dialogs = 0;

  _FakeLocation({required this.answer});

  @override
  Future<bool> requestPermission() async {
    dialogs++;
    return answer;
  }

  @override
  Future<LocationData?> getCurrentLocation() async => null;

  @override
  LocationData? getFallbackLocation() => null;

  @override
  bool hasPermission() => false;
}

void main() {
  testWidgets('every button on Home can be activated by a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildHomeHarness(
        summaryLoader: () async => buildSummary(),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();

    final buttons = tester.semantics
        .simulatedAccessibilityTraversal()
        .map((node) => node.getSemanticsData())
        .where((data) => data.flagsCollection.isButton)
        .toList();
    expect(buttons.map((b) => b.label), containsAll(['Coach', 'Thêm']));
    expect(
      [
        for (final b in buttons)
          if (!b.hasAction(SemanticsAction.tap)) b.label,
      ],
      isEmpty,
      reason: 'these are announced as buttons but cannot be pressed',
    );
    handle.dispose();
  });

  testWidgets('location is only asked for after tapping the temperature', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final location = _FakeLocation(answer: false);

    await tester.pumpWidget(
      buildHomeHarness(
        summaryLoader: () async => buildSummary(),
        disableAnimations: true,
        extraOverrides: [locationServiceProvider.overrideWithValue(location)],
      ),
    );
    await tester.pumpAndSettle();
    expect(location.dialogs, 0);

    await tester.tap(find.text('TP.HCM 28°C'));
    await tester.pumpAndSettle();
    expect(location.dialogs, 1);
    expect(find.textContaining('Bật quyền vị trí'), findsOneWidget);
    expect(find.text('Mở cài đặt'), findsOneWidget);

    // It must not stay on top of the next screen.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Mở cài đặt'), findsNothing);
  });

  testWidgets('allowed but not found, it says so instead of doing nothing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildHomeHarness(
        summaryLoader: () async => buildSummary(),
        disableAnimations: true,
        extraOverrides: [
          locationServiceProvider
              .overrideWithValue(_FakeLocation(answer: true)),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('TP.HCM 28°C'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chưa xác định được vị trí'), findsOneWidget);
  });

  testWidgets('the user\'s own place shows just the temperature', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final location = _FakeLocation(answer: true);

    await tester.pumpWidget(
      buildHomeHarness(
        summaryLoader: () async => buildSummary(),
        disableAnimations: true,
        weather: const WeatherState(
          condition: WeatherCondition.fresh,
          temperatureCelsius: 21,
          locationName: '',
          confidence: 0.95,
        ),
        extraOverrides: [locationServiceProvider.overrideWithValue(location)],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('21°C'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(location.dialogs, 0);
  });
}

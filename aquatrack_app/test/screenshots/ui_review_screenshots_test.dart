@Tags(<String>['screenshots'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aquatrack_app/core/services/insight_engine.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/home/providers/home_provider.dart';
import 'package:aquatrack_app/shared/models/daily_summary.dart';
import 'package:aquatrack_app/shared/widgets/bottom_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/home/home_test_helpers.dart';

Future<void> _loadRealFonts() async {
  Future<ByteData> loadFile(String path) async {
    final bytes = await File(path).readAsBytes();
    return ByteData.sublistView(bytes);
  }

  final beVietnam = FontLoader('BeVietnamPro')
    ..addFont(loadFile('assets/fonts/be_vietnam_pro/BeVietnamPro-Regular.ttf'))
    ..addFont(loadFile('assets/fonts/be_vietnam_pro/BeVietnamPro-Medium.ttf'))
    ..addFont(loadFile('assets/fonts/be_vietnam_pro/BeVietnamPro-SemiBold.ttf'))
    ..addFont(loadFile('assets/fonts/be_vietnam_pro/BeVietnamPro-Bold.ttf'));
  await beVietnam.load();

  final bricolage = FontLoader('BricolageGrotesque')
    ..addFont(
      loadFile('assets/fonts/bricolage_grotesque/BricolageGrotesque-Bold.ttf'),
    )
    ..addFont(
      loadFile(
        'assets/fonts/bricolage_grotesque/BricolageGrotesque-ExtraBold.ttf',
      ),
    );
  await bricolage.load();

  // Locate Flutter SDK MaterialIcons font for crisp real icons in review PNGs.
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ?? _findFlutterRootFromExecutable();
  if (flutterRoot != null) {
    final materialIconsFile = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (materialIconsFile.existsSync()) {
      final materialIcons = FontLoader('MaterialIcons')
        ..addFont(loadFile(materialIconsFile.path));
      await materialIcons.load();
    }
  }
}

String? _findFlutterRootFromExecutable() {
  // Dart executable inside Flutter SDK is at <flutter>/bin/cache/dart-sdk/bin/dart(.exe)
  final exe = File(Platform.resolvedExecutable).parent;
  var dir = exe;
  for (var i = 0; i < 6; i++) {
    final candidate = File(
      '${dir.path}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (candidate.existsSync()) return dir.path;
    dir = dir.parent;
  }
  return null;
}

Future<void> _capturePng(
  WidgetTester tester, {
  required GlobalKey boundaryKey,
  required String filename,
}) async {
  final outDir = Directory('build/ui-review');
  if (!outDir.existsSync()) {
    outDir.createSync(recursive: true);
  }
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2.0));
  final byteData = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  image!.dispose();
  final file = File('${outDir.path}/$filename');
  await tester.runAsync(
    () => file.writeAsBytes(byteData!.buffer.asUint8List()),
  );
}

void main() {
  setUpAll(() async {
    await _loadRealFonts();
  });

  Future<void> renderAndSave(
    WidgetTester tester, {
    required String filename,
    required Widget child,
    Size size = const Size(412, 915),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: child,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    await _capturePng(tester, boundaryKey: boundaryKey, filename: filename);
  }

  testWidgets('bottom nav standalone 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'bottom_nav_412x915.png',
      size: const Size(412, 160),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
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
  });

  testWidgets('home loading 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_loading_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () => Completer<DailySummary>().future,
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home error 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_error_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => throw Exception('offline'),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home 0% 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_0pct_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 0, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        logsValue: const AsyncValue.data(<TodayLogEntry>[]),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home 10% 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_10pct_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 235, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home 40% 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_40pct_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 940, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home 60% 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_60pct_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 1410, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home 95% 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_95pct_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 2230, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home 100% 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_100pct_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 2350, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home over 100% 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_over100pct_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 2850, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home hot 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_hot_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 1250, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        weather: const WeatherState(
          condition: WeatherCondition.fresh,
          temperatureCelsius: 36,
          locationName: 'TP.HCM',
          confidence: 0.95,
        ),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home night 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_night_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 1750, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        nowProvider: () => DateTime(2026, 5, 10, 23, 15),
        weather: const WeatherState(
          condition: WeatherCondition.fresh,
          temperatureCelsius: 24,
          locationName: 'TP.HCM',
          confidence: 0.9,
        ),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home long name 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_long_name_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async =>
            buildSummary(currentMl: 1250, goalMl: 2350, currentLevel: 45),
        levelState: buildLevelState(level: 45),
        userStats: buildUserStats(
          level: 45,
          levelName: 'Chuyên gia hydration siêu dài',
          goalMl: 2350,
        ),
        weather: const WeatherState(
          condition: WeatherCondition.fresh,
          temperatureCelsius: 30,
          locationName: 'Thành phố Hồ Chí Minh',
          confidence: 0.9,
        ),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home large goal 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_large_goal_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async =>
            buildSummary(currentMl: 12500, goalMl: 15000),
        userStats: buildUserStats(goalMl: 15000),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home failed quick log 412x915', (tester) async {
    final failedEntries = <TodayLogEntry>[
      TodayLogEntry(
        id: 'local_failed_1',
        liquidType: 'water',
        volumeMl: 250,
        loggedAt: DateTime(2026, 5, 10, 14, 05),
        syncStatus: IntakeSyncStatus.failed,
        syncError: 'Chưa lưu lên máy chủ',
      ),
      ...sampleTodayEntries(),
    ];

    await renderAndSave(
      tester,
      filename: 'home_failed_log_412x915.png',
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 1250, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        logsValue: AsyncValue.data(failedEntries),
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home 360x800 text scale 1.0', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_360x800.png',
      size: const Size(360, 800),
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 1250, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        textScale: 1.0,
        disableAnimations: true,
      ),
    );
  });

  testWidgets('home 320x568 text scale 1.3', (tester) async {
    await renderAndSave(
      tester,
      filename: 'home_320x568_scale13.png',
      size: const Size(320, 568),
      child: buildHomeHarness(
        summaryLoader: () async => buildSummary(currentMl: 1250, goalMl: 2350),
        userStats: buildUserStats(goalMl: 2350),
        textScale: 1.3,
        disableAnimations: true,
      ),
    );
  });
}

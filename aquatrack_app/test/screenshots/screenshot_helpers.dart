import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

bool _fontsLoaded = false;

/// Loads the bundled Be Vietnam Pro, Bricolage Grotesque, and Flutter SDK
/// MaterialIcons fonts so review PNGs render with real typography and icons.
Future<void> loadReviewFonts() async {
  if (_fontsLoaded) return;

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

  _fontsLoaded = true;
}

String? _findFlutterRootFromExecutable() {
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

/// Captures the widget attached to [boundaryKey] as a 2x PNG into
/// `build/ui-review/<filename>`.
Future<void> captureReviewPng(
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

/// Renders [child] at [size], verifies zero render exceptions, and saves a
/// review screenshot to `build/ui-review/<filename>`.
Future<void> renderAndSaveScreenshot(
  WidgetTester tester, {
  required String filename,
  required Widget child,
  Size size = const Size(412, 915),
  Future<void> Function(WidgetTester tester)? afterPump,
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

  if (afterPump != null) {
    await afterPump(tester);
    await tester.pump(const Duration(milliseconds: 50));
  }

  expect(tester.takeException(), isNull);
  await captureReviewPng(tester, boundaryKey: boundaryKey, filename: filename);
}

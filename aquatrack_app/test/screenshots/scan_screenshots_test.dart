@Tags(<String>['screenshots'])
library;

import 'dart:io';

import 'package:aquatrack_app/core/models/vision_result.dart';
import 'package:aquatrack_app/core/repositories/vision_repository.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/smart_scan/scan_camera.dart';
import 'package:aquatrack_app/features/smart_scan/screens/smart_scan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screenshot_helpers.dart';

/// Stands in for what the camera sees: a glass on a restaurant table.
class _PhotoSession implements ScanCameraSession {
  final ImageProvider photo;
  _PhotoSession(this.photo);

  @override
  bool isDisposed = false;

  @override
  Widget buildPreview() => Image(image: photo, fit: BoxFit.cover);

  @override
  Future<String> takePicturePath() async => 'photo.jpg';

  @override
  Future<void> dispose() async => isDisposed = true;
}

class _PhotoCamera implements ScanCameraClient {
  final ImageProvider photo;
  _PhotoCamera(this.photo);

  @override
  Future<ScanCameraSession> openSession() async => _PhotoSession(photo);
}

class _Vision extends VisionRepository {
  final VisionResult? answer;
  _Vision(this.answer);

  @override
  Future<VisionResult> estimateVolume(String imagePath) async =>
      answer ?? (throw Exception('nothing recognised'));
}

void main() {
  setUpAll(loadReviewFonts);

  Future<void> shoot(
    WidgetTester tester,
    String filename, {
    bool capture = false,
    VisionResult? answer,
  }) async {
    final photo = MemoryImage(
      File('test/screenshots/fixtures/restaurant_glass.jpg').readAsBytesSync(),
    );
    await renderAndSaveScreenshot(
      tester,
      filename: filename,
      child: ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.darkTheme,
          builder: (context, screen) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: screen!,
          ),
          home: SmartScanScreen(
            cameraClient: _PhotoCamera(photo),
            visionRepository: _Vision(answer),
            onOpenManualLog: () {},
          ),
        ),
      ),
      afterPump: (tester) async {
        final context = tester.element(find.byType(SmartScanScreen));
        await tester.runAsync(() => precacheImage(photo, context));
        await tester.pumpAndSettle();
        if (!capture) return;
        await tester.tap(find.bySemanticsLabel('Chụp ảnh đồ uống'));
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('scan: aiming at a glass', (tester) async {
    await shoot(tester, 'scan_aim_412x915.png');
  });

  testWidgets('scan: the answer', (tester) async {
    await shoot(
      tester,
      'scan_result_412x915.png',
      capture: true,
      answer: const VisionResult(
        containerLabel: 'Ly thuỷ tinh 300 ml',
        containerCapacityMl: 300,
        fillLevelPercent: 0.75,
        liquidType: 'water',
        confidence: 0.88,
        estimatedVolumeMl: 225,
      ),
    );
  });

  testWidgets('scan: nothing recognised', (tester) async {
    await shoot(tester, 'scan_failed_412x915.png', capture: true);
  });
}

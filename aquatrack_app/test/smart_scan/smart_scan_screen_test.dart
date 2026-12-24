import 'dart:async';

import 'package:aquatrack_app/core/models/vision_result.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/repositories/vision_repository.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/smart_scan/scan_camera.dart';
import 'package:aquatrack_app/features/smart_scan/screens/smart_scan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCameraSession implements ScanCameraSession {
  @override
  bool isDisposed = false;
  bool builtWhileDisposed = false;
  Future<String> Function()? onTakePicture;

  @override
  Widget buildPreview() {
    if (isDisposed) {
      builtWhileDisposed = true;
      throw StateError('CameraPreview built after dispose!');
    }
    return const ColoredBox(
      key: ValueKey('fake_camera_preview'),
      color: Colors.black,
    );
  }

  @override
  Future<String> takePicturePath() async {
    if (onTakePicture != null) return onTakePicture!();
    return '/tmp/fake_drink.jpg';
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
  }
}

class _FakeCameraClient implements ScanCameraClient {
  int openCalls = 0;
  final List<_FakeCameraSession> created = [];
  Future<ScanCameraSession> Function()? onOpen;

  @override
  Future<ScanCameraSession> openSession() async {
    openCalls++;
    if (onOpen != null) return onOpen!();
    final session = _FakeCameraSession();
    created.add(session);
    return session;
  }
}

class _FakeVisionRepository extends VisionRepository {
  Future<VisionResult> Function(String path)? onEstimate;

  @override
  Future<VisionResult> estimateVolume(String imagePath) async {
    if (onEstimate != null) return onEstimate!(imagePath);
    return const VisionResult(
      containerLabel: 'Ly nước 350 ml',
      containerCapacityMl: 350,
      fillLevelPercent: 0.94,
      liquidType: 'water',
      confidence: 0.88,
      estimatedVolumeMl: 330,
      scanId: 'scan_1',
    );
  }

  @override
  Future<void> submitValidation({
    required String scanId,
    int? correctedVolumeMl,
  }) async {}
}

void main() {
  Widget wrap(Widget child) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, w) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: w!,
        ),
        home: child,
      ),
    );
  }

  group('SmartScanScreen lifecycle & error handling', () {
    testWidgets(
        'inactive disposes camera without drawing disposed preview, and '
        'concurrent resumed events never initialize camera twice',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final openCompleter = Completer<ScanCameraSession>();
      final client = _FakeCameraClient();
      var callIdx = 0;
      client.onOpen = () {
        callIdx++;
        if (callIdx == 1) {
          final s = _FakeCameraSession();
          client.created.add(s);
          return Future.value(s);
        }
        return openCompleter.future;
      };

      await tester.pumpWidget(
        wrap(
          SmartScanScreen(
            cameraClient: client,
            visionRepository: _FakeVisionRepository(),
            onOpenManualLog: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(client.openCalls, 1);
      expect(find.byKey(const ValueKey('fake_camera_preview')), findsOneWidget);

      // App goes inactive -> session disposed and preview removed before dispose.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();

      expect(client.created.first.isDisposed, isTrue);
      expect(client.created.first.builtWhileDisposed, isFalse);
      expect(find.byKey(const ValueKey('fake_camera_preview')), findsNothing);
      expect(tester.takeException(), isNull);

      // Two rapid resumed callbacks while openSession is still in flight ->
      // MUST open only ONE new camera session (callIdx == 2, never 3).
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(client.openCalls, 2);

      final secondSession = _FakeCameraSession();
      client.created.add(secondSession);
      openCompleter.complete(secondSession);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('fake_camera_preview')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'camera permission refused explains why and offers Mở cài đặt + Nhập tay',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var settingsOpened = false;
      var manualOpened = false;
      final client = _FakeCameraClient()
        ..onOpen = () async => throw const CameraPermissionDeniedException();

      await tester.pumpWidget(
        wrap(
          SmartScanScreen(
            cameraClient: client,
            visionRepository: _FakeVisionRepository(),
            openAppSettings: () async {
              settingsOpened = true;
              return true;
            },
            onOpenManualLog: () => manualOpened = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cần quyền máy ảnh để quét đồ uống'), findsOneWidget);
      expect(find.text('Mở cài đặt'), findsOneWidget);
      expect(find.text('Nhập tay'), findsOneWidget);

      await tester.tap(find.text('Mở cài đặt'));
      expect(settingsOpened, isTrue);

      await tester.tap(find.text('Nhập tay'));
      expect(manualOpened, isTrue);
    });

    testWidgets(
        'failed photo capture tells the user and offers Chụp lại + Nhập tay',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final client = _FakeCameraClient()
        ..onOpen = () async {
          final s = _FakeCameraSession()
            ..onTakePicture = () async => throw Exception('Camera busy');
          return s;
        };

      await tester.pumpWidget(
        wrap(
          SmartScanScreen(
            cameraClient: client,
            visionRepository: _FakeVisionRepository(),
            onOpenManualLog: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.camera_alt_rounded));
      await tester.pumpAndSettle();

      expect(find.textContaining('Không chụp được ảnh'), findsOneWidget);
      expect(find.text('Chụp lại'), findsOneWidget);
      expect(find.text('Nhập tay'), findsOneWidget);
    });

    testWidgets('HTTP 429 daily limit shows daily message and Nhập tay',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final client = _FakeCameraClient();
      final repo = _FakeVisionRepository()
        ..onEstimate = (_) async {
          throw const ApiException('Daily limit reached', 429, null, 43200);
        };

      await tester.pumpWidget(
        wrap(
          SmartScanScreen(
            cameraClient: client,
            visionRepository: repo,
            onOpenManualLog: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.camera_alt_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Đã hết lượt quét hôm nay'), findsOneWidget);
      expect(
        find.text('Bạn đã dùng hết lượt hôm nay. Mai dùng tiếp nhé.'),
        findsOneWidget,
      );
      expect(find.text('Nhập tay'), findsOneWidget);
    });
  });

  group('camera permission and unread photos', () {
    const preview = ValueKey('fake_camera_preview');

    Future<void> open(
      WidgetTester tester,
      _FakeCameraClient client, {
      _FakeVisionRepository? repo,
    }) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        wrap(
          SmartScanScreen(
            cameraClient: client,
            visionRepository: repo ?? _FakeVisionRepository(),
            openAppSettings: () async => true,
            onOpenManualLog: () {},
          ),
        ),
      );
      await tester.pump();
    }

    void goTo(WidgetTester tester, AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);

    testWidgets('allowing the camera shows it, app back before it opens',
        (tester) async {
      final opening = Completer<ScanCameraSession>();
      final client = _FakeCameraClient()..onOpen = () => opening.future;
      await open(tester, client);

      // The system dialog takes the app out of front while the camera opens.
      goTo(tester, AppLifecycleState.inactive);
      goTo(tester, AppLifecycleState.resumed);
      await tester.pump();
      opening.complete(_FakeCameraSession());
      await tester.pumpAndSettle();

      expect(find.byKey(preview), findsOneWidget);
    });

    testWidgets('allowing the camera shows it, app back after it opens',
        (tester) async {
      final opening = Completer<ScanCameraSession>();
      final late = _FakeCameraSession();
      final client = _FakeCameraClient();
      client.onOpen = () => client.openCalls == 1
          ? opening.future
          : Future.value(_FakeCameraSession());
      await open(tester, client);

      goTo(tester, AppLifecycleState.inactive);
      opening.complete(late);
      await tester.pump();
      expect(late.isDisposed, isTrue, reason: 'no camera while in background');

      goTo(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byKey(preview), findsOneWidget);
    });

    testWidgets('refusing in the dialog explains it, and does not ask again',
        (tester) async {
      final opening = Completer<ScanCameraSession>();
      final client = _FakeCameraClient()..onOpen = () => opening.future;
      await open(tester, client);

      goTo(tester, AppLifecycleState.inactive);
      opening.completeError(const CameraPermissionDeniedException());
      await tester.pump();
      goTo(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Cần quyền máy ảnh để quét đồ uống'), findsOneWidget);
      expect(client.openCalls, 1);
    });

    testWidgets('allowing it in the settings opens the camera on return',
        (tester) async {
      final client = _FakeCameraClient();
      client.onOpen = () async {
        if (client.openCalls == 1) {
          throw const CameraPermissionDeniedException();
        }
        return _FakeCameraSession();
      };
      await open(tester, client);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mở cài đặt'));
      goTo(tester, AppLifecycleState.inactive);
      goTo(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.byKey(preview), findsOneWidget);
    });

    testWidgets('the screen can be left while the camera opens',
        (tester) async {
      final client = _FakeCameraClient()
        ..onOpen = () => Completer<ScanCameraSession>().future;
      await open(tester, client);

      expect(find.bySemanticsLabel('Đóng màn hình quét'), findsOneWidget);
    });

    testWidgets('a photo the server could not read never becomes an amount',
        (tester) async {
      // What the server sends when the scan itself failed.
      final repo = _FakeVisionRepository()
        ..onEstimate = (_) async => const VisionResult(
              containerLabel: 'Không nhận diện được',
              containerCapacityMl: 300,
              fillLevelPercent: 0.75,
              liquidType: 'water',
              confidence: 0,
              estimatedVolumeMl: 225,
            );
      await open(tester, _FakeCameraClient(), repo: repo);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.camera_alt_rounded));
      await tester.pumpAndSettle();

      expect(find.textContaining('225'), findsNothing);
      expect(find.text('Chụp lại'), findsOneWidget);
      expect(find.text('Nhập tay'), findsOneWidget);
    });
  });
}

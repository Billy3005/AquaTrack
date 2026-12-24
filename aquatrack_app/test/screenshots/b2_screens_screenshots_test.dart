@Tags(<String>['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:aquatrack_app/core/models/vision_result.dart';
import 'package:aquatrack_app/core/repositories/coach_repository.dart';
import 'package:aquatrack_app/core/storage/intake_outbox.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/coach/coach_screen_redesign.dart';
import 'package:aquatrack_app/features/coach/models/chat_message.dart';
import 'package:aquatrack_app/features/coach/providers/coach_chat_provider.dart';
import 'package:aquatrack_app/features/home/providers/home_provider.dart';
import 'package:aquatrack_app/features/log_drink/providers/log_drink_provider.dart';
import 'package:aquatrack_app/features/log_drink/screens/log_drink_screen.dart';
import 'package:aquatrack_app/features/smart_scan/scan_camera.dart';
import 'package:aquatrack_app/features/smart_scan/screens/smart_scan_screen.dart';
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

class _FixedCoachNotifier extends CoachChatNotifier {
  _FixedCoachNotifier(ConversationState fixed)
      : super(
          coachRepository: CoachRepository(),
          isAuthenticated: true,
          autoLoad: false,
        ) {
    state = fixed;
  }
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
    double textScale = 1.0,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.darkTheme,
          builder: (context, w) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true,
            ),
            child: w!,
          ),
          home: RepaintBoundary(key: boundaryKey, child: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _capturePng(tester, boundaryKey: boundaryKey, filename: filename);
  }

  // ── Log drink screenshots ─────────────────────────────────────────────────
  testWidgets('log drink water 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'b2_log_drink_water_412x915.png',
      child: const LogDrinkScreen(),
    );
  });

  testWidgets('log drink juice 412x915', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(logDrinkNotifierProvider.notifier).selectDrinkType('juice');

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.darkTheme,
          builder: (context, w) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: w!,
          ),
          home: RepaintBoundary(
            key: boundaryKey,
            child: const LogDrinkScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _capturePng(
      tester,
      boundaryKey: boundaryKey,
      filename: 'b2_log_drink_juice_412x915.png',
    );
  });

  testWidgets('log drink 320x640 text scale 1.3', (tester) async {
    await renderAndSave(
      tester,
      filename: 'b2_log_drink_320x640_scale13.png',
      size: const Size(320, 640),
      textScale: 1.3,
      child: const LogDrinkScreen(),
    );
  });

  // ── Smart Scan screenshots ────────────────────────────────────────────────
  testWidgets('smart scan permission refused 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'b2_scan_permission_refused_412x915.png',
      child: SmartScanScreen(
        initialCameraStatus: ScanCameraStatus.permissionDenied,
        onOpenManualLog: () {},
      ),
    );
  });

  testWidgets('smart scan sure result 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'b2_scan_sure_result_412x915.png',
      child: SmartScanScreen(
        initialCameraStatus: ScanCameraStatus.ready,
        initialResult: const VisionResult(
          containerLabel: 'Ly thuỷ tinh 350 ml',
          containerCapacityMl: 350,
          fillLevelPercent: 0.94,
          liquidType: 'water',
          confidence: 0.88,
          estimatedVolumeMl: 330,
        ),
        onOpenManualLog: () {},
      ),
    );
  });

  testWidgets('smart scan unsure result 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'b2_scan_unsure_result_412x915.png',
      child: SmartScanScreen(
        initialCameraStatus: ScanCameraStatus.ready,
        initialResult: const VisionResult(
          containerLabel: 'Ly nước ép 300 ml',
          containerCapacityMl: 300,
          fillLevelPercent: 0.83,
          liquidType: 'juice',
          confidence: 0.45,
          estimatedVolumeMl: 250,
        ),
        onOpenManualLog: () {},
      ),
    );
  });

  testWidgets('smart scan daily limit reached 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'b2_scan_limit_reached_412x915.png',
      child: SmartScanScreen(
        initialCameraStatus: ScanCameraStatus.ready,
        initialDailyLimitReached: true,
        initialScanFailureMessage:
            'Bạn đã dùng hết lượt hôm nay. Mai dùng tiếp nhé.',
        onOpenManualLog: () {},
      ),
    );
  });

  // ── Coach screenshots ─────────────────────────────────────────────────────
  testWidgets('coach first open 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'b2_coach_first_open_412x915.png',
      overrides: [
        coachChatNotifierProvider.overrideWith(
          (ref) => _FixedCoachNotifier(
            ConversationState(lastUpdated: DateTime(2026, 5, 10, 14, 0)),
          ),
        ),
      ],
      child: const CoachScreenRedesign(),
    );
  });

  testWidgets('coach conversation 412x915', (tester) async {
    final t = DateTime(2026, 5, 10, 14, 0);
    await renderAndSave(
      tester,
      filename: 'b2_coach_conversation_412x915.png',
      overrides: [
        coachChatNotifierProvider.overrideWith(
          (ref) => _FixedCoachNotifier(
            ConversationState(
              sessionId: 'sess_preview',
              lastUpdated: t,
              messages: [
                ChatMessage.user(
                  id: 'u1',
                  content: 'Hôm nay mình uống ổn chưa?',
                  timestamp: t.subtract(const Duration(minutes: 4)),
                ),
                ChatMessage.ai(
                  id: 'a1',
                  content:
                      'Bạn đã uống 1.250 ml trên mục tiêu 2.350 ml. Buổi chiều chia thêm khoảng 3 đến 4 lần uống nhỏ là vừa đủ.',
                  timestamp: t.subtract(const Duration(minutes: 3)),
                  quickReplies: const [
                    QuickReply(
                      id: 'qr1',
                      text: 'Ghi 250 ml ngay',
                      action: 'log_water:250',
                    ),
                    QuickReply(
                      id: 'qr2',
                      text: 'Xem thống kê',
                      action: 'open_stats',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
      child: const CoachScreenRedesign(),
    );
  });

  testWidgets('coach failed message 412x915', (tester) async {
    final t = DateTime(2026, 5, 10, 14, 5);
    await renderAndSave(
      tester,
      filename: 'b2_coach_failed_message_412x915.png',
      overrides: [
        coachChatNotifierProvider.overrideWith(
          (ref) => _FixedCoachNotifier(
            ConversationState(
              sessionId: 'sess_fail',
              lastUpdated: t,
              messages: [
                ChatMessage.ai(
                  id: 'a0',
                  content: 'Hôm nay bạn đã uống 1.250 ml rồi.',
                  timestamp: t.subtract(const Duration(minutes: 2)),
                ),
                ChatMessage.user(
                  id: 'u_fail',
                  content: 'Tối nay mình nên uống thêm bao nhiêu nữa?',
                  timestamp: t,
                  sendFailed: true,
                  failureMessage:
                      'Không gửi được tin nhắn. Bạn thử gửi lại nhé.',
                ),
              ],
            ),
          ),
        ),
      ],
      child: const CoachScreenRedesign(),
    );
  });

  testWidgets('coach offline 412x915', (tester) async {
    await renderAndSave(
      tester,
      filename: 'b2_coach_offline_412x915.png',
      overrides: [
        coachChatNotifierProvider.overrideWith(
          (ref) => _FixedCoachNotifier(
            ConversationState(
              isOffline: true,
              loadError: 'Không tải được cuộc trò chuyện lúc này.',
              lastUpdated: DateTime(2026, 5, 10, 14, 10),
            ),
          ),
        ),
      ],
      child: const CoachScreenRedesign(),
    );
  });

  // ── Home with earlier-days ("hôm trước") notice line ──────────────────────
  testWidgets('home earlier days notice line 412x915', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final yesterday = DateTime(2026, 5, 9, 21, 30);
    final earlierItems = <OutboxDrinkItem>[
      OutboxDrinkItem(
        clientLogId: 'old-1',
        userId: 'user_1',
        volumeMl: 250,
        effectiveVolumeMl: 250,
        liquidType: 'water',
        source: 'quick_log',
        loggedAt: yesterday,
        localDateKey: '2026-05-09',
        createdAt: yesterday,
      ),
      OutboxDrinkItem(
        clientLogId: 'old-2',
        userId: 'user_1',
        volumeMl: 300,
        effectiveVolumeMl: 270,
        liquidType: 'juice',
        source: 'manual_log',
        loggedAt: yesterday.subtract(const Duration(hours: 2)),
        localDateKey: '2026-05-09',
        createdAt: yesterday.subtract(const Duration(hours: 2)),
        status: OutboxItemStatus.refused,
        errorMessage: 'Không thể lưu lần uống này.',
      ),
    ];

    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: buildHomeHarness(
          summaryLoader: () async =>
              buildSummary(currentMl: 1250, goalMl: 2350),
          disableAnimations: true,
          extraOverrides: [
            earlierDaysOutboxProvider.overrideWithValue(earlierItems),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _capturePng(
      tester,
      boundaryKey: boundaryKey,
      filename: 'b2_home_earlier_days_412x915.png',
    );
  });
}

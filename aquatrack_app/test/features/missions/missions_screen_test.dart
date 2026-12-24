import 'dart:async';

import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/missions/missions_screen_redesign.dart';
import 'package:aquatrack_app/features/missions/models/quest.dart';
import 'package:aquatrack_app/features/missions/providers/quests_provider.dart';
import 'package:aquatrack_app/features/missions/widgets/chest_reward_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';

/// Fake [ApiClient] feeding real backend JSON shapes into [QuestsNotifier].
class _FakeQuestsApiClient implements ApiClient {
  Map<String, dynamic> Function()? onGetQuests;
  Future<ApiResponse<dynamic>> Function(String endpoint)? onPost;
  int postCalls = 0;

  _FakeQuestsApiClient({this.onGetQuests, this.onPost});

  @override
  Future<ApiResponse<T>> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    T Function(dynamic)? fromJson,
  }) async {
    final json = onGetQuests != null ? onGetQuests!() : buildRealQuestsJson();
    final data = fromJson != null ? fromJson(json) : json as T;
    return ApiResponse<T>(data: data, statusCode: 200, message: 'ok');
  }

  @override
  Future<ApiResponse<T>> post<T>(
    String endpoint, {
    dynamic data,
    T Function(dynamic)? fromJson,
  }) async {
    postCalls++;
    if (onPost != null) {
      final raw = await onPost!(endpoint);
      final parsed = fromJson != null && raw.data != null
          ? fromJson(raw.data)
          : raw.data as T?;
      return ApiResponse<T>(
        data: parsed,
        statusCode: raw.statusCode,
        message: raw.message,
      );
    }
    final payload = {'reward_coin': 10, 'reward_xp': 25};
    return ApiResponse<T>(
      data: fromJson != null ? fromJson(payload) : payload as T,
      statusCode: 200,
      message: 'ok',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubQuestsNotifier extends QuestsNotifier {
  int loadCalls = 0;
  int claimCalls = 0;
  Future<ClaimOutcome> Function(String questId)? onClaim;

  _StubQuestsNotifier(QuestsState initial) : super(null, initial);

  @override
  Future<void> load() async {
    loadCalls++;
  }

  @override
  Future<ClaimOutcome> claim(String questId) async {
    if (state.claimingId != null) {
      return const ClaimOutcome.skippedInFlight();
    }
    claimCalls++;
    state = state.copyWith(claimingId: questId, clearError: true);
    try {
      final outcome = onClaim != null
          ? await onClaim!(questId)
          : const ClaimOutcome.claimed(
              ClaimResult(rewardCoin: 10, rewardXp: 25),
            );
      state = state.copyWith(clearClaiming: true);
      return outcome;
    } catch (e) {
      state =
          state.copyWith(clearClaiming: true, error: 'Chưa thể nhận thưởng');
      return const ClaimOutcome.failed('Chưa thể nhận thưởng');
    }
  }
}

/// Real JSON shape emitted by `GET /quests/` (`quest_service.py`).
Map<String, dynamic> buildRealQuestsJson({
  int coins = 1240,
  int streak = 12,
  bool weeklyChestDone = false,
  bool weeklyChestClaimed = false,
  bool allDailyAtZero = false,
  List<Map<String, dynamic>>? dailyOverride,
  List<Map<String, dynamic>>? weeklyOverride,
}) {
  return {
    'daily': dailyOverride ??
        [
          {
            'id': 'breakthrough_hydration',
            'period': 'daily',
            'name': 'Bứt Phá Hydration',
            'description': 'Uống đủ 80% lượng nước mục tiêu hôm nay',
            'unit': 'ml',
            'progress': allDailyAtZero ? 0 : 1880,
            'target': 1880,
            'reward_xp': 25,
            'reward_coin': 10,
            'is_bonus': false,
            'is_chest': false,
            'done': !allDailyAtZero,
            'claimed': false,
          },
          {
            'id': 'smart_scan',
            'period': 'daily',
            'name': 'Quét Thông Minh',
            'description': 'Dùng AI Smart Scan để nhận diện lượng nước 4 lần',
            'unit': 'lần',
            'progress': allDailyAtZero ? 0 : 2,
            'target': 4,
            'reward_xp': 30,
            'reward_coin': 15,
            'is_bonus': false,
            'is_chest': false,
            'done': false,
            'claimed': false,
          },
          {
            'id': 'friend_reminder',
            'period': 'daily',
            'name': 'Hội Bạn Cùng Uống',
            'description': 'Nhắc nhở cho bạn bè uống nước 2 lần',
            'unit': 'lần',
            'progress': 0,
            'target': 2,
            'reward_xp': 10,
            'reward_coin': 5,
            'is_bonus': false,
            'is_chest': false,
            'done': false,
            'claimed': false,
          },
          {
            'id': 'ai_companion',
            'period': 'daily',
            'name': 'AI Đồng Hành',
            'description': 'Chat với AI Coach ít nhất 1 lần trong ngày',
            'unit': 'lần',
            'progress': allDailyAtZero ? 0 : 1,
            'target': 1,
            'reward_xp': 15,
            'reward_coin': 5,
            'is_bonus': false,
            'is_chest': false,
            'done': !allDailyAtZero,
            'claimed': !allDailyAtZero,
          },
          {
            'id': 'daily_bonus',
            'period': 'daily',
            'name': 'Hoàn thành hằng ngày',
            'description': 'Hoàn thành tất cả nhiệm vụ ngày',
            'unit': '',
            'progress': allDailyAtZero ? 0 : 2,
            'target': 4,
            'reward_xp': 20,
            'reward_coin': 15,
            'is_bonus': true,
            'is_chest': false,
            'done': false,
            'claimed': false,
          },
        ],
    'weekly': weeklyOverride ??
        [
          {
            'id': 'persistence_week',
            'period': 'weekly',
            'name': 'Tuần Lễ Kiên Trì',
            'description': 'Chuỗi 7 ngày liên tiếp',
            'unit': 'ngày',
            'progress': 7,
            'target': 7,
            'reward_xp': 100,
            'reward_coin': 40,
            'is_bonus': false,
            'is_chest': false,
            'done': true,
            'claimed': false,
          },
          {
            'id': 'hydration_warrior',
            'period': 'weekly',
            'name': 'Chiến Binh Hydration',
            'description': 'Đạt mục tiêu uống nước hàng ngày trong 5 ngày',
            'unit': 'ngày',
            'progress': 3,
            'target': 5,
            'reward_xp': 75,
            'reward_coin': 30,
            'is_bonus': false,
            'is_chest': false,
            'done': false,
            'claimed': false,
          },
          // Backend always sends reward_coin: 0 for weekly_bonus!
          {
            'id': 'weekly_bonus',
            'period': 'weekly',
            'name': 'Rương May Mắn',
            'description': 'Hoàn thành tất cả nhiệm vụ tuần',
            'unit': '',
            'progress': weeklyChestDone || weeklyChestClaimed ? 4 : 2,
            'target': 4,
            'reward_xp': 0,
            'reward_coin': 0,
            'is_bonus': true,
            'is_chest': true,
            'done': weeklyChestDone || weeklyChestClaimed,
            'claimed': weeklyChestClaimed,
          },
        ],
    'coins': coins,
    'total_xp': 1450,
    'current_level': 7,
    'current_streak': streak,
    'week_strip': [
      {
        'day_label': 'T2',
        'date_iso': '2026-05-04',
        'status': 'done',
        'progress_pct': 100,
      },
      // Backend marks a missed past day with status "future" + progress_pct: 0
      {
        'day_label': 'T3',
        'date_iso': '2026-05-05',
        'status': 'future',
        'progress_pct': 0,
      },
      {
        'day_label': 'T4',
        'date_iso': '2026-05-06',
        'status': 'partial',
        'progress_pct': 70,
      },
      {
        'day_label': 'T5',
        'date_iso': '2026-05-07',
        'status': 'done',
        'progress_pct': 100,
      },
      {
        'day_label': 'T6',
        'date_iso': '2026-05-08',
        'status': 'today',
        'progress_pct': 60,
      },
      {
        'day_label': 'T7',
        'date_iso': '2026-05-09',
        'status': 'future',
        'progress_pct': null,
      },
      {
        'day_label': 'CN',
        'date_iso': '2026-05-10',
        'status': 'future',
        'progress_pct': null,
      },
    ],
    'daily_reset_at': '2026-05-09T00:00:00',
    'weekly_reset_at': '2026-05-11T00:00:00',
  };
}

QuestsData buildSampleQuestsData({
  int coins = 1240,
  int streak = 12,
  bool weeklyChestDone = false,
  bool weeklyChestClaimed = false,
  bool allDailyAtZero = false,
  List<Quest>? daily,
  List<Quest>? weekly,
}) {
  final parsed = QuestsData.fromJson(
    buildRealQuestsJson(
      coins: coins,
      streak: streak,
      weeklyChestDone: weeklyChestDone,
      weeklyChestClaimed: weeklyChestClaimed,
      allDailyAtZero: allDailyAtZero,
    ),
  );
  return QuestsData(
    daily: daily ?? parsed.daily,
    weekly: weekly ?? parsed.weekly,
    coins: parsed.coins,
    totalXp: parsed.totalXp,
    currentLevel: parsed.currentLevel,
    currentStreak: parsed.currentStreak,
    weekStrip: parsed.weekStrip,
    dailyResetAt: parsed.dailyResetAt,
    weeklyResetAt: parsed.weeklyResetAt,
  );
}

Widget _buildMissionsHarness({
  required QuestsNotifier notifier,
  double textScale = 1.0,
  bool disableAnimations = true,
  DateTime? now,
}) {
  return ProviderScope(
    overrides: [
      questsProvider.overrideWith((ref) => notifier),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        );
      },
      home: MissionsScreenRedesign(
        nowProvider: () => now ?? DateTime(2026, 5, 8, 14, 30),
      ),
    ),
  );
}

void main() {
  testWidgets(
      'responsive matrix across 4 sizes and 3 text scales (no overflow)',
      (tester) async {
    await expectResponsiveMatrix(
      tester,
      builder: (scale) => _buildMissionsHarness(
        notifier: _StubQuestsNotifier(
          QuestsState(data: buildSampleQuestsData()),
        ),
        textScale: scale,
      ),
      verify: (tester, size, scale) async {
        expect(find.text('Nhiệm vụ'), findsOneWidget);
        expect(find.text('Tiến độ hôm nay'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Nhận 10 xu, 25 XP'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Nhận 10 xu, 25 XP'), findsOneWidget);
      },
    );
  });

  testWidgets(
      'real JSON through QuestsNotifier: weekly chest (50-150 xu, never 0), missed day semantics, and summary rules',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 1. Real QuestsNotifier + QuestsData.fromJson with weekly_bonus reward_coin: 0
    final api = _FakeQuestsApiClient(
      onGetQuests: () => buildRealQuestsJson(),
    );
    final realNotifier = QuestsNotifier(api);
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('real_json_weekly'),
        child: _buildMissionsHarness(notifier: realNotifier),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tuần này (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Rương tuần'), findsOneWidget);
    expect(
      find.text('Còn 2 nhiệm vụ nữa để mở rương 50 đến 150 xu.'),
      findsOneWidget,
    );
    expect(find.textContaining(RegExp(r'(?<!\d)0 xu')), findsNothing);

    // Verify missed past day (T3, date_iso 2026-05-05 before today 2026-05-08)
    // has spoken label "đã lỡ" even though backend sent status: "future".
    final semanticsHandle = tester.ensureSemantics();
    try {
      await tester.pump();
      expect(find.bySemanticsLabel('T3, đã lỡ'), findsOneWidget);
      expect(find.bySemanticsLabel('T7, chưa tới'), findsOneWidget);
    } finally {
      semanticsHandle.dispose();
    }

    // 2. Ready weekly chest shows "Mở rương" (not "Mở rương, 0 xu")
    final readyNotifier = QuestsNotifier(
      _FakeQuestsApiClient(
        onGetQuests: () => buildRealQuestsJson(weeklyChestDone: true),
      ),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('real_json_chest_ready'),
        child: _buildMissionsHarness(notifier: readyNotifier),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tuần này (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Mở rương'), findsOneWidget);
    expect(find.textContaining(RegExp(r'(?<!\d)0 xu')), findsNothing);

    // 3. Claimed weekly chest says "Đã mở rương tuần này." (never 0 xu)
    final claimedNotifier = QuestsNotifier(
      _FakeQuestsApiClient(
        onGetQuests: () => buildRealQuestsJson(weeklyChestClaimed: true),
      ),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('real_json_chest_claimed'),
        child: _buildMissionsHarness(notifier: claimedNotifier),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tuần này (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Đã mở rương tuần này.'), findsOneWidget);
    expect(find.textContaining(RegExp(r'(?<!\d)0 xu')), findsNothing);

    // 4. All quests at 0 -> says what to do first, NOT "gần xong nhất",
    //    and excludes daily_bonus.
    final zeroNotifier = QuestsNotifier(
      _FakeQuestsApiClient(
        onGetQuests: () => buildRealQuestsJson(allDailyAtZero: true),
      ),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('real_json_zero'),
        child: _buildMissionsHarness(notifier: zeroNotifier),
      ),
    );
    await tester.pumpAndSettle();
    expect(
        find.text('Bắt đầu hôm nay với: Bứt Phá Hydration.'), findsOneWidget);
    expect(find.textContaining('Gần xong nhất'), findsNothing);
    expect(find.textContaining('Hoàn thành hằng ngày, còn'), findsNothing);
  });

  testWidgets('loading, empty, and error with retry states render cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Loading state
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('loading'),
        child: _buildMissionsHarness(
          notifier: _StubQuestsNotifier(const QuestsState(isLoading: true)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.text('Không tải được nhiệm vụ'), findsNothing);

    // Error state + retry
    final errorNotifier = _StubQuestsNotifier(
      const QuestsState(error: 'Mất kết nối máy chủ'),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('error'),
        child: _buildMissionsHarness(notifier: errorNotifier),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Không tải được nhiệm vụ'), findsOneWidget);
    expect(find.text('Mất kết nối máy chủ'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(errorNotifier.loadCalls, 1);

    // Empty state
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('empty'),
        child: _buildMissionsHarness(
          notifier: _StubQuestsNotifier(
            QuestsState(
              data: buildSampleQuestsData(daily: const [], weekly: const []),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Chưa có nhiệm vụ hôm nay'), findsOneWidget);
  });

  testWidgets(
      'rapid double tap on claim sends once, shows one success, and zero error',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final completer = Completer<ApiResponse<dynamic>>();
    final api = _FakeQuestsApiClient(
      onGetQuests: () => buildRealQuestsJson(),
      onPost: (_) => completer.future,
    );
    final notifier = QuestsNotifier(api);

    await tester.pumpWidget(_buildMissionsHarness(notifier: notifier));
    await tester.pumpAndSettle();

    final claimBtn = find.text('Nhận 10 xu, 25 XP');
    expect(claimBtn, findsOneWidget);

    await tester.tap(claimBtn);
    await tester.pump();
    await tester.tap(claimBtn, warnIfMissed: false);
    await tester.pump();

    expect(api.postCalls, 1);
    expect(find.textContaining('Chưa thể nhận thưởng'), findsNothing);

    completer.complete(
      const ApiResponse<dynamic>(
        data: {'reward_coin': 10, 'reward_xp': 25},
        statusCode: 200,
        message: 'ok',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Đã nhận 10 xu và 25 XP.'), findsOneWidget);
    expect(find.textContaining('Chưa thể nhận thưởng'), findsNothing);
  });

  testWidgets('long Vietnamese quest names and large numbers format cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final longData = buildSampleQuestsData(
      coins: 125400,
      streak: 365,
      daily: const [
        Quest(
          id: 'long_1',
          period: 'daily',
          name:
              'Duy trì thói quen uống đủ lượng nước tiêu chuẩn mỗi buổi sáng và chiều liên tục',
          description:
              'Ghi nhận từng ngụm nước nhỏ xuyên suốt ngày làm việc dài để giữ cơ thể ổn định',
          unit: 'ml',
          progress: 99500,
          target: 100000,
          rewardXp: 12500,
          rewardCoin: 25000,
          isBonus: false,
          isChest: false,
          done: true,
          claimed: false,
        ),
      ],
    );

    await tester.pumpWidget(
      _buildMissionsHarness(
        notifier: _StubQuestsNotifier(QuestsState(data: longData)),
        textScale: 1.3,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.text('125,4K xu'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Nhận 25.000 xu, 12.500 XP'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Nhận 25.000 xu, 12.500 XP'), findsOneWidget);
  });

  testWidgets('reduced motion schedules zero repeating animations',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('rm_loading'),
        child: _buildMissionsHarness(
          notifier: _StubQuestsNotifier(const QuestsState(isLoading: true)),
          disableAnimations: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('rm_full'),
        child: _buildMissionsHarness(
          notifier: _StubQuestsNotifier(
            QuestsState(data: buildSampleQuestsData()),
          ),
          disableAnimations: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showChestReward(context, coins: 120),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('+120 xu'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
  });
}

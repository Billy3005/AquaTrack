import 'dart:async';

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/missions/missions_screen_redesign.dart';
import 'package:aquatrack_app/features/missions/models/quest.dart';
import 'package:aquatrack_app/features/missions/providers/quests_provider.dart';
import 'package:aquatrack_app/features/missions/widgets/chest_reward_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';

class _StubQuestsNotifier extends QuestsNotifier {
  int loadCalls = 0;
  int claimCalls = 0;
  final List<String> claimedIds = <String>[];
  Future<ClaimResult?> Function(String questId)? onClaim;

  _StubQuestsNotifier(QuestsState initial, {this.onClaim})
      : super(null, initial);

  @override
  Future<void> load() async {
    loadCalls++;
  }

  @override
  Future<ClaimResult?> claim(String questId) async {
    if (state.claimingId != null) return null;
    claimCalls++;
    claimedIds.add(questId);
    state = state.copyWith(claimingId: questId, clearError: true);
    try {
      final result = onClaim != null
          ? await onClaim!(questId)
          : const ClaimResult(rewardCoin: 20, rewardXp: 50);
      state = state.copyWith(clearClaiming: true);
      return result;
    } catch (e) {
      state = state.copyWith(clearClaiming: true, error: e.toString());
      return null;
    }
  }
}

QuestsData buildSampleQuestsData({
  int coins = 1240,
  int streak = 12,
  List<Quest>? daily,
  List<Quest>? weekly,
}) {
  final now = DateTime(2026, 5, 10, 14, 0);
  return QuestsData(
    daily: daily ??
        const [
          Quest(
            id: 'd1',
            period: 'daily',
            name: 'Uống ly nước đầu ngày',
            description: 'Ghi nhận ít nhất 1 lần uống nước trước 10 giờ sáng',
            unit: 'lần',
            progress: 1,
            target: 1,
            rewardXp: 30,
            rewardCoin: 20,
            isBonus: false,
            isChest: false,
            done: true,
            claimed: false,
          ),
          Quest(
            id: 'd2',
            period: 'daily',
            name: 'Đạt 80% mục tiêu hôm nay',
            description: 'Uống đều từng ngụm trong ngày',
            unit: 'ml',
            progress: 1600,
            target: 2000,
            rewardXp: 50,
            rewardCoin: 25,
            isBonus: false,
            isChest: false,
            done: false,
            claimed: false,
          ),
          Quest(
            id: 'd3',
            period: 'daily',
            name: 'Quét 1 đồ uống bằng Smart Scan',
            description: 'Chụp ly nước để đo nhanh thể tích',
            unit: 'lần',
            progress: 0,
            target: 1,
            rewardXp: 25,
            rewardCoin: 15,
            isBonus: false,
            isChest: false,
            done: false,
            claimed: false,
          ),
          Quest(
            id: 'd4',
            period: 'daily',
            name: 'Ghi nhận 3 lần uống nước',
            description: 'Chia nhỏ lượng nước thay vì uống dồn một lần',
            unit: 'lần',
            progress: 3,
            target: 3,
            rewardXp: 20,
            rewardCoin: 10,
            isBonus: false,
            isChest: false,
            done: true,
            claimed: true,
          ),
        ],
    weekly: weekly ??
        const [
          Quest(
            id: 'weekly_bonus',
            period: 'weekly',
            name: 'Rương thưởng tuần',
            description: 'Hoàn thành 5 nhiệm vụ tuần để mở rương',
            unit: 'nhiệm vụ',
            progress: 3,
            target: 5,
            rewardXp: 0,
            rewardCoin: 150,
            isBonus: true,
            isChest: true,
            done: false,
            claimed: false,
          ),
          Quest(
            id: 'w1',
            period: 'weekly',
            name: 'Đạt mục tiêu 5 ngày trong tuần',
            description: 'Giữ nhịp uống nước ổn định cả tuần',
            unit: 'ngày',
            progress: 5,
            target: 5,
            rewardXp: 120,
            rewardCoin: 60,
            isBonus: false,
            isChest: false,
            done: true,
            claimed: false,
          ),
          Quest(
            id: 'w2',
            period: 'weekly',
            name: 'Ghi nhận tổng cộng 12.000 ml',
            description: 'Tính tổng lượng nước hiệu quả trong tuần',
            unit: 'ml',
            progress: 8500,
            target: 12000,
            rewardXp: 100,
            rewardCoin: 50,
            isBonus: false,
            isChest: false,
            done: false,
            claimed: false,
          ),
        ],
    coins: coins,
    totalXp: 1450,
    currentLevel: 7,
    currentStreak: streak,
    weekStrip: const [
      WeekDayStatus(
        dayLabel: 'T2',
        dateIso: '2026-05-04',
        status: 'done',
        progressPct: 100,
      ),
      WeekDayStatus(
        dayLabel: 'T3',
        dateIso: '2026-05-05',
        status: 'done',
        progressPct: 100,
      ),
      WeekDayStatus(
        dayLabel: 'T4',
        dateIso: '2026-05-06',
        status: 'partial',
        progressPct: 70,
      ),
      WeekDayStatus(
        dayLabel: 'T5',
        dateIso: '2026-05-07',
        status: 'done',
        progressPct: 100,
      ),
      WeekDayStatus(
        dayLabel: 'T6',
        dateIso: '2026-05-08',
        status: 'today',
        progressPct: 60,
      ),
      WeekDayStatus(dayLabel: 'T7', dateIso: '2026-05-09', status: 'future'),
      WeekDayStatus(dayLabel: 'CN', dateIso: '2026-05-10', status: 'future'),
    ],
    dailyResetAt: now.add(const Duration(hours: 9, minutes: 30)),
    weeklyResetAt: now.add(const Duration(days: 2, hours: 9)),
  );
}

Widget _buildMissionsHarness({
  required _StubQuestsNotifier notifier,
  double textScale = 1.0,
  bool disableAnimations = true,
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
        nowProvider: () => DateTime(2026, 5, 10, 14, 0),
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
          find.text('Nhận 20 xu, 30 XP'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Nhận 20 xu, 30 XP'), findsOneWidget);
      },
    );
  });

  testWidgets(
      'loading, empty, error with retry, and weekly states render cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Loading state
    final loadingNotifier = _StubQuestsNotifier(
      const QuestsState(isLoading: true),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('loading'),
        child: _buildMissionsHarness(notifier: loadingNotifier),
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
    final emptyNotifier = _StubQuestsNotifier(
      QuestsState(
        data: buildSampleQuestsData(daily: const [], weekly: const []),
      ),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('empty'),
        child: _buildMissionsHarness(notifier: emptyNotifier),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Chưa có nhiệm vụ hôm nay'), findsOneWidget);

    // Full weekly tab shows weekly chest row and week strip
    final fullNotifier = _StubQuestsNotifier(
      QuestsState(data: buildSampleQuestsData()),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('full'),
        child: _buildMissionsHarness(notifier: fullNotifier),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Tuần này (1)'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Rương tuần'), findsOneWidget);
    expect(
      find.textContaining('Còn 2 nhiệm vụ nữa để mở rương 150 xu.'),
      findsOneWidget,
    );
    expect(find.text('T2'), findsOneWidget);
  });

  testWidgets('long Vietnamese quest names and large numbers do not overflow',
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
    await tester.scrollUntilVisible(
      find.text('Nhận 25.000 xu, 12.500 XP'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Nhận 25.000 xu, 12.500 XP'), findsOneWidget);
  });

  testWidgets('rapid double tap on claim calls provider exactly once',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final completer = Completer<ClaimResult?>();
    final notifier = _StubQuestsNotifier(
      QuestsState(data: buildSampleQuestsData()),
      onClaim: (_) => completer.future,
    );

    await tester.pumpWidget(_buildMissionsHarness(notifier: notifier));
    await tester.pump(const Duration(milliseconds: 50));

    final claimBtn = find.text('Nhận 20 xu, 30 XP');
    expect(claimBtn, findsOneWidget);

    await tester.tap(claimBtn);
    await tester.pump();
    await tester.tap(claimBtn, warnIfMissed: false);
    await tester.pump();

    expect(notifier.claimCalls, 1);

    completer.complete(const ClaimResult(rewardCoin: 20, rewardXp: 30));
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion schedules zero repeating animations',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Loading skeleton under reduced motion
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

    // Full screen under reduced motion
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

    // Chest reward overlay under reduced motion has no looping rays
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
                onPressed: () => showChestReward(context, coins: 150),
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
    expect(find.text('+150 xu'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
  });
}

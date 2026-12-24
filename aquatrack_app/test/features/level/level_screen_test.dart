import 'dart:async';

import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/providers/user_stats_provider.dart';
import 'package:aquatrack_app/core/repositories/level_repository.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/level/level_screen_redesign.dart';
import 'package:aquatrack_app/features/level/providers/level_data_provider.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:aquatrack_app/features/level/widgets/level_up_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';

/// Real backend JSON for `GET /levels/current`.
Map<String, dynamic> buildRealLevelCurrentJson({
  int currentLevel = 7,
  int currentXp = 420,
  int xpForNextLevel = 1050,
}) {
  return {
    'current_level': currentLevel,
    'current_xp': currentXp,
    'xp_for_next_level': xpForNextLevel,
    'xp_to_next_level': xpForNextLevel - currentXp,
    'level_progress_percentage':
        xpForNextLevel > 0 ? currentXp / xpForNextLevel * 100.0 : 0.0,
    'total_xp_earned': 4200,
  };
}

/// Real backend JSON for `GET /levels/achievements`.
List<Map<String, dynamic>> buildRealAchievementsJson() {
  return [
    {
      'id': 'streak_7',
      'title': 'Chuỗi 7 ngày liên tiếp',
      'description': 'Đạt mục tiêu uống nước 7 ngày liên tiếp.',
      'icon': '🔥',
      'type': 'streak',
      'rarity': 'rare',
      'current_value': 7,
      'required_value': 7,
      'progress_percentage': 100,
      'is_unlocked': true,
      'is_claimed': false,
      'xp_reward': 150,
      'unlock_avatar_id': null,
    },
    {
      'id': 'volume_50l',
      'title': 'Uống đủ 50 lít nước',
      'description': 'Tích lũy tổng cộng 50 lít nước đã ghi nhận.',
      'icon': '💧',
      'type': 'volume',
      'rarity': 'epic',
      'current_value': 34,
      'required_value': 50,
      'progress_percentage': 68,
      'is_unlocked': false,
      'is_claimed': false,
      'xp_reward': 200,
      'unlock_avatar_id': null,
    },
    {
      'id': 'first_day',
      'title': 'Khởi đầu ngày đầu tiên',
      'description': 'Ghi nhận ly nước đầu tiên trên Wafubi.',
      'icon': '⭐',
      'type': 'daily_goal',
      'rarity': 'common',
      'current_value': 1,
      'required_value': 1,
      'progress_percentage': 100,
      'is_unlocked': true,
      'is_claimed': true,
      'xp_reward': 50,
      'unlock_avatar_id': null,
    },
  ];
}

/// Real backend JSON for `POST /levels/achievements/{id}/claim`.
Map<String, dynamic> buildRealClaimAchievementJson({
  int xpReward = 150,
  int currentLevel = 7,
  int currentXp = 570,
  int xpForNextLevel = 1050,
  int coinsAwarded = 0,
}) {
  return {
    'message': 'Achievement claimed successfully!',
    'xp_reward': xpReward,
    'total_xp': 4350,
    'current_level': currentLevel,
    'unlock_avatar_id': null,
    'unlock_badge_id': null,
    'level_progress': {
      'current_level': currentLevel,
      'current_xp': currentXp,
      'xp_for_next_level': xpForNextLevel,
      'coins_awarded': coinsAwarded,
    },
  };
}

class _FakeLevelApiClient implements ApiClient {
  final Future<ApiResponse<dynamic>> Function(String endpoint) onGet;
  final Future<ApiResponse<dynamic>> Function(String endpoint)? onPost;

  _FakeLevelApiClient({required this.onGet, this.onPost});

  @override
  Future<ApiResponse<T>> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    T Function(dynamic)? fromJson,
  }) async {
    final res = await onGet(endpoint);
    final raw = res.data;
    final parsed = raw != null && fromJson != null ? fromJson(raw) : raw as T?;
    return ApiResponse<T>(
      data: parsed,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  @override
  Future<ApiResponse<T>> post<T>(
    String endpoint, {
    dynamic data,
    T Function(dynamic)? fromJson,
  }) async {
    final res = await onPost!(endpoint);
    final raw = res.data;
    final parsed = raw != null && fromJson != null ? fromJson(raw) : raw as T?;
    return ApiResponse<T>(
      data: parsed,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StaticLevelNotifier extends LevelNotifier {
  final LevelState initial;
  _StaticLevelNotifier(this.initial);

  @override
  Future<LevelState> build() async => initial;

  @override
  Future<void> syncFromServer({
    required int currentLevel,
    required int currentXp,
    required int nextLevelXp,
    int coinsAwarded = 0,
  }) async {
    state = AsyncData(
      initial.copyWith(
        currentLevel: currentLevel,
        currentXP: currentXp,
        nextLevelXP: nextLevelXp,
      ),
    );
  }
}

LevelData buildSampleLevelData({
  bool achievementsFailed = false,
  bool emptyAchievements = false,
}) {
  final info = LevelInfo.fromJson(buildRealLevelCurrentJson());
  final achievements = (achievementsFailed || emptyAchievements)
      ? const <AchievementProgress>[]
      : buildRealAchievementsJson().map(AchievementProgress.fromJson).toList();
  return buildLevelData(
    levelInfo: info,
    achievements: achievements,
    achievementsFailed: achievementsFailed,
  );
}

LevelState buildSampleLevelState() {
  return const LevelState(
    currentLevel: 7,
    currentXP: 420,
    nextLevelXP: 1050,
    achievements: [],
    avatars: [],
    selectedAvatarId: 'giot_nuoc',
    isLevelingUp: false,
    totalLogsCount: 40,
    currentStreak: 7,
    totalVolume: 52000,
    daysWithGoal: 12,
  );
}

Widget _wrapScreen({
  required List<Override> overrides,
  double textScale = 1.0,
  bool disableAnimations = true,
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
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
      home: const LevelScreenRedesign(),
    ),
  );
}

void main() {
  const sampleStats = UserStatsData(
    currentLevel: 7,
    totalXp: 4200,
    dailyGoalMl: 2350,
    coins: 980,
    currentStreak: 7,
    longestStreak: 14,
    totalVolumeMl: 52000,
    totalVolumeLiters: 52.0,
    totalLogsCount: 40,
    levelName: 'Người uống nước',
  );

  testWidgets(
      'feeds real backend JSON through real levelDataProvider + fromJson and renders all 3 achievement states',
      (tester) async {
    final fakeApi = _FakeLevelApiClient(
      onGet: (endpoint) async {
        if (endpoint == '/levels/current') {
          return ApiResponse(
            data: buildRealLevelCurrentJson(),
            statusCode: 200,
            message: 'OK',
          );
        }
        if (endpoint == '/levels/achievements') {
          return ApiResponse(
            data: buildRealAchievementsJson(),
            statusCode: 200,
            message: 'OK',
          );
        }
        throw const ApiException('Not found', 404);
      },
    );

    await tester.pumpWidget(
      _wrapScreen(
        overrides: [
          levelDataRepositoryProvider.overrideWithValue(
            LevelRepository(apiClient: fakeApi),
          ),
          levelNotifierProvider.overrideWith(
            () => _StaticLevelNotifier(buildSampleLevelState()),
          ),
          userStatsProvider.overrideWith((ref) async => sampleStats),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Level progress & next reward (real ADR 0008 coins = (8 - 1) * 10 = 70 xu)
    expect(find.text('Cấp độ'), findsOneWidget);
    expect(find.text('Còn 630 XP để lên cấp 8.'), findsOneWidget);
    expect(find.text('Nhận 70 xu khi lên cấp 8'), findsOneWidget);
    expect(find.text('Hình hài Dòng Chảy'), findsOneWidget);
    expect(find.text('Mở khóa khi đạt cấp 10.'), findsOneWidget);
    // No fake theme card or English labels
    expect(find.textContaining('THEME'), findsNothing);
    expect(find.textContaining('Streak'), findsNothing);

    // Ready-to-claim achievement state (icon + text + button)
    await tester.scrollUntilVisible(
      find.text('Nhận 150 XP'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sẵn sàng nhận'), findsOneWidget);
    expect(find.text('Nhận 150 XP'), findsOneWidget);

    // Locked achievement state (icon + text + progress)
    await tester.scrollUntilVisible(
      find.text('Uống đủ 50 lít nước'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Chưa mở khóa'), findsOneWidget);
    expect(find.text('Tiến độ 34 / 50, thưởng 200 XP'), findsOneWidget);

    // Claimed achievement state (icon + text)
    await tester.scrollUntilVisible(
      find.text('Khởi đầu ngày đầu tiên'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Đã nhận'), findsOneWidget);
    expect(find.text('Đã nhận 50 XP'), findsOneWidget);
  });

  testWidgets('double-tap on achievement claim calls API exactly once',
      (tester) async {
    var claimCalls = 0;
    final claimCompleter = Completer<ApiResponse<dynamic>>();

    final fakeApi = _FakeLevelApiClient(
      onGet: (endpoint) async {
        if (endpoint == '/levels/current') {
          return ApiResponse(
            data: buildRealLevelCurrentJson(),
            statusCode: 200,
            message: 'OK',
          );
        }
        return ApiResponse(
          data: buildRealAchievementsJson(),
          statusCode: 200,
          message: 'OK',
        );
      },
      onPost: (endpoint) {
        claimCalls++;
        return claimCompleter.future;
      },
    );

    await tester.pumpWidget(
      _wrapScreen(
        overrides: [
          levelDataRepositoryProvider.overrideWithValue(
            LevelRepository(apiClient: fakeApi),
          ),
          levelNotifierProvider.overrideWith(
            () => _StaticLevelNotifier(buildSampleLevelState()),
          ),
          userStatsProvider.overrideWith((ref) async => sampleStats),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Nhận 150 XP'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Nhận 150 XP'));
    await tester.pump();

    await tester.tap(find.text('Nhận 150 XP'));
    await tester.tap(find.text('Nhận 150 XP'));
    await tester.pump();

    expect(claimCalls, 1);

    claimCompleter.complete(
      ApiResponse(
        data: buildRealClaimAchievementJson(),
        statusCode: 200,
        message: 'OK',
      ),
    );
    await tester.pumpAndSettle();
    expect(claimCalls, 1);
  });

  testWidgets('error state hides raw ApiException and does not show 0 xu',
      (tester) async {
    final fakeApi = _FakeLevelApiClient(
      onGet: (_) async => throw const ApiException('Internal error', 500),
    );

    await tester.pumpWidget(
      _wrapScreen(
        overrides: [
          levelDataRepositoryProvider.overrideWithValue(
            LevelRepository(apiClient: fakeApi),
          ),
          levelNotifierProvider.overrideWith(
            () => _StaticLevelNotifier(buildSampleLevelState()),
          ),
          userStatsProvider.overrideWith(
            (ref) => Completer<UserStatsData>().future,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Không tải được cấp độ'), findsOneWidget);
    expect(find.textContaining('ApiException'), findsNothing);
    expect(find.text('0 xu'), findsNothing);
  });

  testWidgets('responsive 4x3 layout matrix passes with zero overflow',
      (tester) async {
    final sampleData = buildSampleLevelData();

    await expectResponsiveMatrix(
      tester,
      builder: (scale) => _wrapScreen(
        textScale: scale,
        overrides: [
          levelDataProvider.overrideWith((ref) async => sampleData),
          levelNotifierProvider.overrideWith(
            () => _StaticLevelNotifier(buildSampleLevelState()),
          ),
          userStatsProvider.overrideWith((ref) async => sampleStats),
        ],
      ),
    );
  });

  testWidgets('LevelUpOverlay respects reduced motion with zero active tickers',
      (tester) async {
    var closed = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(disableAnimations: true),
            child: child!,
          );
        },
        home: LevelUpOverlay(
          fromLevel: 7,
          toLevel: 8,
          currentXp: 120,
          xpForNextLevel: 1200,
          coinsAwarded: 70,
          rankName: 'Người uống nước đều đặn',
          onDone: () => closed = true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Chúc mừng lên cấp 8!'), findsOneWidget);
    expect(find.text('Thưởng lên cấp: +70 xu'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);

    await tester.tap(find.text('Tuyệt vời!'));
    await tester.pump();
    expect(closed, isTrue);
  });
}

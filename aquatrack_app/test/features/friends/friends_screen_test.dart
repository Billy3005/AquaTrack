import 'dart:async';

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/auth/domain/entities/user.dart';
import 'package:aquatrack_app/features/avatars/widgets/avatar_frame.dart';
import 'package:aquatrack_app/features/friends/friends_screen_redesign.dart';
import 'package:aquatrack_app/features/friends/models/friend_model.dart';
import 'package:aquatrack_app/features/friends/models/suggested_friend.dart';
import 'package:aquatrack_app/features/friends/providers/friends_provider.dart';
import 'package:aquatrack_app/features/friends/providers/notifications_provider.dart';
import 'package:aquatrack_app/features/friends/providers/suggestions_provider.dart';
import 'package:aquatrack_app/features/friends/services/social_service.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';
import '../../helpers/frames_stub.dart';

class _StubFriendsNotifier extends FriendsNotifier {
  final Future<FriendsState> Function() loader;
  int refreshCalls = 0;
  int acceptCalls = 0;
  int declineCalls = 0;
  Future<bool> Function(String requestId)? onAccept;

  _StubFriendsNotifier(this.loader, {this.onAccept});

  @override
  Future<FriendsState> build() => loader();

  @override
  Future<void> refresh() async {
    refreshCalls++;
    try {
      state = AsyncValue.data(await loader());
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  @override
  Future<bool> acceptFriendRequest(String requestId) async {
    acceptCalls++;
    if (onAccept != null) {
      return onAccept!(requestId);
    }
    return true;
  }

  @override
  Future<bool> declineFriendRequest(String requestId) async {
    declineCalls++;
    return true;
  }

  @override
  Future<bool> removeFriend(String friendId) async => true;

  @override
  Future<List<Friend>> searchFriends(String query) async => const [];

  @override
  Future<bool> sendFriendRequest(String userId, {String? message}) async =>
      true;
}

class _StubProfileNotifier extends ProfileNotifier {
  final ProfileState initial;

  _StubProfileNotifier(this.initial);

  @override
  ProfileState build() => initial;

  @override
  Future<void> refreshProfile() async {}
}

class _FakeSocialService implements SocialService {
  int reminderCalls = 0;
  final List<String> requestedIds = [];
  Future<bool> Function(String friendId)? onReminder;

  _FakeSocialService({this.onReminder});

  @override
  Future<bool> sendFriendRequest(String userId, String? message) async {
    requestedIds.add(userId);
    return true;
  }

  @override
  Future<bool> sendHydrationReminder(String friendId) async {
    reminderCalls++;
    if (onReminder != null) {
      return onReminder!(friendId);
    }
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

User buildSampleCurrentUser() => const User(
      id: 'me_1',
      email: 'minh@example.com',
      username: 'minh_nguyen',
      fullName: 'Nguyễn Minh',
      avatarId: 'giot_nuoc',
    );

FriendsState buildSampleFriendsState({
  List<Friend>? friends,
  List<FriendRequest>? pendingRequests,
  List<WeeklyLeaderboardEntry>? weeklyLeaderboard,
  List<InteractionEntry>? interactionLeaderboard,
  SocialStats? socialStats,
}) {
  final now = DateTime(2026, 5, 10, 14, 0);
  final defaultFriends = <Friend>[
    Friend(
      id: 'f1',
      username: 'linh_tran',
      displayName: 'Trần Ngọc Linh',
      avatarUrl: '/avatars/thuy_linh',
      frameId: 'coral',
      hydrationLevel: 0.35,
      dailyProgress: 0.35,
      currentStreak: 14,
      isOnline: false,
      status: FriendStatus.thirsty,
      lastActive: now.subtract(const Duration(minutes: 25)),
    ),
    Friend(
      id: 'f2',
      username: 'khoa_le',
      displayName: 'Lê Đăng Khoa',
      avatarUrl: '/avatars/dong_chay',
      frameId: 'bubbles',
      hydrationLevel: 0.85,
      dailyProgress: 0.85,
      currentStreak: 9,
      isOnline: true,
      status: FriendStatus.normal,
      lastActive: now,
    ),
    Friend(
      id: 'f3',
      username: 'ha_pham',
      displayName: 'Phạm Thu Hà',
      avatarUrl: '/avatars/thuy_ba',
      hydrationLevel: 0.60,
      dailyProgress: 0.60,
      currentStreak: 4,
      isOnline: false,
      status: FriendStatus.normal,
      lastActive: now.subtract(const Duration(hours: 2)),
    ),
  ];

  final defaultRequests = <FriendRequest>[
    FriendRequest(
      id: 'req_1',
      fromUserId: 'u_9',
      toUserId: 'me_1',
      fromUser: const Friend(
        id: 'u_9',
        username: 'quang_vo',
        displayName: 'Võ Nhật Quang',
        hydrationLevel: 0.5,
        dailyProgress: 0.5,
        currentStreak: 6,
        isOnline: true,
        status: FriendStatus.normal,
      ),
      status: FriendRequestStatus.pending,
      createdAt: now.subtract(const Duration(hours: 3)),
    ),
  ];

  const defaultLeaderboard = <WeeklyLeaderboardEntry>[
    WeeklyLeaderboardEntry(
      userId: 'f2',
      username: 'khoa_le',
      displayName: 'Lê Đăng Khoa',
      avatarUrl: '/avatars/dong_chay',
      frameId: 'bubbles',
      weeklyScore: 95,
      hydrationPercentage: 96,
      dailyGoalAchieved: 6,
      totalVolumeMl: 14200,
      rank: 1,
    ),
    WeeklyLeaderboardEntry(
      userId: 'me_1',
      username: 'minh_nguyen',
      displayName: 'Nguyễn Minh',
      avatarUrl: '/avatars/giot_nuoc',
      weeklyScore: 88,
      hydrationPercentage: 88,
      dailyGoalAchieved: 5,
      totalVolumeMl: 12850,
      rank: 2,
    ),
    WeeklyLeaderboardEntry(
      userId: 'f1',
      username: 'linh_tran',
      displayName: 'Trần Ngọc Linh',
      avatarUrl: '/avatars/thuy_linh',
      frameId: 'coral',
      weeklyScore: 76,
      hydrationPercentage: 74,
      dailyGoalAchieved: 4,
      totalVolumeMl: 10900,
      rank: 3,
    ),
  ];

  const defaultInteractions = <InteractionEntry>[
    InteractionEntry(
      userId: 'f1',
      username: 'linh_tran',
      displayName: 'Trần Ngọc Linh',
      interactionCount: 18,
      rank: 1,
    ),
    InteractionEntry(
      userId: 'f2',
      username: 'khoa_le',
      displayName: 'Lê Đăng Khoa',
      interactionCount: 12,
      rank: 2,
    ),
    InteractionEntry(
      userId: 'f3',
      username: 'ha_pham',
      displayName: 'Phạm Thu Hà',
      interactionCount: 7,
      rank: 3,
    ),
  ];

  return FriendsState(
    friends: friends ?? defaultFriends,
    pendingRequests: pendingRequests ?? defaultRequests,
    weeklyLeaderboard: weeklyLeaderboard ?? defaultLeaderboard,
    interactionLeaderboard: interactionLeaderboard ?? defaultInteractions,
    socialStats: socialStats ??
        const SocialStats(
          totalFriends: 3,
          onlineFriends: 1,
          thirstyFriends: 1,
          stressedFriends: 0,
          pendingRequests: 1,
          myRank: 2,
          myWeeklyScore: 88,
        ),
    updatedAt: now,
  );
}

List<SuggestedFriend> buildSampleSuggestions() => const [
      SuggestedFriend(
        id: 'sug_1',
        username: 'an_do',
        displayName: 'Đỗ Hoàng An',
        mutualFriends: 2,
      ),
    ];

Widget _buildFriendsHarness({
  required _StubFriendsNotifier friendsNotifier,
  _FakeSocialService? socialService,
  AsyncValue<List<SuggestedFriend>>? suggestions,
  int coins = 1240,
  bool profileLoaded = true,
  int unreadCount = 2,
  AvatarFrameStyle? myFrame,
  double textScale = 1.0,
  bool disableAnimations = true,
}) {
  final effectiveSuggestions = suggestions ??
      AsyncValue<List<SuggestedFriend>>.data(buildSampleSuggestions());
  return ProviderScope(
    overrides: [
      friendsNotifierProvider.overrideWith(() => friendsNotifier),
      framesOverride(worn: myFrame),
      profileNotifierProvider.overrideWith(
        () => _StubProfileNotifier(
          ProfileState(
            userName: 'minh_nguyen',
            fullName: 'Nguyễn Minh',
            selectedAvatar: 'water_drop',
            dailyGoalMl: 2350,
            coins: coins,
            isLoaded: profileLoaded,
          ),
        ),
      ),
      friendsCurrentUserProvider.overrideWithValue(buildSampleCurrentUser()),
      unreadNotificationsCountProvider.overrideWithValue(unreadCount),
      if (socialService != null)
        socialServiceProvider.overrideWithValue(socialService),
      friendSuggestionsProvider.overrideWith((ref) {
        return effectiveSuggestions.when(
          data: Future<List<SuggestedFriend>>.value,
          loading: () => Completer<List<SuggestedFriend>>().future,
          error: (e, st) => Future<List<SuggestedFriend>>.error(e, st),
        );
      }),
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
      home: FriendsScreenRedesign(
        nowProvider: () => DateTime(2026, 5, 10, 14, 0),
      ),
    ),
  );
}

void main() {
  testWidgets('a suggestion is invited by account id, not by name', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final social = _FakeSocialService();
    await tester.pumpWidget(
      _buildFriendsHarness(
        socialService: social,
        friendsNotifier: _StubFriendsNotifier(
          () async => buildSampleFriendsState(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kết bạn'));
    await tester.pumpAndSettle();
    expect(social.requestedIds, ['sug_1']);
  });

  testWidgets('everyone wears their own frame, mine as it is right now', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Map<String, dynamic> row(String id, int rank, String? frame) => {
          'user_id': id,
          'username': id,
          'display_name': id,
          'avatar_url': '/avatars/giot_nuoc',
          'frame_id': frame,
          'weekly_score': 90.0,
          'hydration_percentage': 90.0,
          'daily_goal_achieved': 3,
          'total_volume_ml': 9000,
          'rank': rank,
        };

    await tester.pumpWidget(
      _buildFriendsHarness(
        myFrame: AvatarFrameStyle.koi,
        friendsNotifier: _StubFriendsNotifier(
          () async => buildSampleFriendsState(
            friends: [
              buildSampleFriendsState().friends.first.copyWith(
                    frameId: 'coral',
                  ),
            ],
            pendingRequests: const [],
            interactionLeaderboard: const [],
            weeklyLeaderboard: [
              WeeklyLeaderboardEntry.fromJson(row('f1', 1, 'lotus')),
              // Loaded before the user changed frames.
              WeeklyLeaderboardEntry.fromJson(row('me_1', 2, 'ripple')),
              WeeklyLeaderboardEntry.fromJson(row('f2', 3, null)),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final frames = tester
        .widgetList<AvatarFrame>(find.byType(AvatarFrame))
        .map((frame) => frame.frame);
    expect(frames, [
      AvatarFrameStyle.lotus,
      AvatarFrameStyle.koi,
      AvatarFrameStyle.coral,
    ]);
  });

  testWidgets(
      'responsive matrix across 4 sizes and 3 text scales (no overflow)',
      (tester) async {
    await expectResponsiveMatrix(
      tester,
      builder: (scale) => _buildFriendsHarness(
        friendsNotifier: _StubFriendsNotifier(
          () async => buildSampleFriendsState(),
        ),
        textScale: scale,
      ),
      verify: (tester, size, scale) async {
        expect(find.text('Bạn bè'), findsOneWidget);
        expect(find.text('Thêm bạn'), findsOneWidget);
        expect(find.text('Mời bằng mã'), findsOneWidget);
        expect(find.text('Bảng xếp hạng tuần'), findsOneWidget);
      },
    );
  });

  testWidgets('loading, error with retry, empty invite, and section ordering',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Loading state + unloaded profile must NOT show "0 xu"
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('friends_loading'),
        child: _buildFriendsHarness(
          friendsNotifier: _StubFriendsNotifier(
            () => Completer<FriendsState>().future,
          ),
          coins: 0,
          profileLoaded: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.text('Bảng xếp hạng tuần'), findsNothing);
    expect(find.text('0 xu'), findsNothing);

    // Offline with no cache returns error state (FriendsState with error), not empty
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('friends_offline_error'),
        child: _buildFriendsHarness(
          friendsNotifier: _StubFriendsNotifier(
            () async => const FriendsState(
              error:
                  'Không tải được danh sách bạn bè. Kiểm tra kết nối mạng rồi thử lại.',
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Không tải được danh sách bạn bè'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);

    // Error state + retry
    final errorNotifier = _StubFriendsNotifier(
      () async => throw Exception('Mất kết nối'),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('friends_error'),
        child: _buildFriendsHarness(friendsNotifier: errorNotifier),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Không tải được danh sách bạn bè'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(errorNotifier.refreshCalls, 1);

    // Empty friends -> clear invitation, NO leaderboard, NO count on empty requests
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('friends_empty'),
        child: _buildFriendsHarness(
          friendsNotifier: _StubFriendsNotifier(
            () async => buildSampleFriendsState(
              friends: const [],
              pendingRequests: const [],
              weeklyLeaderboard: const [],
            ),
          ),
          suggestions: const AsyncValue.data(<SuggestedFriend>[]),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Cùng bạn bè giữ nhịp uống nước'), findsOneWidget);
    expect(find.text('Tìm và thêm bạn'), findsOneWidget);
    expect(find.text('Bảng xếp hạng tuần'), findsNothing);
    expect(find.text('Lời mời kết bạn'), findsOneWidget);
    expect(find.textContaining('Lời mời kết bạn (0)'), findsNothing);

    // Full state -> leaderboard with my row, friends, requests with count
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('friends_full'),
        child: _buildFriendsHarness(
          friendsNotifier: _StubFriendsNotifier(
            () async => buildSampleFriendsState(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Bảng xếp hạng tuần'), findsOneWidget);
    expect(find.text('Nguyễn Minh (Bạn)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Lời mời kết bạn (1)'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Lời mời kết bạn (1)'), findsOneWidget);
  });

  testWidgets('long Vietnamese names and large numbers do not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final longState = buildSampleFriendsState(
      friends: const [
        Friend(
          id: 'long_f1',
          username: 'nguyen_thi_hoang_minh_phuong_anh',
          displayName: 'Nguyễn Thị Hoàng Minh Phương Anh',
          hydrationLevel: 0.92,
          dailyProgress: 0.92,
          currentStreak: 365,
          isOnline: false,
          status: FriendStatus.thirsty,
        ),
      ],
      weeklyLeaderboard: const [
        WeeklyLeaderboardEntry(
          userId: 'me_1',
          username: 'minh_nguyen',
          displayName: 'Nguyễn Hoàng Minh Khôi Nguyên',
          weeklyScore: 999,
          hydrationPercentage: 120,
          dailyGoalAchieved: 7,
          totalVolumeMl: 125400,
          rank: 1,
        ),
      ],
    );

    await tester.pumpWidget(
      _buildFriendsHarness(
        friendsNotifier: _StubFriendsNotifier(() async => longState),
        coins: 250000,
        textScale: 1.3,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid double tap on nudge and accept calls provider once',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final nudgeCompleter = Completer<bool>();
    final social = _FakeSocialService(onReminder: (_) => nudgeCompleter.future);
    final acceptCompleter = Completer<bool>();
    final notifier = _StubFriendsNotifier(
      () async => buildSampleFriendsState(),
      onAccept: (_) => acceptCompleter.future,
    );

    await tester.pumpWidget(
      _buildFriendsHarness(
        friendsNotifier: notifier,
        socialService: social,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    // Double-tap nudge
    await tester.scrollUntilVisible(
      find.text('Nhắc uống nước').first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final nudgeBtn = find.text('Nhắc uống nước').first;
    await tester.ensureVisible(nudgeBtn);
    await tester.pump();
    await tester.tap(nudgeBtn);
    await tester.pump();
    await tester.tap(nudgeBtn, warnIfMissed: false);
    await tester.pump();
    expect(social.reminderCalls, 1);

    nudgeCompleter.complete(true);
    await tester.pump(const Duration(milliseconds: 100));

    // Double-tap accept friend request
    await tester.scrollUntilVisible(
      find.text('Chấp nhận'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    final acceptBtn = find.text('Chấp nhận');
    await tester.ensureVisible(acceptBtn);
    await tester.pump();
    await tester.tap(acceptBtn);
    await tester.pump();
    await tester.tap(acceptBtn, warnIfMissed: false);
    await tester.pump();
    expect(notifier.acceptCalls, 1);

    acceptCompleter.complete(true);
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('reduced motion schedules zero repeating animations',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('rm_friends_loading'),
        child: _buildFriendsHarness(
          friendsNotifier: _StubFriendsNotifier(
            () => Completer<FriendsState>().future,
          ),
          disableAnimations: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('rm_friends_full'),
        child: _buildFriendsHarness(
          friendsNotifier: _StubFriendsNotifier(
            () async => buildSampleFriendsState(),
          ),
          disableAnimations: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.transientCallbackCount, 0);
  });
}

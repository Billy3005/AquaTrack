@Tags(<String>['screenshots'])
library;

import 'dart:async';

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/avatars/widgets/avatar_frame.dart';
import 'package:aquatrack_app/features/friends/friends_screen_redesign.dart';
import 'package:aquatrack_app/features/friends/models/suggested_friend.dart';
import 'package:aquatrack_app/features/friends/providers/friends_provider.dart';
import 'package:aquatrack_app/features/friends/providers/notifications_provider.dart';
import 'package:aquatrack_app/features/friends/providers/suggestions_provider.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/friends/friends_screen_test.dart';
import 'screenshot_helpers.dart';
import '../helpers/frames_stub.dart';

class _ScreenshotFriendsNotifier extends FriendsNotifier {
  final Future<FriendsState> Function() loader;

  _ScreenshotFriendsNotifier(this.loader);

  @override
  Future<FriendsState> build() => loader();
}

class _ScreenshotProfileNotifier extends ProfileNotifier {
  final int coins;
  _ScreenshotProfileNotifier(this.coins);

  @override
  ProfileState build() => ProfileState(
        userName: 'minh_nguyen',
        fullName: 'Nguyễn Minh',
        selectedAvatar: 'water_drop',
        dailyGoalMl: 2350,
        coins: coins,
        isLoaded: true,
      );
}

Widget _wrap({
  required Future<FriendsState> Function() loader,
  AsyncValue<List<SuggestedFriend>>? suggestions,
  int coins = 1240,
  int unreadCount = 2,
  double textScale = 1.0,
}) {
  final effectiveSuggestions = suggestions ??
      AsyncValue<List<SuggestedFriend>>.data(buildSampleSuggestions());
  return ProviderScope(
    overrides: [
      friendsNotifierProvider.overrideWith(
        () => _ScreenshotFriendsNotifier(loader),
      ),
      framesOverride(worn: AvatarFrameStyle.koi),
      profileNotifierProvider.overrideWith(
        () => _ScreenshotProfileNotifier(coins),
      ),
      friendsCurrentUserProvider.overrideWithValue(buildSampleCurrentUser()),
      unreadNotificationsCountProvider.overrideWithValue(unreadCount),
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
            disableAnimations: true,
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
  setUpAll(() async {
    await loadReviewFonts();
  });

  testWidgets('friends loading 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'friends_loading_412x915.png',
      child: _wrap(loader: () => Completer<FriendsState>().future),
    );
  });

  testWidgets('friends error 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'friends_error_412x915.png',
      child: _wrap(
        loader: () async =>
            throw Exception('Không thể kết nối máy chủ. Thử lại sau.'),
      ),
    );
  });

  testWidgets('friends empty 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'friends_empty_412x915.png',
      child: _wrap(
        loader: () async => buildSampleFriendsState(
          friends: const [],
          pendingRequests: const [],
          weeklyLeaderboard: const [],
        ),
        suggestions: const AsyncValue.data(<SuggestedFriend>[]),
        unreadCount: 0,
      ),
    );
  });

  testWidgets('friends full 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'friends_full_412x915.png',
      child: _wrap(loader: () async => buildSampleFriendsState()),
    );
  });

  testWidgets('friends requests scrolled 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'friends_requests_412x915.png',
      child: _wrap(loader: () async => buildSampleFriendsState()),
      afterPump: (tester) async {
        await tester.scrollUntilVisible(
          find.text('Có thể bạn biết'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump(const Duration(milliseconds: 50));
      },
    );
  });

  testWidgets('friends 320x568 text scale 1.3', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'friends_320x568_scale13.png',
      size: const Size(320, 568),
      child: _wrap(
        loader: () async => buildSampleFriendsState(),
        textScale: 1.3,
      ),
    );
  });
}

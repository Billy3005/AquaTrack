@Tags(<String>['screenshots'])
library;

import 'dart:async';

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/avatars/widgets/avatar_frame.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:aquatrack_app/features/shop/providers/shop_providers.dart';
import 'package:aquatrack_app/features/shop/shop_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screenshot_helpers.dart';
import '../helpers/frames_stub.dart';

class _ScreenshotShopProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  _ScreenshotShopProfileNotifier(this.initial);

  @override
  ProfileState build() => initial;
}

Widget _wrap({
  required ProfileState profile,
  AsyncValue<StreakFreezeStatus> freezeStatus =
      const AsyncValue.data(StreakFreezeStatus(owned: false, price: 300)),
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      framesOverride(worn: AvatarFrameStyle.lotus),
      profileNotifierProvider.overrideWith(
        () => _ScreenshotShopProfileNotifier(profile),
      ),
      streakFreezeStatusProvider.overrideWith((ref) {
        return freezeStatus.when(
          data: Future<StreakFreezeStatus>.value,
          loading: () => Completer<StreakFreezeStatus>().future,
          error: (e, st) => Future<StreakFreezeStatus>.error(e, st),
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
      home: const ShopScreen(),
    ),
  );
}

void main() {
  setUpAll(() async {
    await loadReviewFonts();
  });

  testWidgets('shop loading 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'shop_loading_412x915.png',
      child: _wrap(
        profile: const ProfileState(
          userName: '',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 0,
          isLoaded: false,
        ),
      ),
    );
  });

  testWidgets('shop error 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'shop_error_412x915.png',
      child: _wrap(
        profile: const ProfileState(
          userName: '',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 0,
          isLoaded: false,
          loadFailed: true,
        ),
      ),
    );
  });

  testWidgets('shop freeze error 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'shop_freeze_error_412x915.png',
      child: _wrap(
        profile: const ProfileState(
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 450,
          isLoaded: true,
        ),
        freezeStatus: AsyncValue.error(Exception('offline'), StackTrace.empty),
      ),
    );
  });

  testWidgets('shop full 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'shop_full_412x915.png',
      child: _wrap(
        profile: const ProfileState(
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 450,
          currentLevel: 7,
          ownedAvatars: ['dong_chay'],
          isLoaded: true,
        ),
      ),
    );
  });

  testWidgets('shop short coins 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'shop_short_coins_412x915.png',
      child: _wrap(
        profile: const ProfileState(
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 120,
          currentLevel: 4,
          isLoaded: true,
        ),
      ),
    );
  });

  testWidgets('shop 320x568 text scale 1.3', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'shop_320x568_scale13.png',
      size: const Size(320, 568),
      child: _wrap(
        profile: const ProfileState(
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 450,
          currentLevel: 7,
          isLoaded: true,
        ),
        textScale: 1.3,
      ),
    );
  });
}

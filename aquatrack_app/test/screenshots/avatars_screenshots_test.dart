@Tags(<String>['screenshots'])
library;

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/avatars/widgets/avatar_frame.dart';
import 'package:aquatrack_app/features/avatars/avatar_collection_screen.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screenshot_helpers.dart';
import '../helpers/frames_stub.dart';

class _ScreenshotAvatarProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  _ScreenshotAvatarProfileNotifier(this.initial);

  @override
  ProfileState build() => initial;
}

Widget _wrap({
  required ProfileState profile,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      framesOverride(worn: AvatarFrameStyle.ice),
      profileNotifierProvider.overrideWith(
        () => _ScreenshotAvatarProfileNotifier(profile),
      ),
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
      home: const AvatarCollectionScreen(),
    ),
  );
}

void main() {
  setUpAll(() async {
    await loadReviewFonts();
  });

  testWidgets('avatars loading 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'avatars_loading_412x915.png',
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

  testWidgets('avatars error 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'avatars_error_412x915.png',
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

  testWidgets('avatars full 3-column 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'avatars_full_412x915.png',
      child: _wrap(
        profile: const ProfileState(
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 1240,
          currentLevel: 5,
          ownedAvatars: ['dong_chay'],
          isLoaded: true,
        ),
      ),
    );
  });

  testWidgets('avatars detail sheet 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'avatars_detail_sheet_412x915.png',
      child: _wrap(
        profile: const ProfileState(
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 1240,
          currentLevel: 5,
          ownedAvatars: ['dong_chay'],
          isLoaded: true,
        ),
      ),
      afterPump: (tester) async {
        await tester.tap(find.text('Sương Mai'));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('avatars 320x568 text scale 1.3', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'avatars_320x568_scale13.png',
      size: const Size(320, 568),
      child: _wrap(
        profile: const ProfileState(
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 1240,
          currentLevel: 5,
          ownedAvatars: ['dong_chay'],
          isLoaded: true,
        ),
        textScale: 1.3,
      ),
    );
  });
}

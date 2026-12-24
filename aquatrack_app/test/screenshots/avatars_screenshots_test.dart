@Tags(<String>['screenshots'])
library;

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/avatars/avatar_collection_screen.dart';
import 'package:aquatrack_app/features/avatars/data/avatar_catalog.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'screenshot_helpers.dart';

class _ScreenshotAvatarProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  _ScreenshotAvatarProfileNotifier(this.initial);

  @override
  ProfileState build() => initial;
}

Widget _wrap({
  required ProfileState profile,
  bool isLoading = false,
  String? errorMessage,
  List<AquaAvatarSpec>? catalogOverride,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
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
      home: AvatarCollectionScreen(
        isLoading: isLoading,
        errorMessage: errorMessage,
        catalogOverride: catalogOverride,
      ),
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
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 1240,
        ),
        isLoading: true,
      ),
    );
  });

  testWidgets('avatars error 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'avatars_error_412x915.png',
      child: _wrap(
        profile: const ProfileState(
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 1240,
        ),
        errorMessage: 'Không thể kết nối máy chủ. Kiểm tra mạng và thử lại.',
      ),
    );
  });

  testWidgets('avatars empty 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'avatars_empty_412x915.png',
      child: _wrap(
        profile: const ProfileState(
          userName: 'minh',
          selectedAvatar: 'giot_nuoc',
          dailyGoalMl: 2350,
          coins: 1240,
        ),
        catalogOverride: const [],
      ),
    );
  });

  testWidgets('avatars full 412x915', (tester) async {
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
        ),
        textScale: 1.3,
      ),
    );
  });
}

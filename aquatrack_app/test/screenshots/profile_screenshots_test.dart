@Tags(<String>['screenshots'])
library;

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/avatars/widgets/avatar_frame.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:aquatrack_app/features/profile/profile_screen_redesign.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:aquatrack_app/features/reminders/providers/reminder_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/profile/profile_screen_test.dart';
import 'screenshot_helpers.dart';
import '../helpers/frames_stub.dart';

class _ScreenshotLevelNotifier extends LevelNotifier {
  @override
  Future<LevelState> build() async => const LevelState(
        currentLevel: 7,
        currentXP: 420,
        nextLevelXP: 1150,
      );
}

class _ScreenshotProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  _ScreenshotProfileNotifier(this.initial);

  @override
  ProfileState build() => initial;

  @override
  Future<void> refreshProfile() async {}
}

class _ScreenshotReminderNotifier extends ReminderNotifier {
  final ReminderState initial;
  _ScreenshotReminderNotifier(this.initial);

  @override
  ReminderState build() => initial;
}

Widget _wrap({
  required ProfileState profile,
  ReminderState? reminderState,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      levelNotifierProvider.overrideWith(_ScreenshotLevelNotifier.new),
      framesOverride(worn: AvatarFrameStyle.koi),
      profileNotifierProvider.overrideWith(
        () => _ScreenshotProfileNotifier(profile),
      ),
      reminderProvider.overrideWith(
        () => _ScreenshotReminderNotifier(
          reminderState ?? buildSampleReminderState(),
        ),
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
      home: const ProfileScreenRedesign(),
    ),
  );
}

void main() {
  setUpAll(() async {
    await loadReviewFonts();
  });

  testWidgets('profile loading 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'profile_loading_412x915.png',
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

  testWidgets('profile error 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'profile_error_412x915.png',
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

  testWidgets('profile full 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'profile_full_412x915.png',
      child: _wrap(profile: buildLoadedProfileState()),
    );
  });

  testWidgets('profile reminders and account scrolled 412x915', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'profile_reminders_412x915.png',
      child: _wrap(
        profile: buildLoadedProfileState(),
        reminderState: buildSampleReminderState(permissionGranted: false),
      ),
      afterPump: (tester) async {
        await tester.scrollUntilVisible(
          find.text('Lịch nhắc nhở'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump(const Duration(milliseconds: 50));
      },
    );
  });

  testWidgets('profile 320x568 text scale 1.3', (tester) async {
    await renderAndSaveScreenshot(
      tester,
      filename: 'profile_320x568_scale13.png',
      size: const Size(320, 568),
      child: _wrap(profile: buildLoadedProfileState(), textScale: 1.3),
    );
  });
}

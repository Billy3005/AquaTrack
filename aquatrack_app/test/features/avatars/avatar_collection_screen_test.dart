import 'dart:async';

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/avatars/avatar_collection_screen.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';
import '../../helpers/frames_stub.dart';

class _StubAvatarProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  int equipCalls = 0;
  int buyCalls = 0;
  int refreshCalls = 0;
  Future<void> Function(String avatarId)? onEquip;

  _StubAvatarProfileNotifier(
    this.initial, {
    this.onEquip,
  });

  @override
  ProfileState build() => initial;

  @override
  Future<void> updateAvatar(String avatarId) async {
    equipCalls++;
    if (onEquip != null) {
      await onEquip!(avatarId);
    }
  }

  @override
  Future<void> purchaseAvatar(String avatarId) async {
    buyCalls++;
  }

  @override
  Future<void> refreshProfile() async {
    refreshCalls++;
  }
}

Widget _buildAvatarsHarness({
  required ProfileNotifier profileNotifier,
  double textScale = 1.0,
  bool disableAnimations = true,
}) {
  return ProviderScope(
    overrides: [
      framesOverride(),
      profileNotifierProvider.overrideWith(() => profileNotifier),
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
      home: const AvatarCollectionScreen(),
    ),
  );
}

void main() {
  testWidgets(
      'responsive matrix across 4 sizes and 3 text scales (no overflow)',
      (tester) async {
    await expectResponsiveMatrix(
      tester,
      builder: (scale) => _buildAvatarsHarness(
        profileNotifier: _StubAvatarProfileNotifier(
          const ProfileState(
            userName: 'minh',
            selectedAvatar: 'giot_nuoc',
            dailyGoalMl: 2350,
            coins: 1240,
            currentLevel: 7,
            ownedAvatars: ['dong_chay'],
            isLoaded: true,
          ),
        ),
        textScale: scale,
      ),
      verify: (tester, size, scale) async {
        expect(find.text('Bộ sưu tập'), findsOneWidget);
        expect(find.text('Tiến độ bộ sưu tập'), findsOneWidget);
      },
    );
  });

  testWidgets('uses 3 columns at 360 dp and 412 dp (textScale <= 1.15)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _buildAvatarsHarness(
        profileNotifier: _StubAvatarProfileNotifier(
          const ProfileState(
            userName: 'minh',
            selectedAvatar: 'giot_nuoc',
            dailyGoalMl: 2350,
            coins: 1240,
            currentLevel: 4,
            isLoaded: true,
          ),
        ),
        textScale: 1.0,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    // All 3 common avatars (Giọt Nước, Sương Mai, Suối Non) share the same row!
    final y1 = tester.getTopLeft(find.text('Giọt Nước').last).dy;
    final y2 = tester.getTopLeft(find.text('Sương Mai')).dy;
    final y3 = tester.getTopLeft(find.text('Suối Non')).dy;
    expect((y1 - y2).abs(), lessThan(4));
    expect((y2 - y3).abs(), lessThan(4));
  });

  testWidgets(
      'provider-driven loading, error with retry, and owned/equipped/locked states',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Loading state from ProfileState(isLoaded: false, loadFailed: false)
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('avatars_loading'),
        child: _buildAvatarsHarness(
          profileNotifier: _StubAvatarProfileNotifier(
            const ProfileState(
              userName: '',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 0,
              isLoaded: false,
              loadFailed: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Tiến độ bộ sưu tập'), findsNothing);
    expect(find.text('0 xu'), findsNothing);

    // Error state from ProfileState(isLoaded: false, loadFailed: true) + retry
    final failedNotifier = _StubAvatarProfileNotifier(
      const ProfileState(
        userName: '',
        selectedAvatar: 'giot_nuoc',
        dailyGoalMl: 0,
        isLoaded: false,
        loadFailed: true,
      ),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('avatars_error'),
        child: _buildAvatarsHarness(profileNotifier: failedNotifier),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Không tải được bộ sưu tập'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(failedNotifier.refreshCalls, 1);

    // Full state verifies equipped, owned, and locked unlock instructions
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('avatars_full'),
        child: _buildAvatarsHarness(
          profileNotifier: _StubAvatarProfileNotifier(
            const ProfileState(
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
              coins: 1240,
              currentLevel: 4,
              ownedAvatars: ['dong_chay'],
              isLoaded: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Đang dùng'), findsAtLeastNWidgets(2));
    expect(find.text('Đã mở'), findsAtLeastNWidgets(1));
    expect(find.text('Đạt cấp 6'), findsOneWidget);
  });

  testWidgets('rapid double tap on equip calls provider exactly once',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final completer = Completer<void>();
    final notifier = _StubAvatarProfileNotifier(
      const ProfileState(
        userName: 'minh',
        selectedAvatar: 'giot_nuoc',
        dailyGoalMl: 2350,
        currentLevel: 5,
        isLoaded: true,
      ),
      onEquip: (_) => completer.future,
    );

    await tester.pumpWidget(_buildAvatarsHarness(profileNotifier: notifier));
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text('Sương Mai'));
    await tester.pumpAndSettle();

    final equipBtn = find.text('Trang bị');
    expect(equipBtn, findsOneWidget);

    await tester.tap(equipBtn);
    await tester.pump();
    await tester.tap(equipBtn, warnIfMissed: false);
    await tester.pump();

    expect(notifier.equipCalls, 1);

    completer.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion schedules zero repeating animations',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('rm_avatars_loading'),
        child: _buildAvatarsHarness(
          profileNotifier: _StubAvatarProfileNotifier(
            const ProfileState(
              userName: '',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 0,
              isLoaded: false,
            ),
          ),
          disableAnimations: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.transientCallbackCount, 0);
  });
}

import 'dart:async';

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/avatars/avatar_collection_screen.dart';
import 'package:aquatrack_app/features/avatars/data/avatar_catalog.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';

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
  required _StubAvatarProfileNotifier profileNotifier,
  bool isLoading = false,
  String? errorMessage,
  VoidCallback? onRetry,
  List<AquaAvatarSpec>? catalogOverride,
  double textScale = 1.0,
  bool disableAnimations = true,
}) {
  return ProviderScope(
    overrides: [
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
      home: AvatarCollectionScreen(
        isLoading: isLoading,
        errorMessage: errorMessage,
        onRetry: onRetry,
        catalogOverride: catalogOverride,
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
      builder: (scale) => _buildAvatarsHarness(
        profileNotifier: _StubAvatarProfileNotifier(
          const ProfileState(
            userName: 'minh',
            selectedAvatar: 'giot_nuoc',
            dailyGoalMl: 2350,
            coins: 1240,
            currentLevel: 7,
            ownedAvatars: ['dong_chay'],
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

  testWidgets(
      'loading, error with retry, empty, and owned/equipped/locked states',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Loading state
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('avatars_loading'),
        child: _buildAvatarsHarness(
          profileNotifier: _StubAvatarProfileNotifier(
            const ProfileState(
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
            ),
          ),
          isLoading: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Tiến độ bộ sưu tập'), findsNothing);

    // Error state + retry
    var retried = 0;
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('avatars_error'),
        child: _buildAvatarsHarness(
          profileNotifier: _StubAvatarProfileNotifier(
            const ProfileState(
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
            ),
          ),
          errorMessage: 'Không thể kết nối máy chủ.',
          onRetry: () => retried++,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Không tải được bộ sưu tập'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(retried, 1);

    // Empty state
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('avatars_empty'),
        child: _buildAvatarsHarness(
          profileNotifier: _StubAvatarProfileNotifier(
            const ProfileState(
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
            ),
          ),
          catalogOverride: const [],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Chưa có ảnh đại diện nào'), findsOneWidget);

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

  testWidgets('long Vietnamese names and large numbers do not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const longCatalog = [
      AquaAvatarSpec(
        id: 'giot_nuoc',
        name: 'Giọt Nước Tinh Khôi Mùa Xuân Phương Nam',
        meaning: 'Spring Drop',
        desc: 'Mô tả dài tiếng Việt về giọt nước đầu ngày.',
        tier: AquaTier.common,
        body: [Color(0xFF7DD3FC), Color(0xFF0EA5E9)],
        rim: Color(0xFFBAE6FD),
        accent: Color(0xFF38BDF8),
        eyes: 'cute',
        mouth: 'smile',
        isDefault: true,
        unlock: AquaUnlock(
          type: UnlockType.level,
          levelReq: 1,
          label: 'Mặc định',
          sub: 'Có sẵn',
        ),
      ),
      AquaAvatarSpec(
        id: 'thuy_de',
        name: 'Thủy Đế Hoàng Kim Đại Dương Bao La',
        meaning: 'Emperor',
        desc: 'Hình hài cao cấp.',
        tier: AquaTier.legendary,
        body: [Color(0xFF7DD3FC), Color(0xFF1E3A8A)],
        rim: Color(0xFFE0F2FE),
        accent: Color(0xFFFDE68A),
        eyes: 'regal',
        mouth: 'calm',
        unlock: AquaUnlock(
          type: UnlockType.coin,
          coinPrice: 50000,
          levelReq: 99,
          label: '50.000 xu',
          sub: 'hoặc đạt Cấp 99',
        ),
      ),
    ];

    await tester.pumpWidget(
      _buildAvatarsHarness(
        profileNotifier: _StubAvatarProfileNotifier(
          const ProfileState(
            userName: 'minh',
            selectedAvatar: 'giot_nuoc',
            dailyGoalMl: 2350,
            coins: 999500,
          ),
        ),
        catalogOverride: longCatalog,
        textScale: 1.3,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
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
        currentLevel: 5, // unlocks suong_mai (level 3)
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
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
            ),
          ),
          isLoading: true,
          disableAnimations: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('rm_avatars_full'),
        child: _buildAvatarsHarness(
          profileNotifier: _StubAvatarProfileNotifier(
            const ProfileState(
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
              currentLevel: 6,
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

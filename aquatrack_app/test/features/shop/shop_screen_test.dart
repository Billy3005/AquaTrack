import 'dart:async';

import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/avatars/data/avatar_catalog.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:aquatrack_app/features/shop/providers/shop_providers.dart';
import 'package:aquatrack_app/features/shop/shop_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';

class _StubShopProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  int buyAvatarCalls = 0;
  int buyFreezeCalls = 0;
  Future<void> Function()? onBuyFreeze;

  _StubShopProfileNotifier(
    this.initial, {
    this.onBuyFreeze,
  });

  @override
  ProfileState build() => initial;

  @override
  Future<void> purchaseAvatar(String avatarId) async {
    buyAvatarCalls++;
  }

  @override
  Future<void> purchaseStreakFreeze() async {
    buyFreezeCalls++;
    if (onBuyFreeze != null) {
      await onBuyFreeze!();
    }
  }
}

Widget _buildShopHarness({
  required _StubShopProfileNotifier profileNotifier,
  AsyncValue<StreakFreezeStatus> freezeStatus =
      const AsyncValue.data(StreakFreezeStatus(owned: false, price: 300)),
  List<AquaAvatarSpec>? catalogOverride,
  double textScale = 1.0,
  bool disableAnimations = true,
}) {
  return ProviderScope(
    overrides: [
      profileNotifierProvider.overrideWith(() => profileNotifier),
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
            disableAnimations: disableAnimations,
          ),
          child: child!,
        );
      },
      home: ShopScreen(catalogOverride: catalogOverride),
    ),
  );
}

void main() {
  testWidgets(
      'responsive matrix across 4 sizes and 3 text scales (no overflow)',
      (tester) async {
    await expectResponsiveMatrix(
      tester,
      builder: (scale) => _buildShopHarness(
        profileNotifier: _StubShopProfileNotifier(
          const ProfileState(
            userName: 'minh',
            selectedAvatar: 'giot_nuoc',
            dailyGoalMl: 2350,
            coins: 650,
            currentLevel: 5,
          ),
        ),
        textScale: scale,
      ),
      verify: (tester, size, scale) async {
        expect(find.text('Cửa hàng'), findsOneWidget);
        expect(find.text('650'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Mua, 300 xu'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Mua, 300 xu'), findsOneWidget);
      },
    );
  });

  testWidgets('loading, error with retry, empty, short coins, and full states',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Loading state for streak freeze
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('shop_loading'),
        child: _buildShopHarness(
          profileNotifier: _StubShopProfileNotifier(
            const ProfileState(
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
              coins: 500,
            ),
          ),
          freezeStatus: const AsyncValue.loading(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Mua, 300 xu'), findsNothing);

    // Error state for streak freeze + retry
    var freezeFetches = 0;
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('shop_error'),
        child: ProviderScope(
          overrides: [
            profileNotifierProvider.overrideWith(
              () => _StubShopProfileNotifier(
                const ProfileState(
                  userName: 'minh',
                  selectedAvatar: 'giot_nuoc',
                  dailyGoalMl: 2350,
                  coins: 500,
                ),
              ),
            ),
            streakFreezeStatusProvider.overrideWith((ref) async {
              freezeFetches++;
              throw Exception('offline');
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const ShopScreen(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(
        find.text('Không tải được trạng thái Đóng băng chuỗi'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(freezeFetches, greaterThanOrEqualTo(2));

    // Empty catalog + short on coins shows missing coin amount
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('shop_empty_short'),
        child: _buildShopHarness(
          profileNotifier: _StubShopProfileNotifier(
            const ProfileState(
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
              coins: 120,
            ),
          ),
          catalogOverride: const [],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Thiếu 180 xu (giá 300 xu)'), findsOneWidget);
    expect(find.text('Chưa có ảnh đại diện để mua'), findsOneWidget);
  });

  testWidgets('long Vietnamese text and large coin balance do not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _buildShopHarness(
        profileNotifier: _StubShopProfileNotifier(
          const ProfileState(
            userName: 'minh',
            selectedAvatar: 'giot_nuoc',
            dailyGoalMl: 2350,
            coins: 999500,
            currentLevel: 1,
          ),
        ),
        textScale: 1.3,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.text('999.500'), findsOneWidget);
  });

  testWidgets('rapid double tap on purchase calls provider exactly once',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final completer = Completer<void>();
    final notifier = _StubShopProfileNotifier(
      const ProfileState(
        userName: 'minh',
        selectedAvatar: 'giot_nuoc',
        dailyGoalMl: 2350,
        coins: 1000,
      ),
      onBuyFreeze: () => completer.future,
    );

    await tester.pumpWidget(_buildShopHarness(profileNotifier: notifier));
    await tester.pump(const Duration(milliseconds: 50));

    final buyBtn = find.text('Mua, 300 xu');
    await tester.ensureVisible(buyBtn);
    await tester.pump();
    await tester.tap(buyBtn);
    await tester.pump();
    await tester.tap(buyBtn, warnIfMissed: false);
    await tester.pump();

    expect(notifier.buyFreezeCalls, 1);

    completer.complete();
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('reduced motion schedules zero repeating animations',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('rm_shop_loading'),
        child: _buildShopHarness(
          profileNotifier: _StubShopProfileNotifier(
            const ProfileState(
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
              coins: 500,
            ),
          ),
          freezeStatus: const AsyncValue.loading(),
          disableAnimations: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('rm_shop_full'),
        child: _buildShopHarness(
          profileNotifier: _StubShopProfileNotifier(
            const ProfileState(
              userName: 'minh',
              selectedAvatar: 'giot_nuoc',
              dailyGoalMl: 2350,
              coins: 500,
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

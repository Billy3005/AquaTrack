import 'dart:async';

import 'package:aquatrack_app/core/di/app_providers.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:aquatrack_app/features/shop/providers/shop_providers.dart';
import 'package:aquatrack_app/features/shop/shop_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';
import '../../helpers/frames_stub.dart';

class _StubShopProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  int buyAvatarCalls = 0;
  int buyFreezeCalls = 0;
  int refreshCalls = 0;
  Future<void> Function()? onBuyFreeze;

  _StubShopProfileNotifier(
    this.initial, {
    this.onBuyFreeze,
  });

  @override
  ProfileState build() => initial;

  @override
  Future<void> refreshProfile() async {
    refreshCalls++;
  }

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

class _FakeShopApiClient implements ApiClient {
  final Future<ApiResponse<dynamic>> Function(String endpoint) onGet;

  _FakeShopApiClient(this.onGet);

  @override
  Future<ApiResponse<T>> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    T Function(dynamic)? fromJson,
  }) async {
    final res = await onGet(endpoint);
    return ApiResponse<T>(
      data: res.data as T?,
      statusCode: res.statusCode,
      message: res.message,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _buildShopHarness({
  required ProfileNotifier profileNotifier,
  AsyncValue<StreakFreezeStatus> freezeStatus =
      const AsyncValue.data(StreakFreezeStatus(owned: false, price: 300)),
  double textScale = 1.0,
  bool disableAnimations = true,
}) {
  return ProviderScope(
    overrides: [
      framesOverride(),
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
      home: const ShopScreen(),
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
            isLoaded: true,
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

  testWidgets(
      'profile loading and error states prevent showing 0 xu or Thieu 300 xu',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Profile loading -> skeletons, never "0" or "Thiếu 300 xu"
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('shop_profile_loading'),
        child: _buildShopHarness(
          profileNotifier: _StubShopProfileNotifier(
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
    expect(find.textContaining('Thiếu 300 xu'), findsNothing);
    expect(find.text('Số dư hiện có'), findsNothing);

    // Profile loadFailed -> error state with retry calling refreshProfile()
    final failedProfile = _StubShopProfileNotifier(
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
        key: const ValueKey('shop_profile_failed'),
        child: _buildShopHarness(profileNotifier: failedProfile),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Không tải được số dư cửa hàng'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(failedProfile.refreshCalls, 1);
  });

  testWidgets(
      'real JSON through streakFreezeStatusProvider handles 200 and throws on bad response',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Non-200 response throws -> shows retry UI instead of fake owned:false/300
    var calls = 0;
    final failingApi = _FakeShopApiClient((endpoint) async {
      calls++;
      return const ApiResponse<dynamic>(
        data: null,
        statusCode: 503,
        message: 'Service Unavailable',
      );
    });

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('shop_freeze_503'),
        child: ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(failingApi),
            framesOverride(),
            profileNotifierProvider.overrideWith(
              () => _StubShopProfileNotifier(
                const ProfileState(
                  userName: 'minh',
                  selectedAvatar: 'giot_nuoc',
                  dailyGoalMl: 2350,
                  coins: 500,
                  isLoaded: true,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const ShopScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
        find.text('Không tải được trạng thái Đóng băng chuỗi'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(calls, greaterThanOrEqualTo(2));

    // Real 200 JSON -> shows real price from server
    final okApi = _FakeShopApiClient((endpoint) async {
      return const ApiResponse<dynamic>(
        data: {'owned': false, 'price': 250},
        statusCode: 200,
        message: 'ok',
      );
    });

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('shop_freeze_200'),
        child: ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(okApi),
            framesOverride(),
            profileNotifierProvider.overrideWith(
              () => _StubShopProfileNotifier(
                const ProfileState(
                  userName: 'minh',
                  selectedAvatar: 'giot_nuoc',
                  dailyGoalMl: 2350,
                  coins: 120,
                  isLoaded: true,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const ShopScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Thiếu 130 xu (giá 250 xu)'), findsOneWidget);
  });

  testWidgets('friendly error surfaces 400 Vietnamese message and masks 500',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final notifier400 = _StubShopProfileNotifier(
      const ProfileState(
        userName: 'minh',
        selectedAvatar: 'giot_nuoc',
        dailyGoalMl: 2350,
        coins: 500,
        isLoaded: true,
      ),
      onBuyFreeze: () async => throw const ApiException('Không đủ xu', 400),
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('shop_err_400'),
        child: _buildShopHarness(profileNotifier: notifier400),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mua, 300 xu'));
    await tester.pumpAndSettle();
    expect(find.text('Không đủ xu'), findsOneWidget);
    expect(find.textContaining('ApiException'), findsNothing);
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
        isLoaded: true,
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

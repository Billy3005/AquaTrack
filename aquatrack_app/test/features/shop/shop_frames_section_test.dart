import 'dart:async';

import 'package:aquatrack_app/core/di/app_providers.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/theme/app_colors.dart';
import 'package:aquatrack_app/core/theme/app_spacing.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/auth/domain/entities/user.dart';
import 'package:aquatrack_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:aquatrack_app/features/avatars/data/avatar_catalog.dart';
import 'package:aquatrack_app/features/avatars/data/frame_catalog.dart';
import 'package:aquatrack_app/features/avatars/providers/frames_provider.dart';
import 'package:aquatrack_app/features/avatars/widgets/aqua_avatar.dart';
import 'package:aquatrack_app/features/avatars/widgets/avatar_frame.dart';
import 'package:aquatrack_app/features/avatars/widgets/framed_avatar.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:aquatrack_app/features/shop/widgets/shop_frames_section.dart';
import 'package:aquatrack_app/shared/widgets/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers `/shop/frames` the way `shop.py` does, including its refusals.
class FakeFrameServer implements ApiClient {
  static const prices = {
    'ripple': 80,
    'bubbles': 120,
    'lotus': 180,
    'coral': 220,
    'ice': 260,
    'koi': 400,
  };

  int coins;
  final Set<String> owned;
  String? equipped;
  Object? failure;
  Completer<void>? hold;
  final List<String> calls = [];

  FakeFrameServer({this.coins = 100, Set<String>? owned, this.equipped})
      : owned = owned ?? {};

  Future<ApiResponse<T>> _answer<T>(String call, [void Function()? act]) async {
    calls.add(call);
    await hold?.future;
    if (failure != null) throw failure!;
    act?.call();
    return ApiResponse<T>(
      data: {
        'frames': [
          for (final MapEntry(:key, :value) in prices.entries)
            {'id': key, 'price': value, 'owned': owned.contains(key)},
          // Sold by a newer server; this app has no drawing for it.
          {'id': 'aurora', 'price': 999, 'owned': false},
        ],
        'equipped': equipped,
        'coins': coins,
      } as T,
      statusCode: 200,
      message: 'OK',
    );
  }

  @override
  Future<ApiResponse<T>> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    T Function(dynamic)? fromJson,
  }) =>
      _answer<T>('GET $endpoint');

  @override
  Future<ApiResponse<T>> post<T>(
    String endpoint, {
    dynamic data,
    T Function(dynamic)? fromJson,
  }) =>
      _answer<T>('POST $endpoint', () {
        final id = endpoint.split('/')[3];
        if (coins < prices[id]!) throw const ApiException('Không đủ xu', 400);
        coins -= prices[id]!;
        owned.add(id);
      });

  @override
  Future<ApiResponse<T>> put<T>(
    String endpoint, {
    dynamic data,
    T Function(dynamic)? fromJson,
  }) =>
      _answer<T>('PUT $endpoint', () {
        equipped = (data as Map)['frame_id'] as String?;
      });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignedIn extends StateNotifier<AuthState> implements AuthStateNotifier {
  _SignedIn()
      : super(AuthState(isAuthenticated: true, lastUpdated: DateTime(2026)));

  void switchTo(String id) => state = AuthState(
        isAuthenticated: true,
        currentUser: User(
          id: id,
          email: '$id@example.com',
          username: id,
          dailyGoalMl: 2000,
          createdAt: DateTime(2026),
        ),
        lastUpdated: DateTime(2026),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The account as the rest of the app knows it, coin balance included.
class _Profile extends ProfileNotifier {
  final int coins;
  _Profile(this.coins);

  @override
  ProfileState build() => ProfileState(
        userName: 'minh',
        selectedAvatar: 'thuy_linh',
        dailyGoalMl: 2000,
        coins: coins,
        isLoaded: true,
      );
}

Widget framesApp(FakeFrameServer server, {double textScale = 1}) =>
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(server),
        authStateProvider.overrideWith((ref) => _SignedIn()),
        profileNotifierProvider.overrideWith(() => _Profile(server.coins)),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: Scaffold(
          backgroundColor: AppColors.background,
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              ShopFramesSection(avatar: kAvatarById['thuy_linh']!),
            ],
          ),
        ),
      ),
    );

AppButton _button(WidgetTester tester, String label) =>
    tester.widget<AppButton>(
      find.ancestor(of: find.text(label), matching: find.byType(AppButton)),
    );

void main() {
  testWidgets('buy a frame, put it on, take it off', (tester) async {
    final server = FakeFrameServer();
    await tester.pumpWidget(framesApp(server));
    await tester.pumpAndSettle();

    expect(find.byType(AvatarFrame), findsNWidgets(6));
    expect(find.text('80 xu'), findsOneWidget);

    await tester.tap(find.text('Gợn sóng'));
    await tester.pumpAndSettle();
    expect(find.text('Bạn đang có 100 xu.'), findsOneWidget);

    await tester.tap(find.text('Mua, 80 xu'));
    await tester.pumpAndSettle();
    expect(server.coins, 20);
    final account = ProviderScope.containerOf(
      tester.element(find.byType(ShopFramesSection)),
    ).read(profileNotifierProvider);
    expect(account.coins, 20, reason: 'the balance on the page must follow');

    await tester.tap(find.text('Đeo khung này'));
    await tester.pumpAndSettle();
    expect(server.equipped, 'ripple');
    expect(find.text('Đang đeo'), findsOneWidget);

    await tester.tap(find.text('Gợn sóng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tháo khung'));
    await tester.pumpAndSettle();
    expect(server.equipped, isNull);
    expect(find.text('Đeo khung này'), findsOneWidget);
    expect(server.owned, {'ripple'});
  });

  testWidgets('says how many coins are missing and does not sell', (
    tester,
  ) async {
    await tester.pumpWidget(framesApp(FakeFrameServer()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cá koi'));
    await tester.pumpAndSettle();

    expect(
      find.text('Còn thiếu 300 xu. Làm nhiệm vụ để kiếm thêm.'),
      findsOneWidget,
    );
    expect(_button(tester, 'Mua, 400 xu').onPressed, isNull);
  });

  testWidgets('coins spent elsewhere on the page count at once', (
    tester,
  ) async {
    await tester.pumpWidget(framesApp(FakeFrameServer(coins: 300)));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ShopFramesSection)),
    );
    // The shop page itself listens to the balance.
    container.listen(profileNotifierProvider, (_, __) {});
    container.read(profileNotifierProvider.notifier).applyCoinBalance(50);

    await tester.tap(find.text('Gợn sóng'));
    await tester.pumpAndSettle();
    expect(
      find.text('Còn thiếu 30 xu. Làm nhiệm vụ để kiếm thêm.'),
      findsOneWidget,
    );
    expect(_button(tester, 'Mua, 80 xu').onPressed, isNull);
  });

  testWidgets('a double tap buys once', (tester) async {
    final server = FakeFrameServer(coins: 500);
    await tester.pumpWidget(framesApp(server));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hồ sen'));
    await tester.pumpAndSettle();

    server.hold = Completer<void>();
    final buy = _button(tester, 'Mua, 180 xu').onPressed!;
    buy();
    buy();
    server.hold!.complete();
    await tester.pumpAndSettle();

    expect(server.calls.where((c) => c.startsWith('POST')), hasLength(1));
    expect(server.coins, 320);
  });

  testWidgets('a failed purchase stays on the sheet with a plain message', (
    tester,
  ) async {
    final server = FakeFrameServer();
    await tester.pumpWidget(framesApp(server));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gợn sóng'));
    await tester.pumpAndSettle();

    server.failure = const ApiException('Connection timeout', 408);
    await tester.tap(find.text('Mua, 80 xu'));
    await tester.pumpAndSettle();

    expect(find.text('Chưa mua được khung này. Thử lại nhé.'), findsOneWidget);
    expect(find.textContaining('timeout'), findsNothing);
    expect(_button(tester, 'Mua, 80 xu').onPressed, isNotNull);
  });

  testWidgets('offline shows retry, and retry works', (tester) async {
    final server = FakeFrameServer()
      ..failure = const ApiException('No internet connection', 0);
    await tester.pumpWidget(framesApp(server));
    await tester.pumpAndSettle();
    expect(find.text('Không tải được khung ảnh'), findsOneWidget);

    server.failure = null;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarFrame), findsNWidgets(6));
  });

  testWidgets('fits small screens and large text', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final width in [320.0, 412.0, 800.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pumpWidget(
          KeyedSubtree(
            key: ValueKey('$width $scale'),
            child: framesApp(FakeFrameServer(), textScale: scale),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gợn sóng'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$width dp, x$scale');
      }
    }
  });

  testWidgets('a frame never changes the space the avatar takes', (
    tester,
  ) async {
    Future<(Size, Size)> sizes(String? frameId) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: FramedAvatar(
              spec: kAvatarById['giot_nuoc']!,
              frameId: frameId,
              size: 60,
            ),
          ),
        ),
      );
      return (
        tester.getSize(find.byType(FramedAvatar)),
        tester.getSize(find.byType(AvatarBubble)),
      );
    }

    final bare = await sizes(null);
    expect((await sizes('koi')).$1, bare.$1);
    expect((await sizes('koi')).$2.width, closeTo(60, 0.01));
    expect(await sizes('a frame from the future'), bare);
  });

  test('another account does not inherit the worn frame', () async {
    final server = FakeFrameServer(owned: {'koi'}, equipped: 'koi');
    final auth = _SignedIn();
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(server),
        authStateProvider.overrideWith((ref) => auth),
      ],
    );
    addTearDown(container.dispose);
    container.listen(wornFrameIdProvider, (_, __) {});
    await container.read(framesProvider.future);
    expect(container.read(wornFrameIdProvider), 'koi');

    server
      ..owned.clear()
      ..equipped = null
      ..hold = Completer<void>();
    auth.switchTo('someone-else');
    await container.pump();
    expect(container.read(wornFrameIdProvider), isNull);

    server.failure = const ApiException('No internet connection', 0);
    server.hold!.complete();
    await expectLater(
      container.read(framesProvider.future),
      throwsA(isA<ApiException>()),
    );
    expect(container.read(wornFrameIdProvider), isNull);
  });

  test('every frame has a name', () {
    final names = AvatarFrameStyle.values.map((f) => f.displayName).toSet();
    expect(names, hasLength(AvatarFrameStyle.values.length));
  });
}

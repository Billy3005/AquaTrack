import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/auth/auth.dart';
import 'package:aquatrack_app/features/auth/forgot_password_screen.dart';
import 'package:aquatrack_app/features/auth/login_screen.dart';
import 'package:aquatrack_app/features/auth/register_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuthService implements AuthService {
  int logins = 0;
  int codeRequests = 0;
  String? loginError;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> isAuthenticated() async => false;
  @override
  void dispose() {}

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    logins++;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return AuthResult.failure(loginError ?? 'Lỗi');
  }

  @override
  Future<void> forgotPassword({required String email}) async => codeRequests++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget authApp(Widget screen, FakeAuthService service, {double scale = 1}) =>
    ProviderScope(
      overrides: [authServiceProvider.overrideWithValue(service)],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: screen,
        ),
      ),
    );

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

void main() {
  final screens = <String, Widget Function()>{
    'login': () => const LoginScreen(),
    'register': () => const RegisterScreen(),
    'forgot': () => const ForgotPasswordScreen(),
  };
  const sizes = [
    Size(320, 568),
    Size(360, 800),
    Size(412, 915),
    Size(800, 1280)
  ];

  screens.forEach((name, build) {
    testWidgets('$name fits every size and text scale', (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final size in sizes) {
        for (final scale in [1.0, 1.3, 2.0]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            KeyedSubtree(
              key: UniqueKey(),
              child: authApp(build(), FakeAuthService(), scale: scale),
            ),
          );
          // Settling also proves nothing on the screen loops forever.
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$name $size x$scale');
        }
      }
    });
  });

  testWidgets('login validates, sends once and shows the reason',
      (tester) async {
    final service = FakeAuthService()..loginError = 'Email hoặc mật khẩu sai';
    await tester.pumpWidget(authApp(const LoginScreen(), service));
    await tester.pumpAndSettle();

    await tapText(tester, 'Đăng nhập');
    await tester.pumpAndSettle();
    expect(find.text('Nhập email của bạn'), findsOneWidget);
    expect(service.logins, 0);

    await tester.enterText(find.byType(TextFormField).at(0), 'a.b@gmail.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'matkhau123');
    await tapText(tester, 'Đăng nhập');
    await tester.pump();
    await tester.tap(find.text('Đăng nhập').last, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(service.logins, 1);
    expect(find.text('Email hoặc mật khẩu sai'), findsOneWidget);
  });

  testWidgets('password can be shown and hidden', (tester) async {
    await tester.pumpWidget(authApp(const LoginScreen(), FakeAuthService()));
    await tester.pumpAndSettle();
    bool obscured() => tester
        .widget<EditableText>(find.byType(EditableText).at(1))
        .obscureText;
    expect(obscured(), isTrue);
    await tester.tap(find.byTooltip('Hiện mật khẩu'));
    await tester.pump();
    expect(obscured(), isFalse);
  });

  testWidgets('reset moves to the code step and can go back to the email',
      (tester) async {
    final service = FakeAuthService();
    await tester.pumpWidget(authApp(const ForgotPasswordScreen(), service));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'a.b@gmail.com');
    await tapText(tester, 'Gửi mã');
    await tester.pumpAndSettle();
    expect(service.codeRequests, 1);
    expect(find.text('Nhập mã 6 số'), findsOneWidget);

    await tapText(tester, 'Đổi mật khẩu');
    await tester.pumpAndSettle();
    expect(find.text('Mã gồm đúng 6 chữ số'), findsOneWidget);

    await tapText(tester, 'Đổi email');
    await tester.pumpAndSettle();
    expect(find.text('Gửi mã'), findsOneWidget);
    expect(find.text('a.b@gmail.com'), findsOneWidget);
  });
}

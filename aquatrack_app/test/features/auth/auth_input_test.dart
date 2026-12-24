import 'package:aquatrack_app/core/error/app_exceptions.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/features/auth/data/auth_repository.dart';
import 'package:aquatrack_app/features/auth/domain/auth_input.dart';
import 'package:aquatrack_app/features/auth/domain/auth_service.dart';
import 'package:aquatrack_app/features/auth/domain/entities/user.dart';
import 'package:flutter_test/flutter_test.dart';

/// Same wrapping as production: ApiClient throws, the repository wraps it.
UnknownException wrapped(String message, int status) => UnknownException(
      'Có lỗi không mong muốn xảy ra.',
      originalError: ApiException(message, status),
    );

class _FakeRepository implements AuthRepository {
  final Set<String> taken;
  final List<String> tried = [];

  _FakeRepository({this.taken = const {}});

  @override
  Future<User> register({
    required String email,
    required String password,
    required String username,
    String? fullName,
    int? dailyGoalMl,
    String? referralCode,
  }) async {
    tried.add(username);
    if (taken.contains(username)) throw wrapped('Username already taken', 400);
    throw wrapped('Email already registered', 400);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('every valid email gives a username the server accepts', () {
    final accepted = RegExp(r'^[a-zA-Z0-9_]{3,50}$');
    final emails = {
      'gia.bao@gmail.com': 'gia_bao',
      'an+wafubi@gmail.com': 'an_wafubi',
      'minh-anh@yahoo.com': 'minh_anh',
      'linh99@gmail.com': 'linh99',
      '..x..@gmail.com': null,
      'ab@gmail.com': null,
      '${'a' * 64}@gmail.com': 'a' * 40,
    };
    emails.forEach((email, expected) {
      final name = usernameFromEmail(email);
      expect(accepted.hasMatch(name), isTrue, reason: '$email -> $name');
      if (expected != null) expect(name, expected);
      expect(accepted.hasMatch(withRandomSuffix(name)), isTrue);
    });
  });

  test('a dotted email reaches the server instead of failing locally',
      () async {
    final repository = _FakeRepository();
    await AuthService(authRepository: repository).register(
      email: 'gia.bao@gmail.com',
      password: 'matkhau123',
      username: usernameFromEmail('gia.bao@gmail.com'),
    );
    expect(repository.tried, ['gia_bao']);
  });

  test('a taken username is retried once with a suffix', () async {
    final repository = _FakeRepository(taken: {'linh'});
    final result = await AuthService(authRepository: repository).register(
      email: 'linh@yahoo.com',
      password: 'matkhau123',
      username: 'linh',
    );
    expect(repository.tried, hasLength(2));
    expect(repository.tried.last, startsWith('linh_'));
    expect(result.error, contains('Email này đã có tài khoản'));
  });

  test('errors say what happened, in Vietnamese', () {
    expect(authErrorMessage(wrapped('Invalid email or password', 401)),
        startsWith('Email hoặc mật khẩu không đúng'));
    expect(authErrorMessage(wrapped('Connection error.', 0)),
        startsWith('Không kết nối được máy chủ'));
    expect(authErrorMessage(wrapped('Rate limit', 429)), contains('Đợi'));
    expect(authErrorMessage(wrapped('Registration failed: secret', 500)),
        isNot(contains('secret')));
    const server = 'Mã không đúng hoặc đã hết hạn. Hãy yêu cầu mã mới.';
    expect(authErrorMessage(wrapped(server, 400)), server);
    expect(authErrorMessage(StateError('boom')), isNot(contains('boom')));
  });
}

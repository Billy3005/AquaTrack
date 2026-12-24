import 'dart:math';

import '../../../core/error/app_exceptions.dart';
import '../../../core/network/api_client.dart';

/// Lenient email check shared by the auth screens. The server has the final say.
String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Nhập email của bạn';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Email chưa đúng, ví dụ: ten@gmail.com';
  }
  return null;
}

String? validateNewPassword(String? value) =>
    (value ?? '').length < 8 ? 'Mật khẩu cần ít nhất 8 ký tự' : null;

/// Builds a username the server accepts from any valid email.
///
/// The raw local part is not usable: `gia.bao@gmail.com` and `ab@gmail.com`
/// both break the username rules, which used to block sign-up entirely.
String usernameFromEmail(String email) {
  var name = email
      .trim()
      .split('@')
      .first
      .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (name.length > 40) name = name.substring(0, 40);
  return name.length < 3 ? withRandomSuffix(name.isEmpty ? 'ban' : name) : name;
}

/// Used when two people share an email prefix on different providers.
String withRandomSuffix(String username, [Random? random]) =>
    '${username}_${1000 + (random ?? Random()).nextInt(9000)}';

/// The server or client error behind a wrapped [error], if there is one.
ApiException? _apiErrorOf(Object? error) {
  var current = error;
  for (var depth = 0; depth < 5; depth++) {
    if (current is ApiException) return current;
    if (current is! AppException) return null;
    current = current.originalError;
  }
  return null;
}

bool isUsernameTaken(Object error) =>
    _apiErrorOf(error)?.message == 'Username already taken';

/// Turns any auth failure into a sentence that says what to do next.
String authErrorMessage(Object error) {
  final api = _apiErrorOf(error);
  if (api != null) {
    switch (api.message) {
      case 'Invalid email or password':
        return 'Email hoặc mật khẩu không đúng. Kiểm tra lại, hoặc đặt lại '
            'mật khẩu nếu bạn quên.';
      case 'Email already registered':
        return 'Email này đã có tài khoản. Hãy đăng nhập, hoặc đặt lại mật '
            'khẩu nếu bạn quên.';
      case 'Account is deactivated':
        return 'Tài khoản này đang bị khoá.';
    }
    final status = api.statusCode;
    if (status == 0) {
      return 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.';
    }
    if (status == 429) {
      return 'Bạn đã thử quá nhiều lần. Đợi vài phút rồi thử lại.';
    }
    if (status >= 500) {
      return 'Máy chủ đang gặp sự cố. Thử lại sau vài phút.';
    }
    // The server writes its Vietnamese messages for users, English for logs.
    if (RegExp(r'[À-ỹ]').hasMatch(api.message)) return api.message;
  } else if (error is ValidationException) {
    final fields = error.fieldErrors?.values.expand((e) => e);
    if (fields != null && fields.isNotEmpty) return fields.first;
    return error.message;
  } else if (error is AuthException || error is NetworkException) {
    return (error as AppException).message;
  }
  return 'Chưa thực hiện được. Thử lại sau ít phút.';
}

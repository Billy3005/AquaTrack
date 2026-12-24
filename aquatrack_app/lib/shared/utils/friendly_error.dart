import '../../core/network/api_client.dart';
import '../../features/friends/models/social_failure.dart';

/// HTTP status codes whose server-supplied messages may be shown to the user
/// when they contain plain Vietnamese text meant for people.
const Set<int> _kUserFacingStatusCodes = <int>{400, 403, 404, 409, 422};

/// Vietnamese diacritics / specific letters used to detect human-written
/// Vietnamese server messages (as opposed to raw English HTTP/framework text).
final RegExp _kVietnameseDiacritics = RegExp(
  r'[àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ'
  r'ÀÁẢÃẠĂẰẮẲẴẶÂẦẤẨẪẬÈÉẺẼẸÊỀẾỂỄỆÌÍỈĨỊÒÓỎÕỌÔỒỐỔỖỘƠỜỚỞỠỢÙÚỦŨỤƯỪỨỬỮỰỲÝỶỸỴĐ]',
);

/// Technical markers that must never leak to end users.
final RegExp _kTechnicalPatterns = RegExp(
  r'(Exception|Error|DioException|SocketException|TimeoutException|'
  r'FormatException|StackTrace|Null check|type\s+'
  r"'|Internal Server|Bad Gateway|Service Unavailable|Gateway Timeout|"
  r'Not Found|Bad Request|Unauthorized|Forbidden|Traceback|SQL|http://|https://)',
  caseSensitive: false,
);

/// Returns `true` when [message] looks like a short, human-readable Vietnamese
/// sentence safe to display directly in the UI.
bool isUserFacingVietnameseMessage(String? message) {
  if (message == null) return false;
  final trimmed = message.trim();
  if (trimmed.isEmpty || trimmed.length > 220) return false;
  if (_kTechnicalPatterns.hasMatch(trimmed)) return false;
  return _kVietnameseDiacritics.hasMatch(trimmed);
}

/// Converts any [error] into a plain Vietnamese message suitable for users.
///
/// For an [ApiException] with status 400, 403, 404, 409, or 422, returns
/// `error.message` if it is Vietnamese text meant for people. For [SocialFailure],
/// returns its message when it is human-readable Vietnamese. For 5xx, timeouts,
/// network failures, and all other errors, returns [fallback].
String friendlyErrorMessage(
  Object error, {
  required String fallback,
}) {
  if (error is ApiException) {
    if (_kUserFacingStatusCodes.contains(error.statusCode) &&
        isUserFacingVietnameseMessage(error.message)) {
      return error.message.trim();
    }
    return fallback;
  }

  if (error is SocialFailure) {
    if (isUserFacingVietnameseMessage(error.message)) {
      return error.message.trim();
    }
    return fallback;
  }

  return fallback;
}

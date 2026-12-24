import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/features/friends/models/social_failure.dart';
import 'package:aquatrack_app/shared/utils/friendly_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const fallback = 'Không thể thực hiện lúc này. Vui lòng thử lại.';

  group('friendlyErrorMessage', () {
    test(
        'returns human Vietnamese message for 400/403/404/409/422 ApiException',
        () {
      for (final status in [400, 403, 404, 409, 422]) {
        final err = ApiException('Không đủ xu để mua vật phẩm', status);
        expect(
          friendlyErrorMessage(err, fallback: fallback),
          'Không đủ xu để mua vật phẩm',
        );
      }
    });

    test('falls back for 4xx ApiException with raw English or technical text',
        () {
      expect(
        friendlyErrorMessage(
          const ApiException('Not Found', 404),
          fallback: fallback,
        ),
        fallback,
      );
      expect(
        friendlyErrorMessage(
          const ApiException('ValidationError: field required', 422),
          fallback: fallback,
        ),
        fallback,
      );
    });

    test('falls back for 500 server error even if message is Vietnamese', () {
      expect(
        friendlyErrorMessage(
          const ApiException('Lỗi máy chủ nội bộ', 500),
          fallback: fallback,
        ),
        fallback,
      );
      expect(
        friendlyErrorMessage(
          const ApiException('Internal Server Error', 500),
          fallback: fallback,
        ),
        fallback,
      );
    });

    test('falls back for timeout (status 0 and 408) and unknown exceptions',
        () {
      expect(
        friendlyErrorMessage(
          const ApiException('Connection timeout', 0),
          fallback: fallback,
        ),
        fallback,
      );
      expect(
        friendlyErrorMessage(
          const ApiException('Request timeout', 408),
          fallback: fallback,
        ),
        fallback,
      );
      expect(
        friendlyErrorMessage(
          Exception('SocketException: Failed host lookup'),
          fallback: fallback,
        ),
        fallback,
      );
    });

    test('preserves Vietnamese SocialFailure and falls back for English', () {
      expect(
        friendlyErrorMessage(
          const SocialFailure.unknown(
            message: 'Chờ 30 phút trước khi nhắc lại',
          ),
          fallback: fallback,
        ),
        'Chờ 30 phút trước khi nhắc lại',
      );
      expect(
        friendlyErrorMessage(
          const SocialFailure.network(message: 'Connection refused'),
          fallback: fallback,
        ),
        fallback,
      );
    });
  });
}

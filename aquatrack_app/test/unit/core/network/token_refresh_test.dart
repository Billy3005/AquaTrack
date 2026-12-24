import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/network/network_client.dart' as network;
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryTokenStorage implements TokenStorage {
  String? accessToken;
  String? refreshToken;
  int clearCalls = 0;

  _InMemoryTokenStorage({this.accessToken, this.refreshToken});

  @override
  Future<String?> getAccessToken() async => accessToken;

  @override
  Future<String?> getRefreshToken() async => refreshToken;

  @override
  Future<void> saveAccessToken(String token) async {
    accessToken = token;
  }

  @override
  Future<void> saveRefreshToken(String token) async {
    refreshToken = token;
  }

  @override
  Future<void> clearTokens() async {
    clearCalls++;
    accessToken = null;
    refreshToken = null;
  }
}

class _FakeHttpAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _FakeHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(int statusCode, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('Token refresh hardening (no surprise logouts)', () {
    test('network error on /auth/refresh keeps session tokens intact',
        () async {
      final storage = _InMemoryTokenStorage(
        accessToken: 'expired_access',
        refreshToken: 'valid_refresh',
      );
      final adapter = _FakeHttpAdapter((options) async {
        if (options.path.contains('/auth/refresh')) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        return _jsonResponse(401, {'detail': 'Token expired'});
      });

      final client = ApiClientImpl(
        networkClient: network.NetworkClient(
          baseUrl: 'https://api.test',
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
          httpClientAdapter: adapter,
        ),
        tokenStorage: storage,
      );

      await expectLater(
          client.get('/intake/today'), throwsA(isA<ApiException>()));

      // Session tokens MUST be preserved on network error.
      expect(storage.clearCalls, 0);
      expect(storage.accessToken, 'expired_access');
      expect(storage.refreshToken, 'valid_refresh');
    });

    test('timeout and 5xx on /auth/refresh keep session tokens intact',
        () async {
      for (final mode in ['timeout', '500', '503']) {
        final storage = _InMemoryTokenStorage(
          accessToken: 'expired_access',
          refreshToken: 'valid_refresh',
        );
        final adapter = _FakeHttpAdapter((options) async {
          if (options.path.contains('/auth/refresh')) {
            if (mode == 'timeout') {
              throw DioException(
                requestOptions: options,
                type: DioExceptionType.receiveTimeout,
              );
            }
            return _jsonResponse(int.parse(mode), {'detail': 'Server down'});
          }
          return _jsonResponse(401, {'detail': 'Token expired'});
        });

        final client = ApiClientImpl(
          networkClient: network.NetworkClient(
            baseUrl: 'https://api.test',
            connectTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
            httpClientAdapter: adapter,
          ),
          tokenStorage: storage,
        );

        await expectLater(
            client.get('/intake/today'), throwsA(isA<ApiException>()));

        expect(storage.clearCalls, 0, reason: 'mode=$mode must keep tokens');
        expect(storage.refreshToken, 'valid_refresh');
      }
    });

    test('401 or 403 from /auth/refresh clears stored tokens', () async {
      for (final code in [401, 403]) {
        final storage = _InMemoryTokenStorage(
          accessToken: 'expired_access',
          refreshToken: 'revoked_refresh',
        );
        final adapter = _FakeHttpAdapter((options) async {
          if (options.path.contains('/auth/refresh')) {
            return _jsonResponse(code, {'detail': 'Invalid refresh token'});
          }
          return _jsonResponse(401, {'detail': 'Token expired'});
        });

        final client = ApiClientImpl(
          networkClient: network.NetworkClient(
            baseUrl: 'https://api.test',
            connectTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
            httpClientAdapter: adapter,
          ),
          tokenStorage: storage,
        );

        await expectLater(
            client.get('/intake/today'), throwsA(isA<ApiException>()));

        expect(storage.clearCalls, 1, reason: 'HTTP $code must clear tokens');
        expect(storage.accessToken, isNull);
        expect(storage.refreshToken, isNull);
      }
    });

    test(
        'ten parallel 401s cause exactly ONE /auth/refresh, save rotated '
        'refresh_token, and all ten requests succeed', () async {
      final storage = _InMemoryTokenStorage(
        accessToken: 'old_access',
        refreshToken: 'refresh_v1',
      );
      var refreshCalls = 0;

      final adapter = _FakeHttpAdapter((options) async {
        if (options.path.contains('/auth/refresh')) {
          refreshCalls++;
          // Simulate slight latency so all 10 401s pile up on the single-flight lock.
          await Future<void>.delayed(const Duration(milliseconds: 25));
          return _jsonResponse(200, {
            'access_token': 'new_access',
            'refresh_token': 'refresh_v2',
            'token_type': 'bearer',
            'expires_in': 1800,
          });
        }

        if (options.headers['Authorization'] != 'Bearer new_access') {
          return _jsonResponse(401, {'detail': 'Expired'});
        }

        return _jsonResponse(200, {'ok': true, 'path': options.path});
      });

      final client = ApiClientImpl(
        networkClient: network.NetworkClient(
          baseUrl: 'https://api.test',
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
          httpClientAdapter: adapter,
        ),
        tokenStorage: storage,
      );

      final responses = await Future.wait(
        List.generate(
          10,
          (i) => client.get<Map<String, dynamic>>(
            '/intake/item-$i',
            fromJson: (j) => Map<String, dynamic>.from(j as Map),
          ),
        ),
      );

      expect(refreshCalls, 1,
          reason: '10 parallel 401s must share a single /auth/refresh request');
      expect(storage.accessToken, 'new_access');
      expect(storage.refreshToken, 'refresh_v2');
      expect(storage.clearCalls, 0);
      for (final res in responses) {
        expect(res.statusCode, 200);
        expect(res.data?['ok'], isTrue);
      }
    });
  });
}

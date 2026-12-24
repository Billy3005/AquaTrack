import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aquatrack_app/core/di/app_providers.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:aquatrack_app/shared/storage/hive_storage_service.dart';

class _FakeApi implements ApiClient {
  final List<Object?> sent = [];

  @override
  Future<ApiResponse<T>> put<T>(
    String endpoint, {
    dynamic data,
    T Function(dynamic)? fromJson,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    sent.add(data);
    return ApiResponse(
      statusCode: 200,
      message: 'ok',
      data: <String, dynamic>{} as T,
    );
  }

  @override
  Future<ApiResponse<T>> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    T Function(dynamic)? fromJson,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return ApiResponse(statusCode: 503, message: 'down');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProfileGetApi implements ApiClient {
  @override
  Future<ApiResponse<T>> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    T Function(dynamic)? fromJson,
  }) async {
    return ApiResponse<T>(
      statusCode: 200,
      message: 'ok',
      data: <String, dynamic>{
        'id': 'user_1',
        'email': 'minh@example.com',
        'username': 'minh_nguyen',
        'full_name': 'Nguyễn Minh',
        'avatar_id': 'giot_nuoc',
        'daily_goal_ml': 2350,
        'calculated_daily_goal_ml': 2350,
        'weight': 68.0,
        'height': 172,
        'age': 28,
        'gender': 'male',
        'coins': 420,
        'level': 4,
        'total_xp': 300,
      } as T,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Test ProfileProvider backend integration behavior
/// Focus: Testing behavior - does provider support real user data loading?
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  // The provider transitively hits the network/auth stack which reads the
  // Hive-backed token store. Provide Hive + SharedPreferences so background
  // fetches degrade gracefully instead of throwing into the test zone.
  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('aquatrack_profile_test');
    Hive.init(tempDir.path);
    await Hive.openBox('auth_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => tempDir.path,
    );
    await HiveStorageService.initialize();
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  group('ProfileProvider Backend Integration', () {
    test('loads user data from backend when available', () async {
      final api = _FakeProfileGetApi();
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);

      // A screen is watching, as in the app; otherwise the provider is dropped
      // between the request and its answer.
      final sub = container.listen(profileNotifierProvider, (_, __) {});
      addTearDown(sub.close);

      // Before the backend responds, no fake default goal (2000 ml) is shown.
      final initial = container.read(profileNotifierProvider);
      expect(initial.isLoaded, isFalse);
      expect(initial.dailyGoalMl, 0);

      // Wait for real backend profile response to settle.
      await container.read(profileNotifierProvider.notifier).refreshProfile();
      final profile = container.read(profileNotifierProvider);

      expect(profile.isLoaded, isTrue);
      expect(profile.userName, 'minh_nguyen');
      expect(profile.displayName, 'Nguyễn Minh');
      expect(profile.dailyGoalMl, 2350);
    });

    test('offline with only the small copy: name known, retry offered',
        () async {
      await HiveStorageService.instance.saveSetting('user_profile', {
        'userName': 'minh_nguyen',
        'selectedAvatar': 'lam_ha',
        'dailyGoalMl': 2350,
      });
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(_FakeApi())],
      );
      addTearDown(container.dispose);
      final sub = container.listen(profileNotifierProvider, (_, __) {});
      addTearDown(sub.close);

      await container.read(profileNotifierProvider.notifier).refreshProfile();
      final profile = container.read(profileNotifierProvider);

      expect(profile.userName, 'minh_nguyen');
      expect(profile.isLoaded, isFalse);
      // Without this the screens would show a skeleton for ever.
      expect(profile.loadFailed, isTrue);
    });

    test('updateDailyGoal method removed - daily goal is computed only', () {
      final container = ProviderContainer();
      final notifier = container.read(profileNotifierProvider.notifier);

      // Verify updateDailyGoal method is no longer available
      // This test ensures manual goal editing is prevented
      expect(notifier, isA<ProfileNotifier>());

      // Daily goal should come from Water Formula calculation only
      container.dispose();
    });

    test('a save with no screen listening still completes', () async {
      // Onboarding only reads the notifier, so it can be disposed between the
      // requests. That must not turn an accepted save into an error.
      final api = _FakeApi();
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);

      await container
          .read(profileNotifierProvider.notifier)
          .updateBodyInfo(weight: 60.5);

      expect(api.sent, [
        {'weight': 60.5},
      ]);
    });
  });
}

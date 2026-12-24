import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/auth/auth.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_screens_test.dart' show FakeAuthService;

/// Records what would be sent to the server instead of sending it.
class FakeProfileNotifier extends ProfileNotifier {
  ProfileState profile;
  ProfileState? afterRefresh;
  bool fail = false;
  final List<Map<String, Object>> saves = [];

  FakeProfileNotifier(this.profile);

  @override
  ProfileState build() {
    // One instance serves the whole test, so it must not be disposed.
    ref.keepAlive();
    return profile;
  }

  @override
  Future<void> refreshProfile() async => state = afterRefresh ?? state;

  @override
  Future<void> updateBodyInfo({
    String? gender,
    int? age,
    int? height,
    double? weight,
    String? activityLevel,
    String? jobType,
    List<String>? healthConditions,
    String? veggieIntake,
    int? coffeeCupsPerDay,
    int? alcoholUnitsPerDay,
  }) async {
    saves.add({
      if (gender != null) 'gender': gender,
      if (age != null) 'age': age,
      if (height != null) 'height': height,
      if (weight != null) 'weight': weight,
      if (activityLevel != null) 'activity': activityLevel,
      if (jobType != null) 'job': jobType,
      if (healthConditions != null) 'health': healthConditions,
      if (veggieIntake != null) 'veggie': veggieIntake,
      if (coffeeCupsPerDay != null) 'coffee': coffeeCupsPerDay,
      if (alcoholUnitsPerDay != null) 'alcohol': alcoholUnitsPerDay,
    });
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (fail) throw Exception('offline');
  }
}

const placeholderProfile = ProfileState(
  userName: 'Aqua Warrior',
  selectedAvatar: 'avatar_1',
  dailyGoalMl: 2000,
);

const savedProfile = ProfileState(
  userName: 'an',
  userEmail: 'an@example.com',
  selectedAvatar: 'avatar_1',
  dailyGoalMl: 2000,
  gender: 'female',
  age: 30,
  height: 160,
  weight: 55,
  activityLevel: 'light',
  jobType: 'office',
  healthConditions: ['none'],
  coffeeCupsPerDay: 2,
  alcoholUnitsPerDay: 0,
  veggieIntake: 'high',
  isLoaded: true,
);

/// [screen] opened from a home page, so leaving it is observable.
Widget bodyInfoApp(
  Widget screen,
  FakeProfileNotifier notifier, {
  double scale = 1,
}) {
  final router = GoRouter(
    initialLocation: '/screen',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const Scaffold(body: Text('TRANG CHU')),
        routes: [GoRoute(path: 'screen', builder: (_, __) => screen)],
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      authServiceProvider.overrideWithValue(FakeAuthService()),
      profileNotifierProvider.overrideWith(() => notifier),
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      routerConfig: router,
      builder: (_, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        maxScaleFactor: scale,
        child: child!,
      ),
    ),
  );
}

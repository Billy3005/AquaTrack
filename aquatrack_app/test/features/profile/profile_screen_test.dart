import 'package:aquatrack_app/core/di/app_providers.dart';
import 'package:aquatrack_app/core/network/api_client.dart';
import 'package:aquatrack_app/core/theme/app_theme.dart';
import 'package:aquatrack_app/features/level/providers/level_provider.dart';
import 'package:aquatrack_app/features/avatars/widgets/avatar_frame.dart';
import 'package:aquatrack_app/features/profile/profile_screen_redesign.dart';
import 'package:aquatrack_app/features/profile/providers/profile_provider.dart';
import 'package:aquatrack_app/features/reminders/data/reminder_slot.dart';
import 'package:aquatrack_app/features/reminders/providers/reminder_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/responsive_layout_helper.dart';
import '../../helpers/frames_stub.dart';

/// Real JSON payload matching `UserResponse` from `GET /users/profile`.
Map<String, dynamic> buildRealProfileJson({
  String fullName = 'Nguyễn Minh',
  String email = 'minh@example.com',
  int dailyGoalMl = 2350,
  int coins = 1240,
  int level = 7,
}) {
  return {
    'id': 'user_1',
    'email': email,
    'username': 'minh_nguyen',
    'full_name': fullName,
    'avatar_id': 'giot_nuoc',
    'owned_avatars': ['dong_chay'],
    'is_active': true,
    'is_verified': true,
    'daily_goal_ml': dailyGoalMl,
    'calculated_daily_goal_ml': dailyGoalMl,
    'notifications_enabled': true,
    'theme_preference': 'dark',
    'language_preference': 'vi',
    'sound_enabled': true,
    'timezone': 'Asia/Ho_Chi_Minh',
    'gender': 'male',
    'age': 28,
    'height': 172,
    'weight': 68.0,
    'activity_level': 'moderate',
    'job_type': 'office',
    'health_conditions': ['none'],
    'coffee_cups_per_day': 1,
    'alcohol_units_per_day': 0,
    'veggie_intake': 'mid',
    'level': level,
    'current_level': level,
    'total_xp': 1420,
    'current_streak': 12,
    'longest_streak': 21,
    'total_logs_count': 84,
    'total_volume_ml': 62000,
    'coins': coins,
    'created_at': '2026-01-15T08:00:00Z',
    'updated_at': '2026-05-08T08:00:00Z',
  };
}

class _FakeProfileApiClient implements ApiClient {
  final Future<ApiResponse<dynamic>> Function(String endpoint) onGet;

  _FakeProfileApiClient(this.onGet);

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

class _StubProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  int refreshCalls = 0;

  _StubProfileNotifier(this.initial);

  @override
  ProfileState build() => initial;

  @override
  Future<void> refreshProfile() async {
    refreshCalls++;
  }
}

class _StubReminderNotifier extends ReminderNotifier {
  final ReminderState initial;
  int toggleCalls = 0;
  int permissionCalls = 0;

  _StubReminderNotifier(this.initial);

  @override
  ReminderState build() => initial;

  @override
  Future<void> toggleSlot(String id) async {
    toggleCalls++;
    state = state.copyWith(
      slots: state.slots
          .map((s) => s.id == id ? s.copyWith(enabled: !s.enabled) : s)
          .toList(),
    );
  }

  @override
  Future<void> ensurePermission() async {
    permissionCalls++;
    state = state.copyWith(permissionGranted: true);
  }
}

/// [level] null stands for a level that could not be loaded.
class _StubLevelNotifier extends LevelNotifier {
  final LevelState? level;
  _StubLevelNotifier(this.level);

  @override
  Future<LevelState> build() async =>
      level ?? (throw Exception('level unavailable'));
}

ProfileState buildLoadedProfileState({
  String fullName = 'Nguyễn Minh',
  int dailyGoalMl = 2350,
  int coins = 1240,
}) {
  return ProfileState(
    userName: 'minh_nguyen',
    fullName: fullName,
    userEmail: 'minh@example.com',
    selectedAvatar: 'giot_nuoc',
    dailyGoalMl: dailyGoalMl,
    currentLevel: 7,
    currentStreak: 12,
    longestStreak: 21,
    createdAt: '2026-01-15T08:00:00Z',
    gender: 'male',
    age: 28,
    height: 172,
    weight: 68,
    activityLevel: 'moderate',
    jobType: 'office',
    healthConditions: const ['none'],
    coffeeCupsPerDay: 1,
    alcoholUnitsPerDay: 0,
    isLoaded: true,
    coins: coins,
    ownedAvatars: const ['dong_chay'],
  );
}

ReminderState buildSampleReminderState({
  bool permissionGranted = true,
  List<ReminderSlot>? slots,
}) {
  return ReminderState(
    slots: slots ??
        const [
          ReminderSlot(
            id: 'slot_1',
            hour: 8,
            minute: 30,
            enabled: true,
            tone: ReminderTone.friendly,
          ),
          ReminderSlot(
            id: 'slot_2',
            hour: 14,
            minute: 0,
            enabled: true,
            tone: ReminderTone.gentle,
          ),
        ],
    permissionGranted: permissionGranted,
    loading: false,
  );
}

Widget _buildProfileHarness({
  required ProfileNotifier profileNotifier,
  ReminderNotifier? reminderNotifier,
  LevelState? level = const LevelState(
    currentLevel: 7,
    currentXP: 420,
    nextLevelXP: 1150,
  ),
  double textScale = 1.0,
  bool disableAnimations = true,
  bool openReminders = false,
}) {
  return ProviderScope(
    overrides: [
      levelNotifierProvider.overrideWith(() => _StubLevelNotifier(level)),
      framesOverride(),
      profileNotifierProvider.overrideWith(() => profileNotifier),
      reminderProvider.overrideWith(
        () =>
            reminderNotifier ??
            _StubReminderNotifier(buildSampleReminderState()),
      ),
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
      home: ProfileScreenRedesign(openReminders: openReminders),
    ),
  );
}

void main() {
  testWidgets(
      'responsive matrix across 4 sizes and 3 text scales (no overflow)',
      (tester) async {
    await expectResponsiveMatrix(
      tester,
      builder: (scale) => _buildProfileHarness(
        profileNotifier: _StubProfileNotifier(buildLoadedProfileState()),
        textScale: scale,
      ),
      verify: (tester, size, scale) async {
        expect(find.text('Hồ sơ'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Mục tiêu mỗi ngày'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Mục tiêu mỗi ngày'), findsOneWidget);
      },
    );
  });

  testWidgets(
      'real JSON through real ProfileNotifier populates Profile and omits false claims',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final api = _FakeProfileApiClient((endpoint) async {
      return ApiResponse<dynamic>(
        data: buildRealProfileJson(),
        statusCode: 200,
        message: 'ok',
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          framesOverride(worn: AvatarFrameStyle.koi),
          levelNotifierProvider.overrideWith(
            () => _StubLevelNotifier(
              const LevelState(
                currentLevel: 7,
                currentXP: 420,
                nextLevelXP: 1150,
              ),
            ),
          ),
          reminderProvider.overrideWith(
            () => _StubReminderNotifier(buildSampleReminderState()),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const ProfileScreenRedesign(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Real data rendered
    expect(find.text('Nguyễn Minh'), findsOneWidget);
    expect(
      tester.widget<AvatarFrame>(find.byType(AvatarFrame)).frame,
      AvatarFrameStyle.koi,
    );
    expect(find.text('2.350'), findsOneWidget);
    expect(find.text('Xem cách tính'), findsOneWidget);
    expect(find.text('Thông tin cơ thể'), findsOneWidget);
    expect(find.text('68 kg, 172 cm'), findsOneWidget);

    // Removed false claims / fake themes / English labels
    expect(find.textContaining('AI điều chỉnh'), findsNothing);
    expect(find.textContaining('Cập nhật 2 tuần trước'), findsNothing);
    expect(find.textContaining('Climate zone'), findsNothing);
    expect(find.textContaining('Ocean Night'), findsNothing);
    expect(find.textContaining('Themes'), findsNothing);
    expect(find.textContaining('DAILY GOAL'), findsNothing);
    expect(find.textContaining('Aqua Warrior'), findsNothing);

    // Formula explanation opens on tap
    await tester.tap(find.text('Xem cách tính'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ml'), findsWidgets);
  });

  testWidgets('asked for the reminders, it opens at the schedule', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildProfileHarness(
        profileNotifier: _StubProfileNotifier(buildLoadedProfileState()),
        openReminders: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Lịch nhắc nhở')).dy, lessThan(120));

    // Only once: afterwards the page scrolls and refreshes like any other.
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 2000),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ').hitTestable(), findsOneWidget);
  });

  testWidgets('XP is the server\'s progress inside the level, or left out',
      (tester) async {
    await tester.pumpWidget(
      _buildProfileHarness(
        profileNotifier: _StubProfileNotifier(buildLoadedProfileState()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('420 / 1.150 XP'), findsOneWidget);
    expect(find.text('Chiến binh nước'), findsNothing);
    expect(find.text('Người uống đều'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      _buildProfileHarness(
        profileNotifier: _StubProfileNotifier(buildLoadedProfileState()),
        level: null,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cấp 7, Người uống đều'), findsOneWidget);
    expect(find.textContaining(' XP'), findsNothing);
  });

  testWidgets(
      'loading hides defaults (no Aqua Warrior / 2000 ml) and error shows retry',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Loading state
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('profile_loading'),
        child: _buildProfileHarness(
          profileNotifier: _StubProfileNotifier(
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
    expect(find.text('Aqua Warrior'), findsNothing);
    expect(find.text('2.000'), findsNothing);
    expect(find.text('2000'), findsNothing);
    expect(find.text('0 xu'), findsNothing);

    // Error state + retry
    final failedNotifier = _StubProfileNotifier(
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
        key: const ValueKey('profile_error'),
        child: _buildProfileHarness(profileNotifier: failedNotifier),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Không tải được hồ sơ'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(failedNotifier.refreshCalls, 1);
  });

  testWidgets(
      'permission-off banner, reminder toggle, and delete confirmation gate work',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final reminderStub = _StubReminderNotifier(
      buildSampleReminderState(permissionGranted: false),
    );
    await tester.pumpWidget(
      _buildProfileHarness(
        profileNotifier: _StubProfileNotifier(buildLoadedProfileState()),
        reminderNotifier: reminderStub,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Bật thông báo'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Bật thông báo'));
    await tester.pump();
    expect(find.text('Bật thông báo'), findsOneWidget);
    await tester.tap(find.text('Bật thông báo'));
    await tester.pump();
    expect(reminderStub.permissionCalls, 1);

    // Delete account keeps typing confirmation ("XOÁ")
    await tester.scrollUntilVisible(
      find.text('Xóa tài khoản'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Xóa tài khoản'));
    await tester.pump();
    await tester.tap(find.text('Xóa tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Xóa tài khoản vĩnh viễn?'), findsOneWidget);
    expect(find.text('Nhập XOÁ để xác nhận'), findsOneWidget);
    await tester.tap(find.text('Giữ tài khoản'));
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion schedules zero repeating animations',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('rm_profile_loading'),
        child: _buildProfileHarness(
          profileNotifier: _StubProfileNotifier(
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

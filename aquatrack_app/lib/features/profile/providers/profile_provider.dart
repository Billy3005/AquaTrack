import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../shared/storage/hive_storage_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/di/app_providers.dart';
import '../../../core/models/user.dart';
import '../../../core/providers/user_stats_provider.dart';

part 'profile_provider.g.dart';

/// Profile state class
class ProfileState {
  final String userName;
  // Human-entered display name (full_name). Distinct from the auto-derived
  // username; preferred for the profile header. May be empty.
  final String fullName;
  // Account email, shown on the profile header.
  final String userEmail;
  final String selectedAvatar;
  final int dailyGoalMl;
  final bool notificationsEnabled;
  final String selectedTheme;
  final bool soundEnabled;
  final String language;
  // Level & XP system
  final int currentLevel;
  final int totalXP;
  final int maxXP; // Computed based on level
  final int currentStreak;
  final int longestStreak;
  // Statistics
  final int totalLogsCount;
  final int totalVolumeMl;
  final String createdAt;
  // Body information
  final String? gender;
  final int? age;
  final int? height; // cm
  final double? weight; // kg
  final String? activityLevel;
  final String? jobType;
  final List<String>? healthConditions;
  final int? coffeeCupsPerDay;
  final int? alcoholUnitsPerDay;
  final String? veggieIntake;
  // True once the real account data has arrived; false while the values are
  // placeholders or the reduced offline copy, which must not be saved back.
  final bool isLoaded;
  // True when both backend and local cache failed to supply account data.
  final bool loadFailed;
  // Computed properties
  final int coins; // Real spendable coin balance from backend
  // Avatars bought with coins (level/streak unlocks are derived, not listed).
  final List<String> ownedAvatars;

  const ProfileState({
    required this.userName,
    this.fullName = '',
    this.userEmail = '',
    required this.selectedAvatar,
    required this.dailyGoalMl,
    this.notificationsEnabled = true,
    this.selectedTheme = 'dark',
    this.soundEnabled = true,
    this.language = 'vi',
    // Level system defaults
    this.currentLevel = 1,
    this.totalXP = 0,
    this.maxXP = 2000,
    this.currentStreak = 0,
    this.longestStreak = 0,
    // Statistics defaults
    this.totalLogsCount = 0,
    this.totalVolumeMl = 0,
    this.createdAt = '',
    // Body information defaults
    this.gender,
    this.age,
    this.height,
    this.weight,
    this.activityLevel,
    this.jobType,
    this.healthConditions,
    this.coffeeCupsPerDay,
    this.alcoholUnitsPerDay,
    this.veggieIntake,
    this.isLoaded = false,
    this.loadFailed = false,
    this.coins = 0,
    this.ownedAvatars = const [],
  });

  ProfileState copyWith({
    String? userName,
    String? fullName,
    String? userEmail,
    String? selectedAvatar,
    int? dailyGoalMl,
    bool? notificationsEnabled,
    String? selectedTheme,
    bool? soundEnabled,
    String? language,
    int? currentLevel,
    int? totalXP,
    int? maxXP,
    int? currentStreak,
    int? longestStreak,
    int? totalLogsCount,
    int? totalVolumeMl,
    String? createdAt,
    String? gender,
    int? age,
    int? height,
    double? weight,
    String? activityLevel,
    String? jobType,
    List<String>? healthConditions,
    int? coffeeCupsPerDay,
    int? alcoholUnitsPerDay,
    String? veggieIntake,
    bool? isLoaded,
    bool? loadFailed,
    int? coins,
    List<String>? ownedAvatars,
  }) {
    return ProfileState(
      userName: userName ?? this.userName,
      fullName: fullName ?? this.fullName,
      userEmail: userEmail ?? this.userEmail,
      selectedAvatar: selectedAvatar ?? this.selectedAvatar,
      dailyGoalMl: dailyGoalMl ?? this.dailyGoalMl,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      selectedTheme: selectedTheme ?? this.selectedTheme,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      language: language ?? this.language,
      currentLevel: currentLevel ?? this.currentLevel,
      totalXP: totalXP ?? this.totalXP,
      maxXP: maxXP ?? this.maxXP,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      totalLogsCount: totalLogsCount ?? this.totalLogsCount,
      totalVolumeMl: totalVolumeMl ?? this.totalVolumeMl,
      createdAt: createdAt ?? this.createdAt,
      gender: gender ?? this.gender,
      age: age ?? this.age,
      height: height ?? this.height,
      weight: weight ?? this.weight,
      activityLevel: activityLevel ?? this.activityLevel,
      jobType: jobType ?? this.jobType,
      healthConditions: healthConditions ?? this.healthConditions,
      coffeeCupsPerDay: coffeeCupsPerDay ?? this.coffeeCupsPerDay,
      alcoholUnitsPerDay: alcoholUnitsPerDay ?? this.alcoholUnitsPerDay,
      veggieIntake: veggieIntake ?? this.veggieIntake,
      isLoaded: isLoaded ?? this.isLoaded,
      loadFailed: loadFailed ?? this.loadFailed,
      coins: coins ?? this.coins,
      ownedAvatars: ownedAvatars ?? this.ownedAvatars,
    );
  }

  // Computed properties for UI display
  /// Name shown on the profile header. Prefers the human-entered full_name,
  /// falling back to the (auto-derived) username.
  String get displayName {
    final fn = fullName.trim();
    return fn.isNotEmpty ? fn : userName;
  }

  /// Format total volume as liters (e.g., "284L")
  String get totalVolumeLiters {
    if (totalVolumeMl == 0) return '0L';
    final liters = totalVolumeMl / 1000;
    return '${liters.toStringAsFixed(0)}L';
  }

  /// Calculate days since joined
  int get daysSinceJoined {
    if (createdAt.isEmpty) return 0;
    try {
      final createdDate = DateTime.parse(createdAt);
      final now = DateTime.now();
      return now.difference(createdDate).inDays +
          1; // +1 because counting day 1
    } catch (e) {
      return 0;
    }
  }

  /// Format level display (e.g., "LV 7")
  String get levelDisplay => 'LV $currentLevel';

  /// Format XP progress (e.g., "1240 / 2000 XP")
  String get xpProgressDisplay => '$totalXP / $maxXP XP';

  /// Calculate XP progress percentage (0-100)
  double get xpProgress =>
      maxXP > 0 ? (totalXP / maxXP * 100).clamp(0, 100) : 0;

  /// Format coins display (e.g., "1.2K" for 1240)
  String get coinsDisplay {
    if (coins < 1000) return coins.toString();
    final k = coins / 1000;
    return '${k.toStringAsFixed(1)}K';
  }

  // Body information computed properties
  /// Format weight and height display (e.g., "62 kg, 168 cm")
  String get weightHeightDisplay {
    final weightStr = weight?.toStringAsFixed(0) ?? '--';
    final heightStr = height?.toString() ?? '--';
    return '$weightStr kg, $heightStr cm';
  }

  /// Format gender and age display (e.g., "Nam, 28 tuổi")
  String get genderAgeDisplay {
    final genderStr = _formatGender(gender);
    final ageStr = age != null ? '$age tuổi' : '--';
    return '$genderStr, $ageStr';
  }

  /// Format activity level display (e.g., "Vừa phải")
  String get activityLevelDisplay {
    return _formatActivityLevel(activityLevel);
  }

  /// Format job type display (e.g., "Văn phòng")
  String get jobTypeDisplay {
    return _formatJobType(jobType);
  }

  /// Format health conditions display (e.g., "Không có", "Bệnh thận")
  String get healthConditionsDisplay {
    if (healthConditions == null || healthConditions!.isEmpty) {
      return 'Không có';
    }
    final labels = <String>[];
    for (final raw in healthConditions!) {
      final key = raw.trim().toLowerCase();
      if (key.isEmpty || key == 'none') continue;
      final label = _formatHealthCondition(key);
      if (!labels.contains(label)) {
        labels.add(label);
      }
    }
    return labels.isEmpty ? 'Không có' : labels.join(', ');
  }

  /// Format coffee and alcohol display (e.g., "1 cốc cà phê, 0 đơn vị rượu")
  String get coffeealcoholDisplay {
    final coffeeStr = coffeeCupsPerDay?.toString() ?? '0';
    final alcoholStr = alcoholUnitsPerDay?.toString() ?? '0';
    return '$coffeeStr cốc cà phê, $alcoholStr đơn vị rượu';
  }

  String _formatGender(String? gender) {
    if (gender == null) return '--';
    switch (gender.trim().toLowerCase()) {
      case 'male':
        return 'Nam';
      case 'female':
        return 'Nữ';
      case 'other':
        return 'Khác';
      default:
        return '--';
    }
  }

  String _formatActivityLevel(String? level) {
    if (level == null) return '--';
    switch (level.trim().toLowerCase()) {
      case 'sedentary':
        return 'Ít vận động';
      case 'light':
        return 'Nhẹ nhàng';
      case 'moderate':
        return 'Vừa phải';
      case 'active':
        return 'Năng động';
      case 'athlete':
      case 'very_active':
        return 'Rất năng động';
      default:
        return '--';
    }
  }

  String _formatJobType(String? jobType) {
    if (jobType == null) return '--';
    switch (jobType.trim().toLowerCase()) {
      case 'office':
        return 'Văn phòng';
      case 'mixed':
        return 'Hỗn hợp';
      case 'field':
      case 'outdoor':
        return 'Ngoài trời';
      case 'manual':
        return 'Tay chân';
      case 'sport':
        return 'Thể thao chuyên nghiệp';
      default:
        return '--';
    }
  }

  String _formatHealthCondition(String condition) {
    switch (condition) {
      case 'none':
        return 'Không có';
      case 'diabetes':
        return 'Tiểu đường';
      case 'hypertension':
        return 'Cao huyết áp';
      case 'kidney':
      case 'neurological':
        return 'Bệnh thận';
      case 'heart':
        return 'Tim mạch';
      case 'pregnant':
        return 'Đang mang thai';
      case 'lactating':
        return 'Đang cho con bú';
      case 'gout':
        return 'Gout';
      default:
        return condition;
    }
  }
}

/// Profile provider for user settings and preferences
@riverpod
class ProfileNotifier extends _$ProfileNotifier {
  @override
  ProfileState build() {
    Future.microtask(_loadProfile);
    return const ProfileState(
      userName: '',
      selectedAvatar: 'giot_nuoc',
      dailyGoalMl: 0,
      currentLevel: 1,
      totalXP: 0,
      maxXP: 1000,
      currentStreak: 0,
      longestStreak: 0,
      totalLogsCount: 0,
      totalVolumeMl: 0,
      createdAt: '',
      isLoaded: false,
      loadFailed: false,
      coins: 0,
    );
  }

  /// Fetch fresh user data from backend API
  Future<Map<String, dynamic>?> _fetchUserDataFromBackend() async {
    try {
      final apiService = ref.read(apiClientProvider);
      final response = await apiService.get('/users/profile');

      if (response.statusCode == 200 && response.data is Map) {
        final userData = Map<String, dynamic>.from(response.data as Map);
        try {
          final authService = AuthService();
          await authService.storeUserData(userData);
        } catch (_) {
          // Local cache write is best-effort (and unavailable in unit tests).
        }
        return userData;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Load profile from backend with cached fallback. Sets `loadFailed: true`
  /// when neither backend nor local cache supplies account data.
  Future<void> _loadProfile() async {
    if (state.loadFailed) {
      state = state.copyWith(loadFailed: false);
    }
    try {
      Map<String, dynamic>? userData = await _fetchUserDataFromBackend();

      if (userData == null) {
        try {
          final authService = AuthService();
          userData = await authService.getUserData();
        } catch (_) {
          userData = null;
        }
      }

      if (userData != null) {
        try {
          final user = User.fromJson(userData);
          final level = user.level;
          final totalXP = user.totalXp;
          final maxXP = _calculateMaxXPForLevel(level);

          state = ProfileState(
            userName: user.username ?? user.email.split('@')[0],
            fullName: user.fullName ?? '',
            userEmail: user.email,
            selectedAvatar: user.avatarId ?? 'giot_nuoc',
            dailyGoalMl: user.calculatedDailyGoalMl ?? user.dailyGoalMl,
            notificationsEnabled: user.notificationsEnabled,
            selectedTheme: user.themePreference,
            soundEnabled: user.soundEnabled,
            language: user.languagePreference,
            currentLevel: level,
            totalXP: totalXP,
            maxXP: maxXP,
            currentStreak: user.currentStreak ?? 0,
            longestStreak: user.longestStreak ?? 0,
            totalLogsCount: user.totalLogsCount ?? 0,
            totalVolumeMl: user.totalVolumeMl ?? 0,
            createdAt: user.createdAt.toIso8601String(),
            gender: user.gender,
            age: user.age,
            height: user.height,
            weight: user.weight,
            activityLevel: user.activityLevel,
            jobType: user.jobType,
            healthConditions: user.healthConditions,
            coffeeCupsPerDay: user.coffeeCupsPerDay,
            alcoholUnitsPerDay: user.alcoholUnitsPerDay,
            veggieIntake: userData['veggie_intake']?.toString(),
            isLoaded: true,
            loadFailed: false,
            coins: user.coins,
            ownedAvatars: _parseOwnedAvatars(userData),
          );

          await _saveProfile();
          return;
        } catch (_) {
          try {
            final parsedLevel = (userData['current_level'] as num?)?.toInt() ??
                (userData['level'] as num?)?.toInt() ??
                1;
            state = ProfileState(
              userName: userData['username']?.toString() ??
                  userData['email']?.toString().split('@')[0] ??
                  '',
              fullName: userData['full_name']?.toString() ?? '',
              userEmail: userData['email']?.toString() ?? '',
              selectedAvatar: userData['avatar_id']?.toString() ?? 'giot_nuoc',
              dailyGoalMl:
                  (userData['calculated_daily_goal_ml'] as num?)?.toInt() ??
                      (userData['daily_goal_ml'] as num?)?.toInt() ??
                      2000,
              notificationsEnabled:
                  userData['notifications_enabled'] as bool? ?? true,
              selectedTheme: userData['theme_preference']?.toString() ?? 'dark',
              soundEnabled: userData['sound_enabled'] as bool? ?? true,
              language: userData['language_preference']?.toString() ?? 'vi',
              currentLevel: parsedLevel,
              totalXP: (userData['total_xp'] as num?)?.toInt() ?? 0,
              maxXP: _calculateMaxXPForLevel(parsedLevel),
              currentStreak: (userData['current_streak'] as num?)?.toInt() ?? 0,
              longestStreak: (userData['longest_streak'] as num?)?.toInt() ?? 0,
              totalLogsCount:
                  (userData['total_logs_count'] as num?)?.toInt() ?? 0,
              totalVolumeMl:
                  (userData['total_volume_ml'] as num?)?.toInt() ?? 0,
              createdAt: userData['created_at']?.toString() ?? '',
              gender: userData['gender']?.toString(),
              age: (userData['age'] as num?)?.toInt(),
              height: (userData['height'] as num?)?.toInt(),
              weight: (userData['weight'] as num?)?.toDouble(),
              activityLevel: userData['activity_level']?.toString(),
              jobType: userData['job_type']?.toString(),
              healthConditions: userData['health_conditions'] != null
                  ? List<String>.from(userData['health_conditions'] as List)
                  : null,
              coffeeCupsPerDay:
                  (userData['coffee_cups_per_day'] as num?)?.toInt(),
              alcoholUnitsPerDay:
                  (userData['alcohol_units_per_day'] as num?)?.toInt(),
              veggieIntake: userData['veggie_intake']?.toString(),
              isLoaded: true,
              loadFailed: false,
              coins: (userData['coins'] as num?)?.toInt() ?? 0,
              ownedAvatars: _parseOwnedAvatars(userData),
            );

            await _saveProfile();
            return;
          } catch (_) {
            // Fall through to cache / error state.
          }
        }
      }

      // Fallback to local storage if no backend data.
      try {
        final storage = HiveStorageService.instance;
        final profileData = await storage.loadSetting<Map>('user_profile');

        if (profileData != null) {
          final data = Map<String, dynamic>.from(profileData);
          state = ProfileState(
            userName: data['userName']?.toString() ?? '',
            fullName: data['fullName']?.toString() ?? '',
            userEmail: data['userEmail']?.toString() ?? '',
            selectedAvatar: data['selectedAvatar']?.toString() ?? 'giot_nuoc',
            dailyGoalMl: (data['dailyGoalMl'] as num?)?.toInt() ?? 0,
            notificationsEnabled: data['notificationsEnabled'] as bool? ?? true,
            selectedTheme: data['selectedTheme']?.toString() ?? 'dark',
            soundEnabled: data['soundEnabled'] as bool? ?? true,
            language: data['language']?.toString() ?? 'vi',
            isLoaded: false,
            loadFailed: false,
          );
          return;
        }
      } catch (_) {
        // Storage unavailable.
      }

      // Both backend and local cache have nothing.
      state = state.copyWith(isLoaded: false, loadFailed: true);
    } catch (_) {
      state = state.copyWith(isLoaded: false, loadFailed: true);
    }
  }

  /// Save profile to storage
  Future<void> _saveProfile() async {
    try {
      final storage = HiveStorageService.instance;
      await storage.saveSetting('user_profile', {
        'userName': state.userName,
        'fullName': state.fullName,
        'userEmail': state.userEmail,
        'selectedAvatar': state.selectedAvatar,
        'dailyGoalMl': state.dailyGoalMl,
        'notificationsEnabled': state.notificationsEnabled,
        'selectedTheme': state.selectedTheme,
        'soundEnabled': state.soundEnabled,
        'language': state.language,
      });
    } catch (_) {
      // Best-effort local persistence.
    }
  }

  /// Update user name
  Future<void> updateUserName(String name) async {
    state = state.copyWith(userName: name);
    await _saveProfile();
  }

  /// Parse the coin-purchased avatar ids from a backend user payload.
  List<String> _parseOwnedAvatars(Map<String, dynamic> data) {
    final raw = data['owned_avatars'];
    if (raw is List) return raw.map((e) => e.toString()).toList();
    return const [];
  }

  /// Equip an avatar. Optimistic UI, persisted to the backend; rolls back on
  /// failure (e.g. equipping an un-owned avatar is rejected server-side).
  Future<void> updateAvatar(String avatarId) async {
    final previous = state.selectedAvatar;
    if (previous == avatarId) return;

    state = state.copyWith(selectedAvatar: avatarId);
    await _saveProfile();

    try {
      final apiService = ref.read(apiClientProvider);
      final response = await apiService.put(
        '/users/profile',
        data: {'avatar_id': avatarId},
      );
      if (response.statusCode != 200) {
        throw Exception('Equip failed: ${response.statusCode}');
      }
    } catch (e) {
      // Roll back to the previously equipped avatar.
      state = state.copyWith(selectedAvatar: previous);
      await _saveProfile();
      rethrow;
    }
  }

  /// Buy a coin-unlock avatar. On success the backend returns the new coin
  /// balance and ownership list, which we apply locally.
  Future<void> purchaseAvatar(String avatarId) async {
    final apiService = ref.read(apiClientProvider);
    final response = await apiService.post('/avatars/$avatarId/purchase');

    final data = response.data;
    if (response.statusCode == 200 && data is Map) {
      state = state.copyWith(
        coins: data['coins'] as int? ?? state.coins,
        ownedAvatars: (data['owned_avatars'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            state.ownedAvatars,
      );
      await _saveProfile();
    } else {
      throw Exception('Mua thất bại (${response.statusCode})');
    }
  }

  /// Buy a one-time Streak Freeze (ADR 0004). Backend deducts coins and returns
  /// the new balance, which we apply locally. Throws on failure (already owned
  /// or insufficient coins) so the caller can surface the message.
  Future<void> purchaseStreakFreeze() async {
    final apiService = ref.read(apiClientProvider);
    final response = await apiService.post('/shop/streak-freeze/purchase');

    final data = response.data;
    if (response.statusCode == 200 && data is Map) {
      state = state.copyWith(coins: data['coins'] as int? ?? state.coins);
      await _saveProfile();
    } else {
      throw Exception('Mua thất bại (${response.statusCode})');
    }
  }

  /// Daily goal is computed-only via Water Formula
  /// Cannot be manually updated - use backend profile sync instead

  /// Update notifications setting
  Future<void> updateNotifications(bool enabled) async {
    state = state.copyWith(notificationsEnabled: enabled);
    await _saveProfile();
  }

  /// Update theme setting
  Future<void> updateTheme(String theme) async {
    state = state.copyWith(selectedTheme: theme);
    await _saveProfile();
  }

  /// Update sound setting
  Future<void> updateSound(bool enabled) async {
    state = state.copyWith(soundEnabled: enabled);
    await _saveProfile();
  }

  /// Update language setting
  Future<void> updateLanguage(String language) async {
    state = state.copyWith(language: language);
    await _saveProfile();
  }

  /// Refresh profile data from backend (call after onboarding completion)
  Future<void> refreshProfile() async {
    await _loadProfile();
  }

  /// Update body information (body profile editing)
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
    final updateData = <String, dynamic>{};
    if (gender != null) updateData['gender'] = gender;
    if (age != null) updateData['age'] = age;
    if (height != null) updateData['height'] = height;
    if (weight != null) updateData['weight'] = weight;
    if (activityLevel != null) updateData['activity_level'] = activityLevel;
    if (jobType != null) updateData['job_type'] = jobType;
    if (healthConditions != null) {
      updateData['health_conditions'] = healthConditions;
    }
    if (veggieIntake != null) updateData['veggie_intake'] = veggieIntake;
    if (coffeeCupsPerDay != null) {
      updateData['coffee_cups_per_day'] = coffeeCupsPerDay;
    }
    if (alcoholUnitsPerDay != null) {
      updateData['alcohol_units_per_day'] = alcoholUnitsPerDay;
    }

    final apiService = ref.read(apiClientProvider);
    final response = await apiService.put('/users/profile', data: updateData);

    if (response.statusCode == 200 && response.data != null) {
      await refreshProfile();
      // Home reads its goal from here and would keep showing the old one.
      ref.invalidate(userStatsProvider);
    } else {
      throw Exception('Failed to update body info: ${response.statusCode}');
    }
  }

  /// Calculate max XP required for a level (progression system)
  int _calculateMaxXPForLevel(int level) {
    // Progressive XP requirements: Level 1: 1000, Level 2: 1500, Level 3: 2000, etc.
    return 1000 + ((level - 1) * 500);
  }
}

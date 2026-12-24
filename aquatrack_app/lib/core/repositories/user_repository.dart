import '../models/user.dart';
import '../network/api_client.dart';
import '../network/default_api_client.dart';
import '../utils/logger.dart';

/// Repository for user profile management
class UserRepository {
  static const String _tag = 'UserRepository';

  final ApiClient _apiService;

  UserRepository({ApiClient? apiClient})
      : _apiService = apiClient ?? defaultApiClient;

  /// Get current user profile
  Future<User> getProfile() async {
    AppLogger.info(_tag, 'Fetching user profile');

    try {
      final response = await _apiService.get<User>(
        '/users/profile',
        fromJson: (json) => User.fromJson(json as Map<String, dynamic>),
      );

      if (response.data != null) {
        AppLogger.info(_tag, 'Profile fetched successfully');
        return response.data!;
      } else {
        throw Exception('Profile response data is null');
      }
    } catch (e) {
      AppLogger.error(_tag, 'Failed to fetch profile', e);
      rethrow;
    }
  }

  /// Update user profile
  Future<User> updateProfile(Map<String, dynamic> profileData) async {
    AppLogger.info(_tag, 'Updating user profile');

    try {
      final response = await _apiService.put<User>(
        '/users/profile',
        data: profileData,
        fromJson: (json) => User.fromJson(json as Map<String, dynamic>),
      );

      if (response.data != null) {
        AppLogger.info(_tag, 'Profile updated successfully');
        return response.data!;
      } else {
        throw Exception('Profile update response data is null');
      }
    } catch (e) {
      AppLogger.error(_tag, 'Failed to update profile', e);
      rethrow;
    }
  }

  /// Permanently delete the signed-in account and all of its data.
  ///
  /// Irreversible. The server removes the account plus every row attached to
  /// it, so there is nothing to restore afterwards and no reactivation path.
  /// Callers must confirm with the user before calling this.
  Future<void> deleteAccount() async {
    AppLogger.info(_tag, 'Deleting account permanently');

    try {
      await _apiService.delete<void>('/users/account');
      AppLogger.info(_tag, 'Account deleted');
    } catch (e) {
      AppLogger.error(_tag, 'Failed to delete account', e);
      rethrow;
    }
  }

  /// Get user stats
  Future<UserStats> getUserStats() async {
    AppLogger.info(_tag, 'Fetching user stats');

    try {
      final response = await _apiService.get<UserStats>(
        '/users/stats',
        fromJson: (json) => UserStats.fromJson(json as Map<String, dynamic>),
      );

      if (response.data != null) {
        AppLogger.info(_tag, 'User stats fetched successfully');
        return response.data!;
      } else {
        throw Exception('User stats response data is null');
      }
    } catch (e) {
      AppLogger.error(_tag, 'Failed to fetch user stats', e);
      rethrow;
    }
  }
}

/// User stats model
class UserStats {
  final int currentLevel;
  final int totalXp;
  final int currentStreak;
  final int longestStreak;
  final int totalLogsCount;
  final int totalVolumeMl;
  final double totalVolumeLiters;

  const UserStats({
    required this.currentLevel,
    required this.totalXp,
    required this.currentStreak,
    required this.longestStreak,
    required this.totalLogsCount,
    required this.totalVolumeMl,
    required this.totalVolumeLiters,
  });

  factory UserStats.fromJson(Map<String, dynamic> json) {
    return UserStats(
      currentLevel: json['current_level'] as int,
      totalXp: json['total_xp'] as int,
      currentStreak: json['current_streak'] as int,
      longestStreak: json['longest_streak'] as int,
      totalLogsCount: json['total_logs_count'] as int,
      totalVolumeMl: json['total_volume_ml'] as int,
      totalVolumeLiters: (json['total_volume_liters'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'current_level': currentLevel,
      'total_xp': totalXp,
      'current_streak': currentStreak,
      'longest_streak': longestStreak,
      'total_logs_count': totalLogsCount,
      'total_volume_ml': totalVolumeMl,
      'total_volume_liters': totalVolumeLiters,
    };
  }
}

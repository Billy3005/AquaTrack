import '../network/api_client.dart';
import '../network/default_api_client.dart';
import '../utils/logger.dart';

/// Repository for level and achievement API calls
class LevelRepository {
  static const String _tag = 'LevelRepository';

  final ApiClient _apiService;

  LevelRepository({ApiClient? apiClient})
      : _apiService = apiClient ?? defaultApiClient;

  /// Get current level and XP information
  Future<LevelApiResponse<LevelInfo>> getCurrentLevel() async {
    AppLogger.info(_tag, 'Getting current level info');

    try {
      final response = await _apiService.get<Map<String, dynamic>>(
        '/levels/current',
        fromJson: (json) => json as Map<String, dynamic>,
      );

      if (response.data == null) {
        throw Exception('No data received from API');
      }

      final levelInfo = LevelInfo.fromJson(response.data!);
      return LevelApiResponse.success(levelInfo);
    } catch (e) {
      AppLogger.error(_tag, 'Failed to get current level', e);
      return LevelApiResponse.error('Failed to load level info: $e');
    }
  }

  /// Get all achievements with progress
  Future<LevelApiResponse<List<AchievementProgress>>> getAchievements() async {
    AppLogger.info(_tag, 'Getting achievements');

    try {
      final response = await _apiService.get<List<dynamic>>(
        '/levels/achievements',
        fromJson: (json) => json as List<dynamic>,
      );

      if (response.data == null) {
        throw Exception('No data received from API');
      }

      final achievements = response.data!
          .map((item) => AchievementProgress.fromJson(item))
          .toList();
      return LevelApiResponse.success(achievements);
    } catch (e) {
      AppLogger.error(_tag, 'Failed to get achievements', e);
      return LevelApiResponse.error('Failed to load achievements: $e');
    }
  }

  /// Claim achievement rewards
  Future<LevelApiResponse<ClaimRewardResponse>> claimAchievement(
    String achievementId,
  ) async {
    AppLogger.info(_tag, 'Claiming achievement: $achievementId');

    try {
      final response = await _apiService.post<Map<String, dynamic>>(
        '/levels/achievements/$achievementId/claim',
        data: {},
        fromJson: (json) => json as Map<String, dynamic>,
      );

      if (response.data == null) {
        throw Exception('No data received from API');
      }

      final claimResponse = ClaimRewardResponse.fromJson(response.data!);
      return LevelApiResponse.success(claimResponse);
    } catch (e) {
      AppLogger.error(_tag, 'Failed to claim achievement', e);
      return LevelApiResponse.error('Failed to claim achievement: $e');
    }
  }
}

/// Generic API response wrapper for level data
class LevelApiResponse<T> {
  final bool isSuccess;
  final T? data;
  final String? error;

  const LevelApiResponse._({required this.isSuccess, this.data, this.error});

  factory LevelApiResponse.success(T data) =>
      LevelApiResponse._(isSuccess: true, data: data);

  factory LevelApiResponse.error(String error) =>
      LevelApiResponse._(isSuccess: false, error: error);
}

/// Level info API response model
class LevelInfo {
  final int currentLevel;
  final int currentXP;
  final int xpForNextLevel;
  final int xpToNextLevel;
  final double levelProgressPercentage;
  final int totalXPEarned;

  const LevelInfo({
    required this.currentLevel,
    required this.currentXP,
    required this.xpForNextLevel,
    required this.xpToNextLevel,
    required this.levelProgressPercentage,
    required this.totalXPEarned,
  });

  factory LevelInfo.fromJson(Map<String, dynamic> json) {
    return LevelInfo(
      currentLevel: json['current_level'] ?? 1,
      currentXP: json['current_xp'] ?? 0,
      xpForNextLevel: json['xp_for_next_level'] ?? 100,
      xpToNextLevel: json['xp_to_next_level'] ?? 100,
      levelProgressPercentage:
          (json['level_progress_percentage'] ?? 0).toDouble(),
      totalXPEarned: json['total_xp_earned'] ?? 0,
    );
  }
}

/// Achievement progress API response model
class AchievementProgress {
  final String id;
  final String title;
  final String description;
  final String icon;
  final String type;
  final String rarity;
  final int currentValue;
  final int requiredValue;
  final int progressPercentage;
  final bool isUnlocked;
  final bool isClaimed;
  final int xpReward;
  final String? unlockAvatarId;

  const AchievementProgress({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.type,
    required this.rarity,
    required this.currentValue,
    required this.requiredValue,
    required this.progressPercentage,
    required this.isUnlocked,
    required this.isClaimed,
    required this.xpReward,
    this.unlockAvatarId,
  });

  factory AchievementProgress.fromJson(Map<String, dynamic> json) {
    return AchievementProgress(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      icon: json['icon'] ?? '',
      type: json['type'] ?? '',
      rarity: json['rarity'] ?? '',
      currentValue: json['current_value'] ?? 0,
      requiredValue: json['required_value'] ?? 0,
      progressPercentage: json['progress_percentage'] ?? 0,
      isUnlocked: json['is_unlocked'] ?? false,
      isClaimed: json['is_claimed'] ?? false,
      xpReward: json['xp_reward'] ?? 0,
      unlockAvatarId: json['unlock_avatar_id'],
    );
  }
}

/// Claim achievement reward response
class ClaimRewardResponse {
  final String message;
  final int xpReward;
  final String? unlockAvatarId;
  final String? unlockBadgeId;

  // Authoritative level state after the claim (from `level_progress`). Used to
  // patch levelNotifierProvider so the XP bar advances and a level-up that the
  // claim triggered fires the celebration. Null only on legacy/short responses.
  final int? currentLevel;
  final int? currentXp;
  final int? xpForNextLevel;
  final int coinsAwarded;

  const ClaimRewardResponse({
    required this.message,
    required this.xpReward,
    this.unlockAvatarId,
    this.unlockBadgeId,
    this.currentLevel,
    this.currentXp,
    this.xpForNextLevel,
    this.coinsAwarded = 0,
  });

  factory ClaimRewardResponse.fromJson(Map<String, dynamic> json) {
    final progress = json['level_progress'] as Map<String, dynamic>?;
    return ClaimRewardResponse(
      message: json['message'] ?? '',
      xpReward: json['xp_reward'] ?? 0,
      unlockAvatarId: json['unlock_avatar_id'],
      unlockBadgeId: json['unlock_badge_id'],
      currentLevel: progress?['current_level'] as int?,
      currentXp: progress?['current_xp'] as int?,
      xpForNextLevel: progress?['xp_for_next_level'] as int?,
      coinsAwarded: progress?['coins_awarded'] as int? ?? 0,
    );
  }
}

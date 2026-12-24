import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/app_button.dart';
import '../../../shared/widgets/ui/app_empty_state.dart';
import '../../../shared/widgets/ui/app_level_bar.dart';
import '../../../shared/widgets/ui/app_section_header.dart';
import '../../../shared/widgets/ui/app_surface.dart';
import '../../avatars/data/avatar_catalog.dart';
import '../../avatars/widgets/aqua_avatar.dart' show AvatarBubble;
import '../providers/level_data_provider.dart';

/// Plain Vietnamese rank name for a given level (no English words).
String plainRankNameForLevel(int level) {
  if (level >= 50) return 'Thần nước';
  if (level >= 40) return 'Chuyên gia giữ nước';
  if (level >= 30) return 'Bậc thầy nước';
  if (level >= 20) return 'Cao thủ giữ nước';
  if (level >= 10) return 'Chiến binh nước';
  if (level >= 5) return 'Người uống nước đều đặn';
  return 'Tân binh';
}

/// Real coin reward earned when reaching [nextLevel], matching backend
/// `level_up_coins` in `app/core/leveling.py` (ADR 0008): `(N - 1) * 10`.
int coinsForReachingLevel(int nextLevel) {
  if (nextLevel <= 1) return 0;
  return (nextLevel - 1) * 10;
}

/// Formats integer XP/counts with Vietnamese dot thousands separators.
String formatLevelNumber(int value) {
  final raw = value.abs().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(raw[i]);
  }
  return value < 0 ? '-${buffer.toString()}' : buffer.toString();
}

/// Primary level progress surface containing the screen's single [AppLevelBar].
class LevelProgressCard extends StatelessWidget {
  final int currentLevel;
  final int currentXp;
  final int nextLevelXp;

  const LevelProgressCard({
    super.key,
    required this.currentLevel,
    required this.currentXp,
    required this.nextLevelXp,
  });

  @override
  Widget build(BuildContext context) {
    final remaining = (nextLevelXp - currentXp).clamp(0, nextLevelXp);
    final rankName = plainRankNameForLevel(currentLevel);

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rankName,
            style: AppTextStyles.headlineMedium,
            softWrap: true,
          ),
          const SizedBox(height: 4),
          Text(
            'Còn ${formatLevelNumber(remaining)} XP để lên cấp ${currentLevel + 1}.',
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
              fontFeatures: AppTextStyles.tabularFigures,
            ),
            softWrap: true,
          ),
          const SizedBox(height: AppSpacing.md),
          AppLevelBar(
            level: currentLevel,
            currentXp: currentXp,
            nextLevelXp: nextLevelXp,
          ),
        ],
      ),
    );
  }
}

/// Shows real rewards for the next level (coins from ADR 0008 + next level-gated
/// avatar from [kAvatarCatalog]) and a link to the full avatar collection.
class NextLevelRewardCard extends StatelessWidget {
  final int currentLevel;
  final VoidCallback onOpenCollection;

  const NextLevelRewardCard({
    super.key,
    required this.currentLevel,
    required this.onOpenCollection,
  });

  AquaAvatarSpec? _nextLevelAvatar() {
    final upcoming = kAvatarCatalog
        .where(
          (spec) =>
              spec.unlock.levelReq != null &&
              spec.unlock.levelReq! > currentLevel,
        )
        .toList()
      ..sort(
        (a, b) => a.unlock.levelReq!.compareTo(b.unlock.levelReq!),
      );
    return upcoming.isEmpty ? null : upcoming.first;
  }

  @override
  Widget build(BuildContext context) {
    final nextLevel = currentLevel + 1;
    final nextCoins = coinsForReachingLevel(nextLevel);
    final nextAvatar = _nextLevelAvatar();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Phần thưởng tiếp theo',
          trailing: AppButton.text(
            label: 'Bộ sưu tập',
            onPressed: onOpenCollection,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        AppSurface(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceLight,
                      borderRadius: AppRadius.surfaceAll,
                    ),
                    child: const Icon(
                      Icons.monetization_on_rounded,
                      color: AppColors.streakOrange,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nhận ${formatLevelNumber(nextCoins)} xu khi lên cấp $nextLevel',
                          style: AppTextStyles.titleMedium.copyWith(
                            fontFeatures: AppTextStyles.tabularFigures,
                          ),
                          softWrap: true,
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Cộng tự động ngay khi bạn đủ XP lên cấp.',
                          style: AppTextStyles.bodyMedium,
                          softWrap: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (nextAvatar != null) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Divider(height: 1, color: AppColors.borderColor),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    AvatarBubble(spec: nextAvatar, size: 48),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hình hài ${nextAvatar.name}',
                            style: AppTextStyles.titleMedium,
                            softWrap: true,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Mở khóa khi đạt cấp ${nextAvatar.unlock.levelReq}.',
                            style: AppTextStyles.bodyMedium,
                            softWrap: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Achievements list grouped by action priority: ready to claim, locked (in
/// progress), then claimed. Every state has an icon + plain Vietnamese label
/// so meaning never relies on colour alone.
class LevelAchievementsSection extends StatelessWidget {
  final LevelData levelData;
  final Set<String> claimingIds;
  final ValueChanged<LevelAchievement> onClaim;
  final VoidCallback onRetry;

  const LevelAchievementsSection({
    super.key,
    required this.levelData,
    required this.claimingIds,
    required this.onClaim,
    required this.onRetry,
  });

  static const Map<String, String> _domainLabels = {
    'streak': 'Chuỗi ngày',
    'volume': 'Lượng nước',
    'level': 'Cấp độ',
    'frequency': 'Tần suất',
    'daily_goal': 'Mục tiêu ngày',
    'quest': 'Nhiệm vụ',
    'coach': 'Trợ lý nước',
    'scan': 'Quét đồ uống',
    'social': 'Bạn bè',
  };

  @override
  Widget build(BuildContext context) {
    final claimable =
        levelData.achievements.where((a) => a.isClaimable).toList();
    final locked = levelData.achievements.where((a) => !a.isUnlocked).toList();
    final claimed = levelData.achievements.where((a) => a.isClaimed).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Thành tựu',
          trailingText: levelData.achievementsFailed
              ? null
              : '${levelData.unlockedCount} / ${levelData.totalCount} đã mở',
        ),
        const SizedBox(height: AppSpacing.sm),
        if (levelData.achievementsFailed)
          AppSurface(
            padding: const EdgeInsets.all(AppSpacing.md),
            borderColor: AppColors.error.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Không tải được danh sách thành tựu. Kiểm tra kết nối mạng rồi thử lại.',
                  style: AppTextStyles.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppButton.secondary(
                  label: 'Thử lại',
                  icon: Icons.refresh_rounded,
                  onPressed: onRetry,
                ),
              ],
            ),
          )
        else if (levelData.achievements.isEmpty)
          const AppEmptyState(
            icon: Icons.emoji_events_outlined,
            title: 'Chưa có thành tựu nào',
            message: 'Các cột mốc sẽ xuất hiện khi bạn bắt đầu ghi nhận nước.',
          )
        else ...[
          if (claimable.isNotEmpty) ...[
            _GroupLabel(
              title: 'Sẵn sàng nhận (${claimable.length})',
              color: AppColors.cyanLight,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final a in claimable) ...[
              _AchievementCard(
                achievement: a,
                domainLabel: _domainLabels[a.domain] ?? 'Thành tựu',
                claiming: claimingIds.contains(a.id),
                onClaim: () => onClaim(a),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            const SizedBox(height: AppSpacing.xs),
          ],
          if (locked.isNotEmpty) ...[
            _GroupLabel(
              title: 'Chưa mở khóa (${locked.length})',
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final a in locked) ...[
              _AchievementCard(
                achievement: a,
                domainLabel: _domainLabels[a.domain] ?? 'Thành tựu',
                claiming: false,
                onClaim: null,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            const SizedBox(height: AppSpacing.xs),
          ],
          if (claimed.isNotEmpty) ...[
            _GroupLabel(
              title: 'Đã nhận (${claimed.length})',
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final a in claimed) ...[
              _AchievementCard(
                achievement: a,
                domainLabel: _domainLabels[a.domain] ?? 'Thành tựu',
                claiming: false,
                onClaim: null,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ],
      ],
    );
  }
}

class _GroupLabel extends StatelessWidget {
  final String title;
  final Color color;

  const _GroupLabel({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: AppTextStyles.labelLarge.copyWith(color: color),
    );
  }
}

class _AchievementCard extends StatelessWidget {
  final LevelAchievement achievement;
  final String domainLabel;
  final bool claiming;
  final VoidCallback? onClaim;

  const _AchievementCard({
    required this.achievement,
    required this.domainLabel,
    required this.claiming,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final bool isClaimable = achievement.isClaimable;
    final bool isClaimed = achievement.isClaimed;
    final bool isLocked = !achievement.isUnlocked;

    final IconData stateIcon;
    final String stateLabel;
    final Color stateColor;

    if (isClaimable) {
      stateIcon = Icons.card_giftcard_rounded;
      stateLabel = 'Sẵn sàng nhận';
      stateColor = AppColors.cyanLight;
    } else if (isClaimed) {
      stateIcon = Icons.check_circle_rounded;
      stateLabel = 'Đã nhận';
      stateColor = AppColors.purpleLight;
    } else {
      stateIcon = Icons.lock_outline_rounded;
      stateLabel = 'Chưa mở khóa';
      stateColor = AppColors.textSecondary;
    }

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      borderColor: isClaimable ? AppColors.cyan.withValues(alpha: 0.6) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: 4,
              children: [
                Text(
                  domainLabel,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(stateIcon, size: 16, color: stateColor),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        stateLabel,
                        style: AppTextStyles.labelMedium.copyWith(
                          color: stateColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            achievement.title,
            style: AppTextStyles.titleMedium.copyWith(
              color:
                  isClaimed ? AppColors.textSecondary : AppColors.textPrimary,
            ),
            softWrap: true,
          ),
          const SizedBox(height: 4),
          Text(
            achievement.description,
            style: AppTextStyles.bodyMedium,
            softWrap: true,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (isLocked) ...[
            ClipRRect(
              borderRadius: AppRadius.pill,
              child: LinearProgressIndicator(
                value: achievement.progressFraction,
                minHeight: 6,
                backgroundColor: AppColors.surfaceLight,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.purpleXP,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Tiến độ ${formatLevelNumber(achievement.progress)} / ${formatLevelNumber(achievement.target)}, thưởng ${formatLevelNumber(achievement.rewardXp)} XP',
              style: AppTextStyles.labelMedium.copyWith(
                fontFeatures: AppTextStyles.tabularFigures,
              ),
              softWrap: true,
            ),
          ] else if (isClaimable) ...[
            AppButton.primary(
              label: 'Nhận ${formatLevelNumber(achievement.rewardXp)} XP',
              isLoading: claiming,
              expand: true,
              onPressed: claiming ? null : onClaim,
            ),
          ] else ...[
            Text(
              'Đã nhận ${formatLevelNumber(achievement.rewardXp)} XP',
              style: AppTextStyles.labelLarge.copyWith(
                color: AppColors.purpleLight,
                fontFeatures: AppTextStyles.tabularFigures,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

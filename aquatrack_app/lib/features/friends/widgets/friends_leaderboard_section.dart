import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../avatars/data/avatar_catalog.dart';
import '../../avatars/widgets/aqua_avatar.dart';
import '../models/friend_model.dart';

/// Resolves a backend `/avatars/<id>` URL to a catalog [AquaAvatarSpec].
AquaAvatarSpec resolveFriendAvatarSpec(String? avatarUrl) {
  const prefix = '/avatars/';
  final id = (avatarUrl != null && avatarUrl.startsWith(prefix))
      ? avatarUrl.substring(prefix.length)
      : null;
  return avatarSpecOrDefault(id);
}

/// Formats an integer with Vietnamese dot thousand separators (e.g. `12.500`).
String formatFriendsNumber(int value) {
  return value.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]}.',
      );
}

/// Weekly leaderboard section where the current user's own row is always
/// visible, with an optional toggle to view the interaction ranking
/// ("Bạn tôi ơi") when enough friends exist.
class FriendsLeaderboardSection extends StatefulWidget {
  final List<WeeklyLeaderboardEntry> weeklyLeaderboard;
  final List<InteractionEntry> interactionLeaderboard;
  final SocialStats socialStats;
  final String? currentUserId;
  final String? currentUserName;
  final String? currentUserAvatarUrl;
  final int friendCount;

  const FriendsLeaderboardSection({
    super.key,
    required this.weeklyLeaderboard,
    required this.interactionLeaderboard,
    required this.socialStats,
    this.currentUserId,
    this.currentUserName,
    this.currentUserAvatarUrl,
    required this.friendCount,
  });

  @override
  State<FriendsLeaderboardSection> createState() =>
      _FriendsLeaderboardSectionState();
}

class _FriendsLeaderboardSectionState extends State<FriendsLeaderboardSection> {
  bool _showInteractions = false;
  static const int _maxVisibleRows = 5;

  @override
  Widget build(BuildContext context) {
    final canShowInteractions =
        widget.friendCount >= 3 && widget.interactionLeaderboard.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title:
              _showInteractions ? 'Tương tác nhiều nhất' : 'Bảng xếp hạng tuần',
          trailing: canShowInteractions
              ? AppPillChoice(
                  label: _showInteractions ? 'Xếp hạng tuần' : 'Tương tác',
                  selected: _showInteractions,
                  onTap: () => setState(
                    () => _showInteractions = !_showInteractions,
                  ),
                )
              : null,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_showInteractions && canShowInteractions)
          _buildInteractionList()
        else
          _buildWeeklyLeaderboard(),
      ],
    );
  }

  Widget _buildWeeklyLeaderboard() {
    final entries = List<WeeklyLeaderboardEntry>.from(widget.weeklyLeaderboard)
      ..sort((a, b) => a.rank.compareTo(b.rank));

    final myIndex = widget.currentUserId == null
        ? -1
        : entries.indexWhere((e) => e.userId == widget.currentUserId);

    final topEntries = entries.take(_maxVisibleRows).toList();
    final WeeklyLeaderboardEntry? pinnedMe;
    if (myIndex >= _maxVisibleRows) {
      pinnedMe = entries[myIndex];
    } else {
      pinnedMe = null;
    }

    final myInTop = myIndex >= 0 && myIndex < _maxVisibleRows;
    final hasAnyEntries = topEntries.isNotEmpty;

    return AppSurface(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          if (!hasAnyEntries)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text(
                'Chưa có dữ liệu xếp hạng cho tuần này.',
                style: AppTextStyles.bodyMedium,
              ),
            )
          else
            for (var i = 0; i < topEntries.length; i++)
              _WeeklyRow(
                entry: topEntries[i],
                isMe: topEntries[i].userId == widget.currentUserId,
                showDivider: i < topEntries.length - 1 || !myInTop,
              ),
          if (pinnedMe != null)
            _WeeklyRow(
              entry: pinnedMe,
              isMe: true,
              showDivider: false,
            )
          else if (!myInTop)
            _MyFallbackRow(
              displayName: widget.currentUserName ?? 'Bạn',
              avatarUrl: widget.currentUserAvatarUrl,
              myRank: widget.socialStats.myRank,
              myWeeklyScore: widget.socialStats.myWeeklyScore,
            ),
        ],
      ),
    );
  }

  Widget _buildInteractionList() {
    final top = widget.interactionLeaderboard.take(3).toList();
    return AppSurface(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < top.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  _RankBadge(rank: top[i].rank),
                  const SizedBox(width: AppSpacing.sm),
                  AvatarBubble(
                    spec: resolveFriendAvatarSpec(top[i].avatarUrl),
                    size: 40,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      top[i].displayName,
                      style: AppTextStyles.titleMedium,
                      softWrap: true,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '${formatFriendsNumber(top[i].interactionCount)} lượt',
                    style: AppTextStyles.labelLarge.copyWith(
                      color: AppColors.cyanLight,
                      fontFeatures: AppTextStyles.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
            if (i < top.length - 1)
              const Divider(
                height: 1,
                color: AppColors.dividerColor,
                indent: AppSpacing.md,
                endIndent: AppSpacing.md,
              ),
          ],
        ],
      ),
    );
  }
}

class _WeeklyRow extends StatelessWidget {
  final WeeklyLeaderboardEntry entry;
  final bool isMe;
  final bool showDivider;

  const _WeeklyRow({
    required this.entry,
    required this.isMe,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context) {
    final pct = entry.hydrationPercentage.round();
    final volumeText = '${formatFriendsNumber(entry.totalVolumeMl)} ml';
    final detailText = entry.dailyGoalAchieved > 0
        ? '$volumeText, đạt mục tiêu ${entry.dailyGoalAchieved} ngày'
        : volumeText;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          color: isMe ? AppColors.surfaceLight : Colors.transparent,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              _RankBadge(rank: entry.rank, highlight: isMe),
              const SizedBox(width: AppSpacing.sm),
              AvatarBubble(
                spec: resolveFriendAvatarSpec(entry.avatarUrl),
                size: 40,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          isMe
                              ? '${entry.displayName} (Bạn)'
                              : entry.displayName,
                          style: AppTextStyles.titleMedium.copyWith(
                            color: isMe
                                ? AppColors.cyanLight
                                : AppColors.textPrimary,
                          ),
                          softWrap: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detailText,
                      style: AppTextStyles.labelSmall.copyWith(
                        fontFeatures: AppTextStyles.tabularFigures,
                      ),
                      softWrap: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                '$pct%',
                style: AppTextStyles.labelLarge.copyWith(
                  color: isMe ? AppColors.cyanLight : AppColors.textPrimary,
                  fontFeatures: AppTextStyles.tabularFigures,
                ),
              ),
            ],
          ),
        ),
        if (showDivider)
          const Divider(
            height: 1,
            color: AppColors.dividerColor,
            indent: AppSpacing.md,
            endIndent: AppSpacing.md,
          ),
      ],
    );
  }
}

class _MyFallbackRow extends StatelessWidget {
  final String displayName;
  final String? avatarUrl;
  final int? myRank;
  final double? myWeeklyScore;

  const _MyFallbackRow({
    required this.displayName,
    required this.avatarUrl,
    required this.myRank,
    required this.myWeeklyScore,
  });

  @override
  Widget build(BuildContext context) {
    final rankLabel = myRank != null ? '#$myRank' : '—';
    final subtitle = myWeeklyScore != null
        ? 'Điểm tuần: ${myWeeklyScore!.round()}'
        : 'Vị trí của bạn trong tuần này';

    return Container(
      color: AppColors.surfaceLight,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              rankLabel,
              textAlign: TextAlign.center,
              style: AppTextStyles.labelLarge.copyWith(
                color: AppColors.cyanLight,
                fontFeatures: AppTextStyles.tabularFigures,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          AvatarBubble(
            spec: resolveFriendAvatarSpec(avatarUrl),
            size: 40,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$displayName (Bạn)',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: AppColors.cyanLight,
                  ),
                  softWrap: true,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyles.labelSmall.copyWith(
                    fontFeatures: AppTextStyles.tabularFigures,
                  ),
                  softWrap: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  final int rank;
  final bool highlight;

  const _RankBadge({required this.rank, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final Color color;
    if (rank == 1) {
      color = AppColors.warning;
    } else if (highlight) {
      color = AppColors.cyanLight;
    } else {
      color = AppColors.textSecondary;
    }

    return SizedBox(
      width: 32,
      child: Text(
        '#$rank',
        textAlign: TextAlign.center,
        style: AppTextStyles.labelLarge.copyWith(
          color: color,
          fontFeatures: AppTextStyles.tabularFigures,
        ),
      ),
    );
  }
}

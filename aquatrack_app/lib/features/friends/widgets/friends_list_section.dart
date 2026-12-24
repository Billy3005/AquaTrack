import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../avatars/widgets/aqua_avatar.dart';
import '../models/friend_model.dart';
import '../providers/friends_provider.dart';
import 'friends_leaderboard_section.dart';

/// Friends list section with status filters, sorting bottom sheet, per-friend
/// hydration progress, nudge/gift/unfriend actions, and 8-item collapse.
class FriendsListSection extends StatelessWidget {
  static const int collapsedCount = 8;

  final FriendsState friendsState;
  final FriendSort currentSort;
  final bool showAllFriends;
  final Set<String> remindedFriends;
  final Set<String> remindingFriends;
  final DateTime now;
  final ValueChanged<FriendStatusFilter> onSelectFilter;
  final ValueChanged<FriendSort> onSelectSort;
  final VoidCallback onToggleShowAll;
  final ValueChanged<Friend> onNudge;
  final ValueChanged<Friend> onGift;
  final ValueChanged<Friend> onRequestUnfriend;

  const FriendsListSection({
    super.key,
    required this.friendsState,
    required this.currentSort,
    required this.showAllFriends,
    required this.remindedFriends,
    required this.remindingFriends,
    required this.now,
    required this.onSelectFilter,
    required this.onSelectSort,
    required this.onToggleShowAll,
    required this.onNudge,
    required this.onGift,
    required this.onRequestUnfriend,
  });

  @override
  Widget build(BuildContext context) {
    final sorted = _sortFriends(
      friendsState.filteredFriends,
      friendsState.interactionLeaderboard,
    );
    final total = sorted.length;
    final isCollapsed = !showAllFriends && total > collapsedCount;
    final visible = isCollapsed ? sorted.take(collapsedCount).toList() : sorted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Bạn bè (${friendsState.friends.length})',
          trailing: AppButton.text(
            flush: true,
            label: 'Sắp xếp: ${currentSort.label}',
            icon: Icons.swap_vert_rounded,
            onPressed: () => _showSortSheet(context),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        _buildFilterChips(),
        const SizedBox(height: AppSpacing.md),
        if (visible.isEmpty)
          AppEmptyState(
            icon: Icons.filter_list_off_rounded,
            title: 'Không có bạn bè trong nhóm này',
            message: 'Chọn "Tất cả" để xem toàn bộ danh sách bạn bè của bạn.',
            actionLabel: 'Xem tất cả',
            onAction: () => onSelectFilter(FriendStatusFilter.all),
          )
        else ...[
          AppSurface(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < visible.length; i++)
                  _FriendRow(
                    friend: visible[i],
                    isReminded: remindedFriends.contains(visible[i].id),
                    isReminding: remindingFriends.contains(visible[i].id),
                    now: now,
                    showDivider: i < visible.length - 1,
                    onNudge: () => onNudge(visible[i]),
                    onGift: () => onGift(visible[i]),
                    onUnfriend: () => onRequestUnfriend(visible[i]),
                  ),
              ],
            ),
          ),
          if (total > collapsedCount) ...[
            const SizedBox(height: AppSpacing.sm),
            AppButton.secondary(
              label: isCollapsed ? 'Xem tất cả ($total)' : 'Thu gọn',
              icon: isCollapsed
                  ? Icons.expand_more_rounded
                  : Icons.expand_less_rounded,
              expand: true,
              onPressed: onToggleShowAll,
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildFilterChips() {
    final all = friendsState.friends;
    final current = friendsState.currentFilter;
    final options = <(FriendStatusFilter, String, int)>[
      (FriendStatusFilter.all, 'Tất cả', all.length),
      (
        FriendStatusFilter.thirsty,
        'Đang khát',
        all.where((f) => f.status == FriendStatus.thirsty).length,
      ),
      (
        FriendStatusFilter.online,
        'Trực tuyến',
        all.where((f) => f.isOnline).length,
      ),
      (
        FriendStatusFilter.dry,
        'Chưa uống',
        all.where((f) => f.status == FriendStatus.dry).length,
      ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            AppPillChoice(
              label: '${options[i].$2} (${options[i].$3})',
              selected: current == options[i].$1,
              onTap: () => onSelectFilter(options[i].$1),
            ),
            if (i < options.length - 1) const SizedBox(width: AppSpacing.xs),
          ],
        ],
      ),
    );
  }

  List<Friend> _sortFriends(
    List<Friend> friends,
    List<InteractionEntry> interactionLeaderboard,
  ) {
    final sorted = List<Friend>.from(friends);
    switch (currentSort) {
      case FriendSort.needsNudge:
        int priority(FriendStatus s) {
          switch (s) {
            case FriendStatus.thirsty:
              return 0;
            case FriendStatus.dry:
              return 1;
            case FriendStatus.normal:
              return 2;
            case FriendStatus.stressed:
            case FriendStatus.offline:
              return 3;
          }
        }
        sorted.sort((a, b) => priority(a.status).compareTo(priority(b.status)));
      case FriendSort.recentActivity:
        int rank(Friend f) {
          if (f.isOnline) return now.millisecondsSinceEpoch;
          return f.lastActive?.millisecondsSinceEpoch ?? 0;
        }
        sorted.sort((a, b) => rank(b).compareTo(rank(a)));
      case FriendSort.mostInteractions:
        final counts = {
          for (final e in interactionLeaderboard) e.userId: e.interactionCount,
        };
        sorted.sort(
          (a, b) => (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0),
        );
    }
    return sorted;
  }

  void _showSortSheet(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => AppBottomSheetScaffold(
        title: 'Sắp xếp bạn bè',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < FriendSort.values.length; i++)
              AppListRow(
                leading: Icon(
                  _sortIcon(FriendSort.values[i]),
                  color: FriendSort.values[i] == currentSort
                      ? AppColors.cyanLight
                      : AppColors.textSecondary,
                ),
                title: FriendSort.values[i].label,
                trailing: FriendSort.values[i] == currentSort
                    ? const Icon(
                        Icons.check_rounded,
                        color: AppColors.cyanLight,
                        size: 20,
                      )
                    : null,
                showDivider: i < FriendSort.values.length - 1,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onSelectSort(FriendSort.values[i]);
                },
              ),
          ],
        ),
      ),
    );
  }

  IconData _sortIcon(FriendSort sort) {
    switch (sort) {
      case FriendSort.needsNudge:
        return Icons.water_drop_outlined;
      case FriendSort.recentActivity:
        return Icons.schedule_rounded;
      case FriendSort.mostInteractions:
        return Icons.favorite_outline_rounded;
    }
  }
}

class _FriendRow extends StatelessWidget {
  final Friend friend;
  final bool isReminded;
  final bool isReminding;
  final DateTime now;
  final bool showDivider;
  final VoidCallback onNudge;
  final VoidCallback onGift;
  final VoidCallback onUnfriend;

  const _FriendRow({
    required this.friend,
    required this.isReminded,
    required this.isReminding,
    required this.now,
    required this.showDivider,
    required this.onNudge,
    required this.onGift,
    required this.onUnfriend,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (friend.dailyProgress.clamp(0.0, 1.0) * 100).round();
    final statusColor = _statusColor(friend.status);
    final statusText = friend.isOnline
        ? 'Đang trực tuyến'
        : '${_statusLabel(friend.status)}, ${_lastActiveText(friend.lastActive)}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _FriendAvatar(friend: friend),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              friend.displayName,
                              style: AppTextStyles.titleMedium,
                              softWrap: true,
                            ),
                            if (friend.currentStreak >= 7)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.local_fire_department_rounded,
                                    size: 14,
                                    color: AppColors.streakOrange,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    '${friend.currentStreak} ngày',
                                    style: AppTextStyles.labelSmall.copyWith(
                                      color: AppColors.streakOrange,
                                      fontWeight: FontWeight.w600,
                                      fontFeatures:
                                          AppTextStyles.tabularFigures,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusText,
                          style: AppTextStyles.labelSmall.copyWith(
                            color: friend.isOnline
                                ? AppColors.success
                                : statusColor,
                          ),
                          softWrap: true,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: AppRadius.pill,
                                child: LinearProgressIndicator(
                                  value: friend.dailyProgress.clamp(0.0, 1.0),
                                  minHeight: 5,
                                  backgroundColor: AppColors.surfaceLight,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      statusColor),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              '$pct%',
                              style: AppTextStyles.labelSmall.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontFeatures: AppTextStyles.tabularFigures,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Tùy chọn cho ${friend.displayName}',
                    color: AppColors.surfaceLight,
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: AppColors.textSecondary,
                    ),
                    onSelected: (value) {
                      if (value == 'unfriend') onUnfriend();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem<String>(
                        value: 'unfriend',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.person_remove_outlined,
                              color: AppColors.error,
                              size: 20,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              'Hủy kết bạn',
                              style: AppTextStyles.labelLarge.copyWith(
                                color: AppColors.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  if (isReminded)
                    const AppButton.secondary(
                      label: 'Đã nhắc',
                      icon: Icons.check_rounded,
                      onPressed: null,
                    )
                  else
                    AppButton.secondary(
                      label: 'Nhắc uống nước',
                      icon: Icons.notifications_outlined,
                      isLoading: isReminding,
                      onPressed: isReminding ? null : onNudge,
                    ),
                  AppButton.secondary(
                    label: 'Tặng xu',
                    icon: Icons.card_giftcard_rounded,
                    onPressed: onGift,
                  ),
                ],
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

  Color _statusColor(FriendStatus status) {
    switch (status) {
      case FriendStatus.thirsty:
        return AppColors.streakOrange;
      case FriendStatus.stressed:
        return AppColors.warning;
      case FriendStatus.normal:
        return AppColors.cyan;
      case FriendStatus.dry:
      case FriendStatus.offline:
        return AppColors.textSecondary;
    }
  }

  String _statusLabel(FriendStatus status) {
    switch (status) {
      case FriendStatus.thirsty:
        return 'Đang khát';
      case FriendStatus.dry:
        return 'Chưa uống hôm nay';
      case FriendStatus.stressed:
        return 'Hơi thấp';
      case FriendStatus.normal:
        return 'Đủ nước';
      case FriendStatus.offline:
        return 'Ngoại tuyến';
    }
  }

  String _lastActiveText(DateTime? lastActive) {
    if (lastActive == null) return 'ngoại tuyến';
    final diff = now.difference(lastActive);
    if (diff.inMinutes < 1) return 'vừa truy cập';
    if (diff.inMinutes < 60) return 'hoạt động ${diff.inMinutes} phút trước';
    if (diff.inHours < 24) return 'hoạt động ${diff.inHours} giờ trước';
    return 'hoạt động ${diff.inDays} ngày trước';
  }
}

class _FriendAvatar extends StatelessWidget {
  final Friend friend;

  const _FriendAvatar({required this.friend});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AvatarBubble(
          spec: resolveFriendAvatarSpec(friend.avatarUrl),
          size: 46,
        ),
        if (friend.isOnline)
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              label: 'Đang trực tuyến',
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Dialog allowing the user to pick a coin gift preset (5 / 10 / 20 / 50 xu).
class GiftCoinsDialog extends StatelessWidget {
  final String friendName;
  const GiftCoinsDialog({super.key, required this.friendName});

  static const List<int> _amounts = [5, 10, 20, 50];

  @override
  Widget build(BuildContext context) {
    final shortName = friendName.split(' ').last;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.surfaceAll,
        side: BorderSide(color: AppColors.borderColor),
      ),
      title: Text(
        'Tặng xu cho $shortName',
        style: AppTextStyles.headlineSmall,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Chọn số xu bạn muốn tặng.',
            style: AppTextStyles.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: _amounts
                .map(
                  (amount) => AppPillChoice(
                    label: '$amount xu',
                    icon: Icons.monetization_on_outlined,
                    onTap: () => Navigator.of(context).pop(amount),
                  ),
                )
                .toList(),
          ),
        ],
      ),
      actions: [
        AppButton.text(
          label: 'Để sau',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../shared/utils/friendly_error.dart';
import '../../shared/widgets/coin_badge.dart';
import '../../shared/widgets/ui/ui.dart';
import '../avatars/providers/frames_provider.dart';
import '../profile/providers/profile_provider.dart';
import 'models/friend_model.dart';
import 'models/suggested_friend.dart';
import 'providers/friends_provider.dart';
import 'providers/notifications_provider.dart';
import 'widgets/friend_search.dart';
import 'widgets/friends_leaderboard_section.dart';
import 'widgets/friends_list_section.dart';
import 'widgets/friends_requests_section.dart';
import 'widgets/invite_friends_sheet.dart';
import 'widgets/notifications_dropdown.dart';

/// Social screen in the "Mực nước" design language.
///
/// Order when friends exist: weekly leaderboard (with the current user's row
/// always visible), friends list, and requests (with count only when non-empty).
/// When the user has no friends yet, presents a single clear invitation to add
/// someone instead of an empty leaderboard. Adding a friend is always one tap
/// away.
class FriendsScreenRedesign extends ConsumerStatefulWidget {
  /// Optional clock override for deterministic relative timestamps in tests.
  final DateTime Function()? nowProvider;

  const FriendsScreenRedesign({
    super.key,
    this.nowProvider,
  });

  @override
  ConsumerState<FriendsScreenRedesign> createState() =>
      _FriendsScreenRedesignState();
}

class _FriendsScreenRedesignState extends ConsumerState<FriendsScreenRedesign> {
  final Set<String> _remindedFriends = <String>{};
  final Set<String> _remindingFriends = <String>{};
  final Set<String> _respondingRequestIds = <String>{};
  final Set<String> _sendingSuggestionIds = <String>{};
  final Set<String> _requestedSuggestionIds = <String>{};

  FriendSort _currentSort = FriendSort.needsNudge;
  bool _showAllFriends = false;

  void _openSearch() {
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => const FriendSearch()))
        .then((_) {
      if (mounted) ref.invalidate(friendsNotifierProvider);
    });
  }

  void _openInvite() {
    HapticFeedback.lightImpact();
    showInviteFriendsSheet(context);
  }

  void _openNotifications() {
    ref.invalidate(notificationsProvider);
    markNotificationsSeen(ref);
    showNotificationsDropdown(context);
  }

  Future<void> _nudgeFriend(Friend friend) async {
    if (_remindedFriends.contains(friend.id) ||
        _remindingFriends.contains(friend.id)) {
      return;
    }

    final firstName = friend.displayName.split(' ').last;
    setState(() => _remindingFriends.add(friend.id));

    try {
      await ref.read(socialServiceProvider).sendHydrationReminder(friend.id);
      if (!mounted) return;
      setState(() {
        _remindingFriends.remove(friend.id);
        _remindedFriends.add(friend.id);
      });
      HapticFeedback.lightImpact();
      AppSnackBar.showSuccess(context, 'Đã nhắc $firstName uống nước.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _remindingFriends.remove(friend.id));
      AppSnackBar.showError(
        context,
        friendlyErrorMessage(
          e,
          fallback: 'Không thể gửi nhắc nhở lúc này. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<void> _giftFriend(Friend friend) async {
    final firstName = friend.displayName.split(' ').last;
    final amount = await showDialog<int>(
      context: context,
      builder: (_) => GiftCoinsDialog(friendName: friend.displayName),
    );
    if (amount == null || !mounted) return;

    HapticFeedback.lightImpact();
    try {
      await ref.read(socialServiceProvider).giftCoins(friend.id, amount);
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Đã tặng $amount xu cho $firstName.');
      ref.read(profileNotifierProvider.notifier).refreshProfile();
      ref.invalidate(notificationsProvider);
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        friendlyErrorMessage(
          e,
          fallback: 'Không thể tặng xu lúc này. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<void> _confirmUnfriend(Friend friend) async {
    final shortName = friend.displayName.split(' ').last;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.surfaceAll,
          side: BorderSide(color: AppColors.borderColor),
        ),
        title: const Text('Hủy kết bạn?', style: AppTextStyles.headlineSmall),
        content: Text(
          'Bạn sẽ không còn là bạn bè với $shortName nữa.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          AppButton.text(
            label: 'Để sau',
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Hủy kết bạn',
              style: AppTextStyles.labelLarge.copyWith(color: AppColors.error),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    HapticFeedback.mediumImpact();
    final success = await ref
        .read(friendsNotifierProvider.notifier)
        .removeFriend(friend.id);
    if (!mounted) return;
    if (success) {
      AppSnackBar.showInfo(context, 'Đã hủy kết bạn với $shortName.');
    } else {
      AppSnackBar.showError(
        context,
        'Không thể hủy kết bạn lúc này. Vui lòng thử lại.',
      );
    }
  }

  Future<void> _acceptFriendRequest(FriendRequest request) async {
    if (_respondingRequestIds.contains(request.id)) return;
    setState(() => _respondingRequestIds.add(request.id));
    try {
      final success = await ref
          .read(friendsNotifierProvider.notifier)
          .acceptFriendRequest(request.id);
      if (!mounted) return;
      setState(() => _respondingRequestIds.remove(request.id));
      if (success) {
        HapticFeedback.lightImpact();
        AppSnackBar.showSuccess(
          context,
          'Đã kết bạn với ${request.fromUser.displayName}.',
        );
      } else {
        AppSnackBar.showError(
          context,
          'Không thể chấp nhận lời mời lúc này. Vui lòng thử lại.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _respondingRequestIds.remove(request.id));
      AppSnackBar.showError(
        context,
        'Không thể chấp nhận lời mời lúc này. Vui lòng thử lại.',
      );
    }
  }

  Future<void> _declineFriendRequest(FriendRequest request) async {
    if (_respondingRequestIds.contains(request.id)) return;
    setState(() => _respondingRequestIds.add(request.id));
    try {
      final success = await ref
          .read(friendsNotifierProvider.notifier)
          .declineFriendRequest(request.id);
      if (!mounted) return;
      setState(() => _respondingRequestIds.remove(request.id));
      if (success) {
        HapticFeedback.lightImpact();
        AppSnackBar.showInfo(context, 'Đã từ chối lời mời kết bạn.');
      } else {
        AppSnackBar.showError(
          context,
          'Không thể từ chối lời mời lúc này. Vui lòng thử lại.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _respondingRequestIds.remove(request.id));
      AppSnackBar.showError(
        context,
        'Không thể từ chối lời mời lúc này. Vui lòng thử lại.',
      );
    }
  }

  Future<void> _addSuggestedFriend(SuggestedFriend suggestion) async {
    if (_sendingSuggestionIds.contains(suggestion.id) ||
        _requestedSuggestionIds.contains(suggestion.id)) {
      return;
    }
    setState(() => _sendingSuggestionIds.add(suggestion.id));
    final shortName = suggestion.displayName.split(' ').last;
    try {
      await ref
          .read(socialServiceProvider)
          .sendFriendRequest(suggestion.id, null);
      if (!mounted) return;
      setState(() {
        _sendingSuggestionIds.remove(suggestion.id);
        _requestedSuggestionIds.add(suggestion.id);
      });
      HapticFeedback.lightImpact();
      AppSnackBar.showSuccess(
        context,
        'Đã gửi lời mời kết bạn tới $shortName.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _sendingSuggestionIds.remove(suggestion.id));
      AppSnackBar.showError(
        context,
        friendlyErrorMessage(
          e,
          fallback: 'Không thể gửi lời mời lúc này. Vui lòng thử lại.',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final friendsAsync = ref.watch(friendsNotifierProvider);
    final profile = ref.watch(profileNotifierProvider);
    final coins = profile.isLoaded ? profile.coins : null;
    final coinsLoading = !profile.isLoaded && !profile.loadFailed;
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final currentUser = ref.watch(friendsCurrentUserProvider);
    final currentUserName = (currentUser?.fullName?.trim().isNotEmpty == true)
        ? currentUser!.fullName!
        : (currentUser?.username ??
            (profile.fullName.isNotEmpty
                ? profile.fullName
                : (profile.userName.isNotEmpty ? profile.userName : 'Bạn')));
    final currentUserAvatarUrl = currentUser?.avatarId != null
        ? '/avatars/${currentUser!.avatarId}'
        : (profile.selectedAvatar.isNotEmpty
            ? '/avatars/${profile.selectedAvatar}'
            : null);
    final myFrameId = ref.watch(wornFrameIdProvider);
    final now = (widget.nowProvider ?? DateTime.now)();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: friendsAsync.when(
          loading: () => _buildLoadingBody(coins, coinsLoading, unreadCount),
          error: (error, _) => _buildErrorBody(
            coins,
            coinsLoading,
            unreadCount,
            friendlyErrorMessage(
              error,
              fallback:
                  'Không tải được danh sách bạn bè. Kiểm tra kết nối mạng rồi thử lại.',
            ),
          ),
          data: (friendsState) {
            if (friendsState.error != null &&
                friendsState.friends.isEmpty &&
                friendsState.pendingRequests.isEmpty) {
              return _buildErrorBody(
                coins,
                coinsLoading,
                unreadCount,
                isUserFacingVietnameseMessage(friendsState.error)
                    ? friendsState.error!
                    : 'Không tải được danh sách bạn bè. Kiểm tra kết nối mạng rồi thử lại.',
              );
            }
            return RefreshIndicator(
              color: AppColors.cyan,
              backgroundColor: AppColors.surface,
              onRefresh: () =>
                  ref.read(friendsNotifierProvider.notifier).refresh(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                children: [
                  _buildHeader(
                    coins,
                    coinsLoading,
                    unreadCount,
                    showQuickActions: friendsState.friends.isNotEmpty,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (friendsState.friends.isEmpty) ...[
                    _buildNoFriendsInvitation(),
                    const SizedBox(height: AppSpacing.xl),
                    FriendsRequestsSection(
                      pendingRequests: friendsState.pendingRequests,
                      respondingRequestIds: _respondingRequestIds,
                      sendingSuggestionIds: _sendingSuggestionIds,
                      requestedSuggestionIds: _requestedSuggestionIds,
                      onAcceptRequest: _acceptFriendRequest,
                      onDeclineRequest: _declineFriendRequest,
                      onAddSuggestion: _addSuggestedFriend,
                    ),
                  ] else ...[
                    FriendsLeaderboardSection(
                      weeklyLeaderboard: friendsState.weeklyLeaderboard,
                      interactionLeaderboard:
                          friendsState.interactionLeaderboard,
                      socialStats: friendsState.socialStats,
                      currentUserId: currentUser?.id,
                      currentUserName: currentUserName,
                      currentUserAvatarUrl: currentUserAvatarUrl,
                      currentUserFrameId: myFrameId,
                      friendCount: friendsState.friends.length,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FriendsListSection(
                      friendsState: friendsState,
                      currentSort: _currentSort,
                      showAllFriends: _showAllFriends,
                      remindedFriends: _remindedFriends,
                      remindingFriends: _remindingFriends,
                      now: now,
                      onSelectFilter: (filter) => ref
                          .read(friendsNotifierProvider.notifier)
                          .setFilter(filter),
                      onSelectSort: (sort) =>
                          setState(() => _currentSort = sort),
                      onToggleShowAll: () => setState(
                        () => _showAllFriends = !_showAllFriends,
                      ),
                      onNudge: _nudgeFriend,
                      onGift: _giftFriend,
                      onRequestUnfriend: _confirmUnfriend,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FriendsRequestsSection(
                      pendingRequests: friendsState.pendingRequests,
                      respondingRequestIds: _respondingRequestIds,
                      sendingSuggestionIds: _sendingSuggestionIds,
                      requestedSuggestionIds: _requestedSuggestionIds,
                      onAcceptRequest: _acceptFriendRequest,
                      onDeclineRequest: _declineFriendRequest,
                      onAddSuggestion: _addSuggestedFriend,
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(
    int? coins,
    bool coinsLoading,
    int unreadCount, {
    bool showQuickActions = true,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Semantics(
                container: true,
                header: true,
                child: const Text('Bạn bè', style: AppTextStyles.headlineLarge),
              ),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (coins != null)
                    CoinBadge(amount: coins)
                  else if (coinsLoading)
                    const AppSkeleton(
                      width: 84,
                      height: 36,
                      borderRadius: AppRadius.pill,
                    ),
                  _NotificationsBellButton(
                    unreadCount: unreadCount,
                    onTap: _openNotifications,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (showQuickActions) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              AppButton.primary(
                label: 'Thêm bạn',
                icon: Icons.person_add_outlined,
                onPressed: _openSearch,
              ),
              AppButton.secondary(
                label: 'Mời bằng mã',
                icon: Icons.share_outlined,
                onPressed: _openInvite,
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildNoFriendsInvitation() {
    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.groups_outlined,
            size: 28,
            color: AppColors.cyanLight,
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Cùng bạn bè giữ nhịp uống nước',
            style: AppTextStyles.headlineSmall,
            softWrap: true,
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Thêm bạn để xem tiến độ mỗi ngày, nhắc nhau uống nước và so tài bảng xếp hạng tuần.',
            style: AppTextStyles.bodyMedium,
            softWrap: true,
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton.primary(
            label: 'Tìm và thêm bạn',
            icon: Icons.search_rounded,
            expand: true,
            onPressed: _openSearch,
          ),
          const SizedBox(height: AppSpacing.xs),
          AppButton.secondary(
            label: 'Mời bạn bằng mã giới thiệu',
            icon: Icons.share_outlined,
            expand: true,
            onPressed: _openInvite,
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingBody(int? coins, bool coinsLoading, int unreadCount) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        _buildHeader(coins, coinsLoading, unreadCount),
        const SizedBox(height: AppSpacing.lg),
        const AppSkeleton(width: 160, height: 22),
        const SizedBox(height: AppSpacing.sm),
        const AppSkeleton(height: 180),
        const SizedBox(height: AppSpacing.xl),
        const AppSkeleton(width: 120, height: 22),
        const SizedBox(height: AppSpacing.sm),
        const AppSkeleton(height: 112),
        const SizedBox(height: AppSpacing.sm),
        const AppSkeleton(height: 112),
      ],
    );
  }

  Widget _buildErrorBody(
    int? coins,
    bool coinsLoading,
    int unreadCount,
    String error,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        _buildHeader(coins, coinsLoading, unreadCount),
        const SizedBox(height: AppSpacing.xl),
        AppErrorState(
          title: 'Không tải được danh sách bạn bè',
          message: error.isNotEmpty
              ? error
              : 'Kiểm tra kết nối mạng rồi thử tải lại.',
          onRetry: () => ref.read(friendsNotifierProvider.notifier).refresh(),
        ),
      ],
    );
  }
}

class _NotificationsBellButton extends StatefulWidget {
  final int unreadCount;
  final VoidCallback onTap;

  const _NotificationsBellButton({
    required this.unreadCount,
    required this.onTap,
  });

  @override
  State<_NotificationsBellButton> createState() =>
      _NotificationsBellButtonState();
}

class _NotificationsBellButtonState extends State<_NotificationsBellButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final label = widget.unreadCount > 0
        ? 'Thông báo, ${widget.unreadCount} chưa đọc'
        : 'Thông báo';
    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      onTap: widget.onTap,
      label: label,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: AppColors.surface,
            shape: CircleBorder(
              side: BorderSide(
                color: _focused ? AppColors.cyanLight : AppColors.borderColor,
                width: _focused ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              onFocusChange: (v) => setState(() => _focused = v),
              customBorder: const CircleBorder(),
              child: const SizedBox(
                width: AppSpacing.minTouchTarget,
                height: AppSpacing.minTouchTarget,
                child: Icon(
                  Icons.notifications_outlined,
                  color: AppColors.textPrimary,
                  size: 22,
                ),
              ),
            ),
          ),
          if (widget.unreadCount > 0)
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                decoration: BoxDecoration(
                  color: AppColors.errorFill,
                  borderRadius: AppRadius.pill,
                  border: Border.all(color: AppColors.background, width: 1.5),
                ),
                child: Center(
                  child: Text(
                    widget.unreadCount > 9 ? '9+' : '${widget.unreadCount}',
                    style: AppTextStyles.labelSmall.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      fontFeatures: AppTextStyles.tabularFigures,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

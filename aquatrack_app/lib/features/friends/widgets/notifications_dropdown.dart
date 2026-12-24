import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../models/notification_models.dart';
import '../providers/friends_provider.dart';
import '../providers/notifications_provider.dart';

/// Shows the notifications inbox anchored below the top header bell.
/// Respects [AppMotion.reduceMotion].
Future<void> showNotificationsDropdown(BuildContext context) {
  final reduce = AppMotion.reduceMotion(context);
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Đóng thông báo',
    barrierColor: AppColors.overlay,
    transitionDuration: reduce ? Duration.zero : AppMotion.fast,
    pageBuilder: (_, __, ___) => const SizedBox.shrink(),
    transitionBuilder: (ctx, anim, _, __) {
      final topInset = MediaQuery.of(ctx).padding.top + 64;
      const panel = _NotificationsPanel();
      if (reduce) {
        return Stack(
          children: [
            Positioned(top: topInset, right: AppSpacing.md, child: panel),
          ],
        );
      }
      final curved =
          CurvedAnimation(parent: anim, curve: AppMotion.standardCurve);
      return Stack(
        children: [
          Positioned(
            top: topInset,
            right: AppSpacing.md,
            child: FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween(begin: 0.94, end: 1.0).animate(curved),
                alignment: Alignment.topRight,
                child: panel,
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _NotificationsPanel extends ConsumerStatefulWidget {
  const _NotificationsPanel();

  @override
  ConsumerState<_NotificationsPanel> createState() =>
      _NotificationsPanelState();
}

class _NotificationsPanelState extends ConsumerState<_NotificationsPanel> {
  static const _initialCount = 10;
  static const _pageSize = 5;

  final Set<String> _busyIds = <String>{};
  int _visibleCount = _initialCount;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 48) _revealMore();
  }

  void _revealMore() {
    final items = ref.read(notificationsProvider).valueOrNull;
    if (items == null || _visibleCount >= items.length) return;
    setState(
      () => _visibleCount = (_visibleCount + _pageSize).clamp(0, items.length),
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(notificationsProvider);
    ref.invalidate(challengesProvider);
  }

  Future<void> _respond(AppNotification n, bool accept) async {
    final challengeId = n.challengeId;
    if (challengeId == null || _busyIds.contains(challengeId)) return;
    setState(() => _busyIds.add(challengeId));
    try {
      final service = ref.read(socialServiceProvider);
      final ok = await service.respondToChallenge(challengeId, accept: accept);
      if (!mounted) return;
      setState(() => _busyIds.remove(challengeId));
      if (ok) {
        AppSnackBar.showSuccess(
          context,
          accept ? 'Đã tham gia cuộc đua.' : 'Đã từ chối lời mời cuộc đua.',
        );
        await _refresh();
      } else {
        AppSnackBar.showError(
          context,
          'Không thể phản hồi lúc này. Vui lòng thử lại.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busyIds.remove(challengeId));
      AppSnackBar.showError(
        context,
        'Không thể phản hồi lúc này. Kiểm tra mạng và thử lại.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(notificationsProvider);
    final size = MediaQuery.of(context).size;
    final maxWidth = (size.width - AppSpacing.xl).clamp(240.0, 360.0);

    return Material(
      color: Colors.transparent,
      child: Container(
        width: maxWidth,
        constraints: BoxConstraints(maxHeight: size.height * 0.62),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.surfaceAll,
          border: Border.all(color: AppColors.borderColor),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(notificationsAsync),
            const Divider(height: 1, color: AppColors.dividerColor),
            Flexible(
              child: notificationsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppSkeleton(height: 56),
                      SizedBox(height: AppSpacing.xs),
                      AppSkeleton(height: 56),
                    ],
                  ),
                ),
                error: (_, __) => Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: AppErrorState(
                    title: 'Không tải được thông báo',
                    message: 'Kiểm tra kết nối rồi thử lại.',
                    onRetry: _refresh,
                  ),
                ),
                data: (items) => items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpacing.lg),
                        child: Text(
                          'Chưa có thông báo nào.',
                          style: AppTextStyles.bodyMedium,
                        ),
                      )
                    : _buildList(items),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AsyncValue<List<AppNotification>> async) {
    final count = async.maybeWhen(
      data: (n) => n.length,
      orElse: () => 0,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_outlined,
            color: AppColors.cyanLight,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              count > 0 ? 'Thông báo ($count)' : 'Thông báo',
              style: AppTextStyles.titleMedium,
            ),
          ),
          IconButton(
            tooltip: 'Đóng thông báo',
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            icon: const Icon(
              Icons.close_rounded,
              color: AppColors.textSecondary,
              size: 20,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<AppNotification> items) {
    final visible = items.length < _visibleCount ? items.length : _visibleCount;
    final hasMore = visible < items.length;
    return ListView.separated(
      controller: _scrollController,
      shrinkWrap: true,
      padding: const EdgeInsets.all(AppSpacing.sm),
      itemCount: visible + (hasMore ? 1 : 0),
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (_, i) {
        if (i >= visible) return _buildLoadMore(items.length - visible);
        return _buildCard(items[i]);
      },
    );
  }

  Widget _buildLoadMore(int remaining) {
    return AppButton.text(
      label: 'Xem thêm $remaining thông báo',
      expand: true,
      onPressed: _revealMore,
    );
  }

  Widget _buildCard(AppNotification n) {
    final Color accent;
    final IconData icon;
    switch (n.type) {
      case FriendNotificationType.challenge:
        accent = AppColors.xpPurpleLight;
        icon = Icons.emoji_events_outlined;
      case FriendNotificationType.gift:
        accent = AppColors.warning;
        icon = Icons.monetization_on_outlined;
      case FriendNotificationType.reminder:
        accent = AppColors.cyanLight;
        icon = Icons.water_drop_outlined;
    }
    final isBusy = n.challengeId != null && _busyIds.contains(n.challengeId);

    return AppSurface(
      raised: !n.isRead,
      padding: const EdgeInsets.all(AppSpacing.sm),
      borderColor:
          n.isRead ? AppColors.borderColor : accent.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accent, size: 18),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.textPrimary,
                        ),
                        children: [
                          TextSpan(
                            text: n.senderName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const TextSpan(text: ' '),
                          TextSpan(text: n.message),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatTime(n.createdAt),
                      style: AppTextStyles.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (n.isPendingInvite) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: AppButton.primary(
                    label: 'Tham gia',
                    isLoading: isBusy,
                    onPressed: isBusy ? null : () => _respond(n, true),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: AppButton.secondary(
                    label: 'Từ chối',
                    onPressed: isBusy ? null : () => _respond(n, false),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime? time) {
    if (time == null) return '';
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24) return '${diff.inHours} giờ trước';
    return '${diff.inDays} ngày trước';
  }
}

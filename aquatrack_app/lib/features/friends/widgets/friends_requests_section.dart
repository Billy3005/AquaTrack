import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../avatars/widgets/aqua_avatar.dart';
import '../models/friend_model.dart';
import '../models/suggested_friend.dart';
import '../providers/suggestions_provider.dart';
import 'friends_leaderboard_section.dart';

/// Requests and people-you-may-know section.
///
/// Shows the request count in the header only when there are pending requests.
/// Suggestions load independently with their own loading, empty, and retryable
/// error states.
class FriendsRequestsSection extends ConsumerWidget {
  final List<FriendRequest> pendingRequests;
  final Set<String> respondingRequestIds;
  final Set<String> sendingSuggestionIds;
  final Set<String> requestedSuggestionIds;
  final ValueChanged<FriendRequest> onAcceptRequest;
  final ValueChanged<FriendRequest> onDeclineRequest;
  final ValueChanged<SuggestedFriend> onAddSuggestion;

  const FriendsRequestsSection({
    super.key,
    required this.pendingRequests,
    required this.respondingRequestIds,
    required this.sendingSuggestionIds,
    required this.requestedSuggestionIds,
    required this.onAcceptRequest,
    required this.onDeclineRequest,
    required this.onAddSuggestion,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestionsAsync = ref.watch(friendSuggestionsProvider);
    final requestsTitle = pendingRequests.isNotEmpty
        ? 'Lời mời kết bạn (${pendingRequests.length})'
        : 'Lời mời kết bạn';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(title: requestsTitle),
        const SizedBox(height: AppSpacing.sm),
        if (pendingRequests.isEmpty)
          const Text(
            'Hiện không có lời mời kết bạn nào.',
            style: AppTextStyles.bodyMedium,
          )
        else
          AppSurface(
            padding: EdgeInsets.zero,
            borderColor: AppColors.cyan.withValues(alpha: 0.45),
            child: Column(
              children: [
                for (var i = 0; i < pendingRequests.length; i++)
                  _PendingRequestRow(
                    request: pendingRequests[i],
                    isBusy:
                        respondingRequestIds.contains(pendingRequests[i].id),
                    showDivider: i < pendingRequests.length - 1,
                    onAccept: () => onAcceptRequest(pendingRequests[i]),
                    onDecline: () => onDeclineRequest(pendingRequests[i]),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.xl),
        const AppSectionHeader(title: 'Có thể bạn biết'),
        const SizedBox(height: AppSpacing.sm),
        suggestionsAsync.when(
          loading: () => const Column(
            children: [
              AppSkeleton(height: 68),
              SizedBox(height: AppSpacing.xs),
              AppSkeleton(height: 68),
            ],
          ),
          error: (_, __) => AppErrorState(
            title: 'Không tải được gợi ý kết bạn',
            message: 'Kiểm tra kết nối mạng rồi thử tải lại.',
            onRetry: () => ref.invalidate(friendSuggestionsProvider),
          ),
          data: (suggestions) {
            if (suggestions.isEmpty) {
              return const Text(
                'Kết bạn thêm để Wafubi gợi ý những người bạn có thể biết.',
                style: AppTextStyles.bodyMedium,
              );
            }
            return AppSurface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < suggestions.length; i++)
                    _SuggestionRow(
                      suggestion: suggestions[i],
                      isSending:
                          sendingSuggestionIds.contains(suggestions[i].id),
                      isRequested:
                          requestedSuggestionIds.contains(suggestions[i].id),
                      showDivider: i < suggestions.length - 1,
                      onAdd: () => onAddSuggestion(suggestions[i]),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _PendingRequestRow extends StatelessWidget {
  final FriendRequest request;
  final bool isBusy;
  final bool showDivider;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  const _PendingRequestRow({
    required this.request,
    required this.isBusy,
    required this.showDivider,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AvatarBubble(
                    spec: resolveFriendAvatarSpec(request.fromUser.avatarUrl),
                    size: 44,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.fromUser.displayName,
                          style: AppTextStyles.titleMedium,
                          softWrap: true,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '@${request.fromUser.username}',
                          style: AppTextStyles.labelSmall,
                          softWrap: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  AppButton.primary(
                    label: 'Chấp nhận',
                    isLoading: isBusy,
                    onPressed: isBusy ? null : onAccept,
                  ),
                  AppButton.secondary(
                    label: 'Từ chối',
                    onPressed: isBusy ? null : onDecline,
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
}

class _SuggestionRow extends StatelessWidget {
  final SuggestedFriend suggestion;
  final bool isSending;
  final bool isRequested;
  final bool showDivider;
  final VoidCallback onAdd;

  const _SuggestionRow({
    required this.suggestion,
    required this.isSending,
    required this.isRequested,
    required this.showDivider,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final subtitle = suggestion.mutualFriends > 0
        ? '${suggestion.mutualFriends} bạn chung'
        : '@${suggestion.username}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AvatarBubble(
                    spec: resolveFriendAvatarSpec(suggestion.avatarUrl),
                    size: 40,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          suggestion.displayName,
                          style: AppTextStyles.titleMedium,
                          softWrap: true,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: AppTextStyles.labelSmall,
                          softWrap: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (isRequested)
                const AppButton.secondary(
                  label: 'Đã gửi lời mời',
                  icon: Icons.check_rounded,
                  onPressed: null,
                )
              else
                AppButton.secondary(
                  label: 'Kết bạn',
                  icon: Icons.person_add_outlined,
                  isLoading: isSending,
                  onPressed: isSending ? null : onAdd,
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

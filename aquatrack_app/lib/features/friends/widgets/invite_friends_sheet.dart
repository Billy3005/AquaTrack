import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../providers/friends_provider.dart';
import '../services/social_service.dart';

/// Bottom sheet displaying the user's referral code with copy and share actions
/// (ADR-0007).
Future<void> showInviteFriendsSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _InviteFriendsSheet(),
  );
}

String _inviteMessage(String code) =>
    'Mình đang dùng Wafubi để uống nước đều mỗi ngày.\n'
    'Tải ứng dụng và nhập mã giới thiệu "$code" để nhận 50 xu chào mừng nhé!';

class _InviteFriendsSheet extends ConsumerStatefulWidget {
  const _InviteFriendsSheet();

  @override
  ConsumerState<_InviteFriendsSheet> createState() =>
      _InviteFriendsSheetState();
}

class _InviteFriendsSheetState extends ConsumerState<_InviteFriendsSheet> {
  late Future<ReferralInfo> _future;

  @override
  void initState() {
    super.initState();
    _future = _loadReferral();
  }

  Future<ReferralInfo> _loadReferral() {
    return ref.read(socialServiceProvider).getReferral();
  }

  void _retry() {
    setState(() {
      _future = _loadReferral();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppBottomSheetScaffold(
      title: 'Mời bạn bè',
      subtitle:
          'Bạn mới nhập mã sẽ nhận 50 xu chào mừng, còn bạn hoàn thành nhiệm vụ Đại Sứ mỗi tuần.',
      child: FutureBuilder<ReferralInfo>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSkeleton(height: 60),
                SizedBox(height: AppSpacing.sm),
                AppSkeleton(height: 48, borderRadius: AppRadius.pill),
              ],
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return AppErrorState(
              title: 'Không tải được mã giới thiệu',
              message: 'Kiểm tra kết nối mạng rồi thử tải lại.',
              onRetry: _retry,
            );
          }
          return _buildContent(snapshot.data!);
        },
      ),
    );
  }

  Widget _buildContent(ReferralInfo info) {
    final invitedText = info.invitedCount == 0
        ? 'Bạn chưa mời ai. Hãy chia sẻ mã để bắt đầu.'
        : 'Đã mời ${info.invitedCount} người, ${info.validatedCount} người đang dùng.';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSurface(
          raised: true,
          borderColor: AppColors.cyan.withValues(alpha: 0.45),
          onTap: () => _copyCode(info.code),
          semanticLabel: 'Sao chép mã giới thiệu ${info.code}',
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Mã giới thiệu của bạn',
                      style: AppTextStyles.labelSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info.code,
                      style: AppTextStyles.headlineMedium.copyWith(
                        letterSpacing: 1.2,
                        fontFeatures: AppTextStyles.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(
                Icons.copy_rounded,
                size: 20,
                color: AppColors.cyanLight,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppButton.primary(
          label: 'Chia sẻ lời mời',
          icon: Icons.share_outlined,
          expand: true,
          onPressed: () => _share(info.code),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          invitedText,
          style: AppTextStyles.bodyMedium,
          softWrap: true,
        ),
      ],
    );
  }

  void _copyCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    HapticFeedback.lightImpact();
    if (!mounted) return;
    AppSnackBar.showSuccess(context, 'Đã sao chép mã giới thiệu.');
  }

  void _share(String code) {
    HapticFeedback.lightImpact();
    Share.share(_inviteMessage(code), subject: 'Cùng uống nước với Wafubi');
  }
}

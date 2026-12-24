import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/session.dart';
import '../../core/repositories/auth_repository.dart';
import '../../core/repositories/user_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/level_name.dart';
import '../../core/utils/number_format.dart';
import '../../shared/utils/friendly_error.dart';
import '../../shared/widgets/coin_badge.dart';
import '../../shared/widgets/ui/ui.dart';
import '../avatars/avatar_collection_screen.dart';
import '../avatars/data/avatar_catalog.dart';
import '../avatars/providers/frames_provider.dart';
import '../avatars/widgets/aqua_avatar.dart';
import '../avatars/widgets/framed_avatar.dart';
import '../home/widgets/water_formula_info_sheet.dart';
import '../level/providers/level_provider.dart';
import '../reminders/data/reminder_slot.dart';
import '../reminders/providers/reminder_provider.dart';
import '../reminders/widgets/reminder_sheets.dart';
import 'edit_body_info_screen.dart';
import 'providers/profile_provider.dart';
import 'widgets/delete_account_dialog.dart';

/// Opens the profile at the reminder schedule.
const kProfileRemindersRoute = '/profile?section=reminders';

/// Profile screen answering "is my information right, and how do I change a
/// setting?" in the "Mực nước" design language.
///
/// Order: identity (avatar, name, level) -> daily goal with formula explanation
/// -> body information with one edit button -> reminders -> avatar collection
/// -> account actions (sign-out and permanent deletion with confirmations).
class ProfileScreenRedesign extends ConsumerStatefulWidget {
  /// Brings the reminder schedule into view once the profile is loaded.
  final bool openReminders;

  const ProfileScreenRedesign({super.key, this.openReminders = false});

  @override
  ConsumerState<ProfileScreenRedesign> createState() =>
      _ProfileScreenRedesignState();
}

class _ProfileScreenRedesignState extends ConsumerState<ProfileScreenRedesign> {
  bool _signingOut = false;
  bool _deletingAccount = false;
  final _remindersKey = GlobalKey();
  late bool _reminderScrollPending = widget.openReminders;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = ref.read(profileNotifierProvider);
      if (!current.isLoaded && !current.loadFailed) {
        ref.read(profileNotifierProvider.notifier).refreshProfile();
      }
    });
  }

  void _navigateToEditBodyInfo() {
    // Over the tabs, so that leaving always asks about unsaved changes.
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const EditBodyInfoScreen()),
    );
  }

  void _openCollection() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AvatarCollectionScreen()),
    );
  }

  Future<void> _handleSignOut() async {
    if (_signingOut) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.surfaceAll,
          side: BorderSide(color: AppColors.borderColor),
        ),
        title: const Text(
          'Xác nhận đăng xuất',
          style: AppTextStyles.headlineSmall,
        ),
        content: const Text(
          'Bạn có chắc muốn đăng xuất khỏi Wafubi?',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          AppButton.text(
            label: 'Hủy',
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              minimumSize: const Size(
                AppSpacing.minTouchTarget,
                AppSpacing.minTouchTarget,
              ),
              foregroundColor: AppColors.error,
            ),
            child: const Text('Đăng xuất', style: AppTextStyles.labelLarge),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _signingOut = true);

    try {
      await AuthRepository().logout();
      if (!mounted) return;
      resetUserSession(ref);
      context.go('/login');
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        friendlyErrorMessage(
          e,
          fallback: 'Không thể đăng xuất lúc này. Vui lòng thử lại.',
        ),
      );
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Future<void> _handleDeleteAccount() async {
    if (_deletingAccount) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const DeleteAccountDialog(),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _deletingAccount = true);

    try {
      await UserRepository().deleteAccount();
      await AuthRepository().logout();
      if (!mounted) return;
      resetUserSession(ref);
      context.go('/login');
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        friendlyErrorMessage(
          e,
          fallback:
              'Không xóa được tài khoản. Kiểm tra kết nối mạng rồi thử lại.',
        ),
        actionLabel: 'Thử lại',
        onAction: _handleDeleteAccount,
      );
    } finally {
      if (mounted) setState(() => _deletingAccount = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileNotifierProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: _buildBody(profile),
      ),
    );
  }

  Widget _buildBody(ProfileState profile) {
    if (!profile.isLoaded && !profile.loadFailed) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: const [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AppSkeleton(width: 110, height: 28),
              AppSkeleton(width: 88, height: 36, borderRadius: AppRadius.pill),
            ],
          ),
          SizedBox(height: AppSpacing.md),
          AppSkeleton(height: 132),
          SizedBox(height: AppSpacing.xl),
          AppSkeleton(width: 160, height: 22),
          SizedBox(height: AppSpacing.sm),
          AppSkeleton(height: 116),
          SizedBox(height: AppSpacing.xl),
          AppSkeleton(width: 160, height: 22),
          SizedBox(height: AppSpacing.sm),
          AppSkeleton(height: 220),
        ],
      );
    }

    if (!profile.isLoaded && profile.loadFailed) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppErrorState(
            title: 'Không tải được hồ sơ',
            message: 'Kiểm tra kết nối mạng rồi thử tải lại.',
            onRetry: () =>
                ref.read(profileNotifierProvider.notifier).refreshProfile(),
          ),
        ),
      );
    }

    final reminderState = ref.watch(reminderProvider);
    _showRemindersIfAsked();

    return RefreshIndicator(
      color: AppColors.cyan,
      backgroundColor: AppColors.surface,
      onRefresh: () => Future.wait([
        ref.read(profileNotifierProvider.notifier).refreshProfile(),
        ref.read(levelNotifierProvider.notifier).reloadFromApi(),
      ]),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopBar(profile),
            const SizedBox(height: AppSpacing.md),
            _buildIdentitySection(profile),
            const SizedBox(height: AppSpacing.xl),
            _buildDailyGoalSection(profile),
            const SizedBox(height: AppSpacing.xl),
            _buildBodyInfoSection(profile),
            const SizedBox(height: AppSpacing.xl),
            KeyedSubtree(
              key: _remindersKey,
              child: _buildReminderSection(reminderState),
            ),
            const SizedBox(height: AppSpacing.xl),
            _buildCollectionSection(profile),
            const SizedBox(height: AppSpacing.xl),
            _buildAccountSection(),
          ],
        ),
      ),
    );
  }

  /// Scrolls to the schedule once, on the first frame that shows the profile.
  void _showRemindersIfAsked() {
    if (!_reminderScrollPending) return;
    _reminderScrollPending = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _remindersKey.currentContext;
      if (target != null) Scrollable.ensureVisible(target);
    });
  }

  Widget _buildTopBar(ProfileState profile) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        Semantics(
          container: true,
          header: true,
          child: const Text('Hồ sơ', style: AppTextStyles.headlineLarge),
        ),
        CoinBadge(amount: profile.coins),
      ],
    );
  }

  Widget _buildIdentitySection(ProfileState profile) {
    final spec = avatarSpecOrDefault(profile.selectedAvatar);

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              FramedAvatar(
                spec: spec,
                frameId: ref.watch(wornFrameIdProvider),
                size: 68,
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName.isNotEmpty
                          ? profile.displayName
                          : 'Tài khoản của bạn',
                      style: AppTextStyles.headlineMedium,
                      softWrap: true,
                    ),
                    if (profile.userEmail.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        profile.userEmail,
                        style: AppTextStyles.bodyMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (profile.daysSinceJoined > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Tham gia ${profile.daysSinceJoined} ngày',
                        style: AppTextStyles.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _buildLevel(profile),
        ],
      ),
    );
  }

  /// XP comes from the server's own curve, the same numbers Home and Level
  /// show. Until they are known only the level is stated.
  Widget _buildLevel(ProfileState profile) {
    final level = ref.watch(levelNotifierProvider);
    if (level case AsyncData(:final value)) {
      return AppLevelBar(
        level: value.currentLevel,
        rankName: levelNameFor(value.currentLevel),
        currentXp: value.currentXP,
        nextLevelXp: value.nextLevelXP,
      );
    }
    return Text(
      'Cấp ${profile.currentLevel}, ${levelNameFor(profile.currentLevel)}',
      style: AppTextStyles.labelLarge.copyWith(color: AppColors.xpPurpleLight),
    );
  }

  Widget _buildDailyGoalSection(ProfileState profile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppSectionHeader(title: 'Mục tiêu mỗi ngày'),
        const SizedBox(height: AppSpacing.sm),
        AppSurface(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.xs,
                runSpacing: 2,
                children: [
                  Text(
                    formatThousands(profile.dailyGoalMl),
                    style: AppTextStyles.displaySmall.copyWith(
                      color: AppColors.cyanLight,
                      fontFeatures: AppTextStyles.tabularFigures,
                    ),
                  ),
                  Text(
                    'ml mỗi ngày',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Tính theo cân nặng, tuổi, giới tính, mức vận động và khí hậu nóng ẩm.',
                style: AppTextStyles.bodyMedium,
                softWrap: true,
              ),
              const SizedBox(height: AppSpacing.sm),
              AppButton.secondary(
                label: 'Xem cách tính',
                icon: Icons.info_outline_rounded,
                onPressed: () => showWaterFormulaInfoSheet(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBodyInfoSection(ProfileState profile) {
    final rows = <(String, String)>[
      ('Cân nặng và chiều cao', profile.weightHeightDisplay),
      ('Giới tính và tuổi', profile.genderAgeDisplay),
      ('Mức vận động', profile.activityLevelDisplay),
      ('Công việc', profile.jobTypeDisplay),
      ('Sức khỏe đặc biệt', profile.healthConditionsDisplay),
      ('Cà phê và rượu bia', profile.coffeealcoholDisplay),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Thông tin cơ thể',
          trailing: AppButton.text(
            flush: true,
            label: 'Chỉnh sửa',
            icon: Icons.edit_outlined,
            onPressed: _navigateToEditBodyInfo,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        AppSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                AppListRow(
                  title: rows[i].$1,
                  subtitle: rows[i].$2,
                  showDivider: i < rows.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReminderSection(ReminderState state) {
    final slots = state.slots;
    final trailingText = state.loading
        ? null
        : '${state.activeCount} / ${slots.length} đang bật';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Lịch nhắc nhở',
          trailingText: trailingText,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (state.blockedByPermission) ...[
          _ReminderProblemCard(
            message:
                'Quyền thông báo đang tắt nên sẽ không có lời nhắc nào. Hãy bật để nhận nhắc nhở.',
            actionLabel: 'Bật thông báo',
            onAction: () =>
                ref.read(reminderProvider.notifier).ensurePermission(),
          ),
          const SizedBox(height: AppSpacing.sm),
        ] else if (state.scheduleFailed) ...[
          _ReminderProblemCard(
            message:
                'Máy chưa nhận lịch nhắc nên sẽ không có thông báo nào. Hãy thử lại.',
            actionLabel: 'Đặt lại lịch nhắc',
            onAction: () => ref.read(reminderProvider.notifier).retrySchedule(),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (state.loading)
          const AppSkeleton(height: 120)
        else
          AppSurface(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                if (slots.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Chưa có mốc nhắc nào. Bạn có thể dùng gợi ý lịch hoặc tự thêm giờ nhắc.',
                        style: AppTextStyles.bodyMedium,
                        softWrap: true,
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < slots.length; i++)
                    _ReminderSlotRow(
                      slot: slots[i],
                      showDivider: true,
                      onEdit: () =>
                          showSlotEditSheet(context, ref, existing: slots[i]),
                      onToggle: () => ref
                          .read(reminderProvider.notifier)
                          .toggleSlot(slots[i].id),
                    ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      AppButton.secondary(
                        label: 'Gợi ý lịch',
                        icon: Icons.auto_awesome_outlined,
                        onPressed: () => showSuggestionSheet(context, ref),
                      ),
                      AppButton.secondary(
                        label: 'Thêm mốc nhắc',
                        icon: Icons.add_rounded,
                        onPressed: () => showSlotEditSheet(context, ref),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCollectionSection(ProfileState profile) {
    AvatarOwnership stateOf(AquaAvatarSpec spec) => avatarOwnership(
          spec,
          level: profile.currentLevel,
          longestStreak: profile.longestStreak,
          ownedAvatars: profile.ownedAvatars,
          equippedId: profile.selectedAvatar,
        );

    final ownedCount = kAvatarCatalog
        .where((a) => stateOf(a) != AvatarOwnership.locked)
        .length;
    final preview = kAvatarCatalog.take(4).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Bộ sưu tập ảnh đại diện',
          trailingText: '$ownedCount / ${kAvatarCatalog.length} đã mở',
        ),
        const SizedBox(height: AppSpacing.sm),
        AppSurface(
          onTap: _openCollection,
          semanticLabel:
              'Mở bộ sưu tập ảnh đại diện, đã mở $ownedCount trên ${kAvatarCatalog.length}',
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final spec in preview)
                      AquaAvatar(
                        spec: spec,
                        size: 44,
                        silhouette: stateOf(spec) == AvatarOwnership.locked,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionHeader(title: 'Tài khoản'),
        const SizedBox(height: AppSpacing.sm),
        AppButton.secondary(
          label: 'Đăng xuất',
          icon: Icons.logout_rounded,
          isLoading: _signingOut,
          expand: true,
          onPressed: _signingOut ? null : _handleSignOut,
        ),
        const SizedBox(height: AppSpacing.xs),
        Center(
          child: TextButton(
            onPressed: _deletingAccount ? null : _handleDeleteAccount,
            style: TextButton.styleFrom(
              minimumSize: const Size(
                AppSpacing.minTouchTarget,
                AppSpacing.minTouchTarget,
              ),
              foregroundColor: AppColors.error,
            ),
            child: Text(
              _deletingAccount ? 'Đang xóa tài khoản...' : 'Xóa tài khoản',
              style: AppTextStyles.labelLarge.copyWith(color: AppColors.error),
            ),
          ),
        ),
      ],
    );
  }
}

/// Why no reminder will arrive, and the one thing that fixes it.
class _ReminderProblemCard extends StatelessWidget {
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _ReminderProblemCard({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      borderColor: AppColors.warning.withValues(alpha: 0.6),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.notifications_off_outlined,
                color: AppColors.warning,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  message,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  softWrap: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton.primary(
            label: actionLabel,
            expand: true,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}

class _ReminderSlotRow extends StatelessWidget {
  final ReminderSlot slot;
  final bool showDivider;
  final VoidCallback onEdit;
  final VoidCallback onToggle;

  const _ReminderSlotRow({
    required this.slot,
    required this.showDivider,
    required this.onEdit,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return AppListRow(
      leading: Container(
        // The font's digits differ in width; this keeps the labels aligned.
        constraints: BoxConstraints(
          minWidth: MediaQuery.textScalerOf(context).scale(62),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: slot.enabled
              ? AppColors.cyan.withValues(alpha: 0.14)
              : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: slot.enabled
                ? AppColors.cyan.withValues(alpha: 0.45)
                : AppColors.borderColor,
          ),
        ),
        child: Text(
          slot.timeLabel,
          textAlign: TextAlign.center,
          style: AppTextStyles.labelLarge.copyWith(
            color: slot.enabled ? AppColors.cyanLight : AppColors.textSecondary,
            fontFeatures: AppTextStyles.tabularFigures,
          ),
        ),
      ),
      title: slot.label,
      subtitle: 'Giọng: ${slot.tone.label}',
      // Merged so the switch itself carries the name, not the row around it.
      trailing: MergeSemantics(
        child: Semantics(
          label: 'Nhắc lúc ${slot.timeLabel}, ${slot.label}',
          child: Switch(
            value: slot.enabled,
            onChanged: (_) => onToggle(),
          ),
        ),
      ),
      showDivider: showDivider,
      onTap: onEdit,
    );
  }
}

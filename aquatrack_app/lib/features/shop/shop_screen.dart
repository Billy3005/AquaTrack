import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../shared/utils/friendly_error.dart';
import '../../shared/widgets/coin_badge.dart';
import '../../shared/widgets/ui/ui.dart';
import '../avatars/data/avatar_catalog.dart';
import '../avatars/widgets/aqua_avatar.dart';
import '../profile/providers/profile_provider.dart';
import 'providers/shop_providers.dart';

/// Formats an integer with Vietnamese dot thousand separators (e.g. `1.250`).
String formatShopNumber(int value) {
  return value.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]}.',
      );
}

/// Cửa hàng — coin storefront (ADR 0004) selling Streak Freeze and
/// coin-purchasable avatars in the "Mực nước" design language.
///
/// Loading and error states are driven directly by [profileNotifierProvider]
/// (`isLoaded` / `loadFailed`) and [streakFreezeStatusProvider] so unknown
/// balances never appear as `0 xu` or `"Thiếu 300 xu"`.
class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key});

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  String? _busyId;

  static final List<AquaAvatarSpec> _coinAvatars =
      kAvatarCatalog.where((a) => a.unlock.coinPrice != null).toList();

  void _goBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _openMissions() {
    try {
      context.go('/missions');
    } catch (_) {
      // No GoRouter attached (e.g. standalone widget test).
    }
  }

  Future<void> _buyAvatar(AquaAvatarSpec spec) async {
    if (_busyId != null) return;
    setState(() => _busyId = spec.id);
    try {
      await ref.read(profileNotifierProvider.notifier).purchaseAvatar(spec.id);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      AppSnackBar.showSuccess(context, 'Đã mở khóa ${spec.name}.');
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        friendlyErrorMessage(
          e,
          fallback: 'Chưa thể mua ${spec.name} lúc này. Vui lòng thử lại.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _buyFreeze() async {
    if (_busyId != null) return;
    setState(() => _busyId = 'freeze');
    try {
      await ref.read(profileNotifierProvider.notifier).purchaseStreakFreeze();
      ref.invalidate(streakFreezeStatusProvider);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      AppSnackBar.showSuccess(context, 'Đã mua Đóng băng chuỗi.');
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        friendlyErrorMessage(
          e,
          fallback: 'Chưa thể mua Đóng băng chuỗi lúc này. Vui lòng thử lại.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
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
        children: [
          AppScreenHeader(title: 'Cửa hàng', onBack: _goBack),
          const SizedBox(height: AppSpacing.md),
          const AppSkeleton(height: 76),
          const SizedBox(height: AppSpacing.xl),
          const AppSkeleton(width: 140, height: 22),
          const SizedBox(height: AppSpacing.sm),
          const AppSkeleton(height: 128),
          const SizedBox(height: AppSpacing.xl),
          const AppSkeleton(width: 140, height: 22),
          const SizedBox(height: AppSpacing.sm),
          const AppSkeleton(height: 136),
          const SizedBox(height: AppSpacing.sm),
          const AppSkeleton(height: 136),
        ],
      );
    }

    if (!profile.isLoaded && profile.loadFailed) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          AppScreenHeader(title: 'Cửa hàng', onBack: _goBack),
          const SizedBox(height: AppSpacing.xl),
          AppErrorState(
            title: 'Không tải được số dư cửa hàng',
            message: 'Kiểm tra kết nối mạng rồi thử tải lại.',
            onRetry: () {
              ref.read(profileNotifierProvider.notifier).refreshProfile();
              ref.invalidate(streakFreezeStatusProvider);
            },
          ),
        ],
      );
    }

    final freezeAsync = ref.watch(streakFreezeStatusProvider);

    AvatarOwnership stateOf(AquaAvatarSpec spec) => avatarOwnership(
          spec,
          level: profile.currentLevel,
          longestStreak: profile.longestStreak,
          ownedAvatars: profile.ownedAvatars,
          equippedId: profile.selectedAvatar,
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        AppScreenHeader(
          title: 'Cửa hàng',
          onBack: _goBack,
        ),
        const SizedBox(height: AppSpacing.md),
        LargeCoinBadge(
          amount: profile.coins,
          subtitle: 'Số dư hiện có',
          onTap: _openMissions,
        ),
        const SizedBox(height: AppSpacing.xl),
        const AppSectionHeader(title: 'Bảo vệ chuỗi ngày'),
        const SizedBox(height: AppSpacing.sm),
        _buildFreezeSection(freezeAsync, profile.coins),
        const SizedBox(height: AppSpacing.xl),
        const AppSectionHeader(title: 'Ảnh đại diện'),
        const SizedBox(height: AppSpacing.xxs),
        const Text(
          'Sau khi mua, bạn có thể trang bị trong Bộ sưu tập.',
          style: AppTextStyles.bodyMedium,
          softWrap: true,
        ),
        const SizedBox(height: AppSpacing.md),
        for (final tier in kTierOrder)
          ..._buildTierSection(tier, profile.coins, stateOf),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Giao diện và khung ảnh đại diện đang được phát triển và sẽ sớm ra mắt.',
          style: AppTextStyles.labelSmall.copyWith(
            color: AppColors.textSecondary,
          ),
          softWrap: true,
        ),
      ],
    );
  }

  Widget _buildFreezeSection(
    AsyncValue<StreakFreezeStatus> freezeAsync,
    int coins,
  ) {
    return freezeAsync.when(
      loading: () => const AppSkeleton(height: 128),
      error: (err, _) => AppErrorState(
        title: 'Không tải được trạng thái Đóng băng chuỗi',
        message: friendlyErrorMessage(
          err,
          fallback: 'Kiểm tra kết nối mạng rồi thử tải lại.',
        ),
        onRetry: () => ref.invalidate(streakFreezeStatusProvider),
      ),
      data: (status) {
        final price = status.price;
        final owned = status.owned;
        final busy = _busyId == 'freeze';
        final canAfford = coins >= price;
        final missing = (price - coins).clamp(0, price);

        return AppSurface(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.cyan.withValues(alpha: 0.14),
                      borderRadius: AppRadius.surfaceAll,
                    ),
                    child: const Icon(
                      Icons.ac_unit_rounded,
                      color: AppColors.cyanLight,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Đóng băng chuỗi',
                          style: AppTextStyles.titleLarge,
                          softWrap: true,
                        ),
                        SizedBox(height: AppSpacing.xxs),
                        Text(
                          'Tự động giữ chuỗi ngày nếu bạn lỡ quên uống đủ nước, dùng một lần rồi có thể mua lại.',
                          style: AppTextStyles.bodyMedium,
                          softWrap: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _buildPurchaseFooter(
                owned: owned,
                busy: busy,
                canAfford: canAfford,
                price: price,
                missing: missing,
                onBuy: _buyFreeze,
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildTierSection(
    AquaTier tier,
    int coins,
    AvatarOwnership Function(AquaAvatarSpec) stateOf,
  ) {
    final items = _coinAvatars.where((a) => a.tier == tier).toList();
    if (items.isEmpty) return const [];
    final tierStyle = kAquaTiers[tier]!;

    return [
      Text(
        tierStyle.name,
        style: AppTextStyles.titleMedium.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      AppSurface(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++)
              _ShopAvatarRow(
                spec: items[i],
                ownership: stateOf(items[i]),
                coins: coins,
                busy: _busyId == items[i].id,
                anyBusy: _busyId != null,
                showDivider: i < items.length - 1,
                onBuy: () => _buyAvatar(items[i]),
              ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
    ];
  }

  Widget _buildPurchaseFooter({
    required bool owned,
    required bool busy,
    required bool canAfford,
    required int price,
    required int missing,
    required VoidCallback onBuy,
  }) {
    if (owned) {
      return Row(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            size: 18,
            color: AppColors.success,
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            'Đã sở hữu',
            style: AppTextStyles.labelLarge.copyWith(color: AppColors.success),
          ),
        ],
      );
    }

    if (canAfford) {
      return AppButton.primary(
        label: 'Mua, ${formatShopNumber(price)} xu',
        isLoading: busy,
        expand: true,
        onPressed: _busyId == null ? onBuy : null,
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: AppRadius.surfaceAll,
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.monetization_on_outlined,
            size: 18,
            color: AppColors.warning,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              'Thiếu ${formatShopNumber(missing)} xu (giá ${formatShopNumber(price)} xu)',
              style: AppTextStyles.labelMedium.copyWith(
                color: AppColors.textPrimary,
                fontFeatures: AppTextStyles.tabularFigures,
              ),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShopAvatarRow extends StatelessWidget {
  final AquaAvatarSpec spec;
  final AvatarOwnership ownership;
  final int coins;
  final bool busy;
  final bool anyBusy;
  final bool showDivider;
  final VoidCallback onBuy;

  const _ShopAvatarRow({
    required this.spec,
    required this.ownership,
    required this.coins,
    required this.busy,
    required this.anyBusy,
    required this.showDivider,
    required this.onBuy,
  });

  @override
  Widget build(BuildContext context) {
    final owned = ownership != AvatarOwnership.locked;
    final price = spec.unlock.coinPrice!;
    final canAfford = coins >= price;
    final missing = (price - coins).clamp(0, price);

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
                  AvatarBubble(spec: spec, size: 56),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          spec.name,
                          style: AppTextStyles.titleMedium,
                          softWrap: true,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          spec.desc,
                          style: AppTextStyles.bodyMedium,
                          softWrap: true,
                        ),
                        if (!owned && spec.unlock.levelReq != null) ...[
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            'Hoặc mở miễn phí ở cấp ${spec.unlock.levelReq}',
                            style: AppTextStyles.labelSmall.copyWith(
                              color: AppColors.xpPurpleLight,
                            ),
                            softWrap: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (owned)
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      ownership == AvatarOwnership.equipped
                          ? 'Đang dùng'
                          : 'Đã sở hữu',
                      style: AppTextStyles.labelLarge.copyWith(
                        color: AppColors.success,
                      ),
                    ),
                  ],
                )
              else if (canAfford)
                AppButton.primary(
                  label: 'Mua, ${formatShopNumber(price)} xu',
                  isLoading: busy,
                  expand: true,
                  onPressed: anyBusy ? null : onBuy,
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: AppRadius.surfaceAll,
                    border: Border.all(color: AppColors.borderColor),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.monetization_on_outlined,
                        size: 18,
                        color: AppColors.warning,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          'Thiếu ${formatShopNumber(missing)} xu (giá ${formatShopNumber(price)} xu)',
                          style: AppTextStyles.labelMedium.copyWith(
                            color: AppColors.textPrimary,
                            fontFeatures: AppTextStyles.tabularFigures,
                          ),
                          softWrap: true,
                        ),
                      ),
                    ],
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

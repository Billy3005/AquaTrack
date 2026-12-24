import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../shared/widgets/coin_badge.dart';
import '../../shared/widgets/ui/ui.dart';
import '../profile/providers/profile_provider.dart';
import 'data/avatar_catalog.dart';
import 'widgets/aqua_avatar.dart';

/// Formats an integer with Vietnamese dot thousand separators (e.g. `2.500`).
String formatAvatarNumber(int value) {
  return value.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]}.',
      );
}

/// Plain Vietnamese unlock instruction shown on locked avatar tiles and sheets.
String formatAvatarUnlockHint(AquaAvatarSpec spec) {
  final u = spec.unlock;
  if (spec.isDefault) return 'Có sẵn từ đầu';
  if (u.levelReq != null && u.coinPrice != null) {
    return 'Cấp ${u.levelReq} hoặc ${formatAvatarNumber(u.coinPrice!)} xu';
  }
  if (u.coinPrice != null) {
    return 'Mua ${formatAvatarNumber(u.coinPrice!)} xu';
  }
  if (u.streakReq != null) {
    return 'Chuỗi ${u.streakReq} ngày';
  }
  if (u.levelReq != null) {
    return 'Đạt cấp ${u.levelReq}';
  }
  if (u.type == UnlockType.mission) {
    return 'Nhiệm vụ ${u.sub}';
  }
  return u.label;
}

/// Bộ sưu tập ảnh đại diện — lists all water-spirit forms grouped by tier with
/// clear owned / equipped / locked indicators (icon + text, never color alone),
/// one quiet progress waterline, and a detail sheet for equipping or buying.
class AvatarCollectionScreen extends ConsumerWidget {
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final List<AquaAvatarSpec>? catalogOverride;

  const AvatarCollectionScreen({
    super.key,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.catalogOverride,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileNotifierProvider);
    final catalog = catalogOverride ?? kAvatarCatalog;
    final equipped = avatarSpecOrDefault(profile.selectedAvatar);

    AvatarOwnership stateOf(AquaAvatarSpec spec) => avatarOwnership(
          spec,
          level: profile.currentLevel,
          longestStreak: profile.longestStreak,
          ownedAvatars: profile.ownedAvatars,
          equippedId: profile.selectedAvatar,
        );

    final ownedCount =
        catalog.where((a) => stateOf(a) != AvatarOwnership.locked).length;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: _buildBody(
          context,
          ref,
          profile: profile,
          catalog: catalog,
          equipped: equipped,
          ownedCount: ownedCount,
          stateOf: stateOf,
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref, {
    required ProfileState profile,
    required List<AquaAvatarSpec> catalog,
    required AquaAvatarSpec equipped,
    required int ownedCount,
    required AvatarOwnership Function(AquaAvatarSpec) stateOf,
  }) {
    if (isLoading) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: const [
          AppScreenHeader(title: 'Bộ sưu tập'),
          SizedBox(height: AppSpacing.md),
          AppSkeleton(height: 120),
          SizedBox(height: AppSpacing.xl),
          AppSkeleton(width: 120, height: 22),
          SizedBox(height: AppSpacing.sm),
          AppSkeleton(height: 160),
          SizedBox(height: AppSpacing.sm),
          AppSkeleton(height: 160),
        ],
      );
    }

    if (errorMessage != null && errorMessage!.isNotEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          AppScreenHeader(
            title: 'Bộ sưu tập',
            trailing: CoinBadge(amount: profile.coins),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppErrorState(
            title: 'Không tải được bộ sưu tập',
            message: errorMessage!,
            onRetry: onRetry ??
                () =>
                    ref.read(profileNotifierProvider.notifier).refreshProfile(),
          ),
        ],
      );
    }

    final mediaWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final inlineCoins = mediaWidth >= 360 && textScale <= 1.2;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        AppScreenHeader(
          title: 'Bộ sưu tập',
          trailing: inlineCoins ? CoinBadge(amount: profile.coins) : null,
          onBack: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
        ),
        if (!inlineCoins) ...[
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: CoinBadge(amount: profile.coins),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (catalog.isNotEmpty) ...[
          _EquippedSummarySurface(
            equipped: equipped,
            ownedCount: ownedCount,
            total: catalog.length,
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
        if (catalog.isEmpty)
          const AppEmptyState(
            icon: Icons.collections_outlined,
            title: 'Chưa có ảnh đại diện nào',
            message: 'Bộ sưu tập ảnh đại diện sẽ sớm được cập nhật tại đây.',
          )
        else
          for (final tier in kTierOrder)
            ..._buildTierSection(
              context,
              ref,
              tier: tier,
              catalog: catalog,
              stateOf: stateOf,
            ),
        const SizedBox(height: AppSpacing.sm),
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

  List<Widget> _buildTierSection(
    BuildContext context,
    WidgetRef ref, {
    required AquaTier tier,
    required List<AquaAvatarSpec> catalog,
    required AvatarOwnership Function(AquaAvatarSpec) stateOf,
  }) {
    final items = catalog.where((a) => a.tier == tier).toList();
    if (items.isEmpty) return const [];
    final style = kAquaTiers[tier]!;
    final got = items.where((a) => stateOf(a) != AvatarOwnership.locked).length;

    return [
      AppSectionHeader(
        title: style.name,
        trailingText: '$got / ${items.length} đã mở',
      ),
      const SizedBox(height: AppSpacing.sm),
      _ResponsiveAvatarGrid(
        items: items,
        stateOf: stateOf,
        onTap: (spec) => _showDetail(context, spec),
      ),
      const SizedBox(height: AppSpacing.xl),
    ];
  }

  void _showDetail(BuildContext context, AquaAvatarSpec spec) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _AvatarDetailSheet(spec: spec),
    );
  }
}

class _EquippedSummarySurface extends StatelessWidget {
  final AquaAvatarSpec equipped;
  final int ownedCount;
  final int total;

  const _EquippedSummarySurface({
    required this.equipped,
    required this.ownedCount,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final progress = total > 0 ? ownedCount / total : 0.0;
    final tierStyle = equipped.tierStyle;

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AvatarBubble(spec: equipped, size: 72),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      equipped.name,
                      style: AppTextStyles.headlineMedium,
                      softWrap: true,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _TierPill(name: tierStyle.name),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.cyanLight,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'Đang dùng',
                                style: AppTextStyles.labelSmall.copyWith(
                                  color: AppColors.cyanLight,
                                  fontWeight: FontWeight.w600,
                                ),
                                softWrap: true,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppLevelBar.progress(
            label: 'Tiến độ bộ sưu tập',
            progressText: '$ownedCount / $total đã mở',
            progress: progress,
            fillColor: AppColors.xpPurple,
            crestColor: AppColors.xpPurpleLight,
          ),
        ],
      ),
    );
  }
}

class _TierPill extends StatelessWidget {
  final String name;
  const _TierPill({required this.name});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: AppRadius.pill,
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Text(
        name,
        style: AppTextStyles.labelSmall.copyWith(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ResponsiveAvatarGrid extends StatelessWidget {
  final List<AquaAvatarSpec> items;
  final AvatarOwnership Function(AquaAvatarSpec) stateOf;
  final ValueChanged<AquaAvatarSpec> onTap;

  const _ResponsiveAvatarGrid({
    required this.items,
    required this.stateOf,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final int columns;
        if (width >= 600) {
          columns = textScale >= 1.8 ? 2 : 3;
        } else if (width < 320 && textScale >= 1.3) {
          columns = 1;
        } else if (width < 360 && textScale >= 1.6) {
          columns = 1;
        } else {
          columns = 2;
        }

        final rows = <Widget>[];
        for (var i = 0; i < items.length; i += columns) {
          final slice = items.sublist(
            i,
            (i + columns).clamp(0, items.length),
          );
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < columns; j++) ...[
                    Expanded(
                      child: j < slice.length
                          ? _AvatarGridTile(
                              spec: slice[j],
                              state: stateOf(slice[j]),
                              onTap: () => onTap(slice[j]),
                            )
                          : const SizedBox.shrink(),
                    ),
                    if (j < columns - 1) const SizedBox(width: AppSpacing.sm),
                  ],
                ],
              ),
            ),
          );
          if (i + columns < items.length) {
            rows.add(const SizedBox(height: AppSpacing.sm));
          }
        }
        return Column(children: rows);
      },
    );
  }
}

class _AvatarGridTile extends StatefulWidget {
  final AquaAvatarSpec spec;
  final AvatarOwnership state;
  final VoidCallback onTap;

  const _AvatarGridTile({
    required this.spec,
    required this.state,
    required this.onTap,
  });

  @override
  State<_AvatarGridTile> createState() => _AvatarGridTileState();
}

class _AvatarGridTileState extends State<_AvatarGridTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final locked = widget.state == AvatarOwnership.locked;
    final equipped = widget.state == AvatarOwnership.equipped;

    final Color bg;
    final Color borderColor;
    final double borderWidth;
    final IconData statusIcon;
    final Color statusColor;
    final String statusLabel;

    if (equipped) {
      bg = AppColors.surfaceLight;
      borderColor = _focused ? AppColors.cyanLight : AppColors.cyan;
      borderWidth = 1.5;
      statusIcon = Icons.check_circle_rounded;
      statusColor = AppColors.cyanLight;
      statusLabel = 'Đang dùng';
    } else if (!locked) {
      bg = AppColors.surface;
      borderColor = _focused ? AppColors.cyanLight : AppColors.borderColor;
      borderWidth = _focused ? 2 : 1;
      statusIcon = Icons.check_rounded;
      statusColor = AppColors.success;
      statusLabel = 'Đã mở';
    } else {
      bg = AppColors.surface;
      borderColor = _focused ? AppColors.cyanLight : AppColors.dividerColor;
      borderWidth = _focused ? 2 : 1;
      statusIcon = Icons.lock_outline_rounded;
      statusColor = AppColors.textSecondary;
      statusLabel = formatAvatarUnlockHint(widget.spec);
    }

    final semanticText = locked
        ? '${widget.spec.name}, chưa mở khóa, $statusLabel'
        : '${widget.spec.name}, $statusLabel';

    return Semantics(
      button: true,
      selected: equipped,
      excludeSemantics: true,
      label: semanticText,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.surfaceAll,
          side: BorderSide(color: borderColor, width: borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (value) => setState(() => _focused = value),
          borderRadius: AppRadius.surfaceAll,
          focusColor: AppColors.cyanLight.withValues(alpha: 0.14),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: AquaAvatar(
                    spec: widget.spec,
                    size: 72,
                    silhouette: locked,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  widget.spec.name,
                  style: AppTextStyles.titleMedium.copyWith(
                    color: locked
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                  softWrap: true,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        statusIcon,
                        size: 15,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        statusLabel,
                        style: AppTextStyles.labelSmall.copyWith(
                          color: statusColor,
                          fontWeight:
                              locked ? FontWeight.w500 : FontWeight.w600,
                          fontFeatures: AppTextStyles.tabularFigures,
                        ),
                        softWrap: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet displaying avatar artwork, lore, unlock condition, and equip /
/// buy actions with double-tap protection.
class _AvatarDetailSheet extends ConsumerStatefulWidget {
  final AquaAvatarSpec spec;
  const _AvatarDetailSheet({required this.spec});

  @override
  ConsumerState<_AvatarDetailSheet> createState() => _AvatarDetailSheetState();
}

class _AvatarDetailSheetState extends ConsumerState<_AvatarDetailSheet> {
  bool _busy = false;

  Future<void> _equip() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(profileNotifierProvider.notifier)
          .updateAvatar(widget.spec.id);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      Navigator.of(context).maybePop();
      AppSnackBar.showSuccess(context, 'Đã chọn ${widget.spec.name}.');
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      AppSnackBar.showError(
        context,
        message.isNotEmpty
            ? message
            : 'Chưa thể trang bị ảnh đại diện. Vui lòng thử lại.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _purchase() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(profileNotifierProvider.notifier)
          .purchaseAvatar(widget.spec.id);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      AppSnackBar.showSuccess(context, 'Đã mở khóa ${widget.spec.name}.');
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      AppSnackBar.showError(
        context,
        message.isNotEmpty
            ? message
            : 'Chưa thể mua ${widget.spec.name}. Vui lòng thử lại.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final profile = ref.watch(profileNotifierProvider);
    final state = avatarOwnership(
      spec,
      level: profile.currentLevel,
      longestStreak: profile.longestStreak,
      ownedAvatars: profile.ownedAvatars,
      equippedId: profile.selectedAvatar,
    );

    return AppBottomSheetScaffold(
      title: spec.name,
      subtitle: spec.tierStyle.name,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: AvatarBubble(spec: spec, size: 128)),
          const SizedBox(height: AppSpacing.md),
          Text(
            spec.desc,
            style: AppTextStyles.bodyLarge,
            softWrap: true,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppSurface(
            raised: true,
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Row(
              children: [
                Icon(
                  _unlockIcon(spec.unlock.type),
                  size: 18,
                  color: AppColors.cyanLight,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Cách mở khóa: ${formatAvatarUnlockHint(spec)}',
                    style: AppTextStyles.labelMedium.copyWith(
                      color: AppColors.textPrimary,
                    ),
                    softWrap: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _buildAction(spec, state, profile.coins),
        ],
      ),
    );
  }

  Widget _buildAction(
    AquaAvatarSpec spec,
    AvatarOwnership state,
    int coins,
  ) {
    if (state == AvatarOwnership.equipped) {
      return AppSurface(
        raised: true,
        borderColor: AppColors.cyan,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 20,
              color: AppColors.cyanLight,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'Đang sử dụng ảnh đại diện này',
              style: AppTextStyles.labelLarge.copyWith(
                color: AppColors.cyanLight,
              ),
            ),
          ],
        ),
      );
    }

    if (state == AvatarOwnership.owned) {
      return AppButton.primary(
        label: 'Trang bị',
        isLoading: _busy,
        expand: true,
        onPressed: _busy ? null : _equip,
      );
    }

    final unlock = spec.unlock;
    if (unlock.coinPrice != null) {
      final price = unlock.coinPrice!;
      if (coins >= price) {
        return AppButton.primary(
          label: 'Mua, ${formatAvatarNumber(price)} xu',
          isLoading: _busy,
          expand: true,
          onPressed: _busy ? null : _purchase,
        );
      }
      final missing = (price - coins).clamp(0, price);
      return AppSurface(
        raised: true,
        padding: const EdgeInsets.all(AppSpacing.sm),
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
                'Thiếu ${formatAvatarNumber(missing)} xu để mua (giá ${formatAvatarNumber(price)} xu).',
                style: AppTextStyles.bodyMedium.copyWith(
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

    return AppSurface(
      raised: true,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          const Icon(
            Icons.lock_outline_rounded,
            size: 18,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              unlock.type == UnlockType.mission
                  ? 'Hoàn thành nhiệm vụ ${unlock.sub} để mở khóa.'
                  : 'Cần ${formatAvatarUnlockHint(spec).toLowerCase()} để mở khóa.',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textPrimary,
              ),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }

  IconData _unlockIcon(UnlockType type) {
    switch (type) {
      case UnlockType.coin:
        return Icons.monetization_on_outlined;
      case UnlockType.streak:
        return Icons.local_fire_department_rounded;
      case UnlockType.mission:
        return Icons.flag_outlined;
      case UnlockType.level:
        return Icons.military_tech_outlined;
    }
  }
}

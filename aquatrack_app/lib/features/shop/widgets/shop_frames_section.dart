import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/utils/friendly_error.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../avatars/data/avatar_catalog.dart';
import '../../avatars/data/frame_catalog.dart';
import '../../avatars/providers/frames_provider.dart';
import '../../avatars/widgets/avatar_frame.dart';
import '../../avatars/widgets/framed_avatar.dart';

/// Avatar frames in the Shop. Each one is shown on the user's own avatar, and
/// opens a larger preview where it can be bought, put on or taken off.
class ShopFramesSection extends ConsumerWidget {
  final AquaAvatarSpec avatar;

  /// Called after coins were spent, so the balance on the page can refresh.
  final VoidCallback? onCoinsSpent;

  const ShopFramesSection({super.key, required this.avatar, this.onCoinsSpent});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionHeader(title: 'Khung ảnh đại diện'),
        const SizedBox(height: AppSpacing.xxs),
        const Text(
          'Chạm vào một khung để thử với ảnh của bạn.',
          style: AppTextStyles.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        ref.watch(framesProvider).when(
              loading: () => const AppSkeleton(height: 320),
              error: (error, _) => AppErrorState(
                title: 'Không tải được khung ảnh',
                message: friendlyErrorMessage(
                  error,
                  fallback: 'Kiểm tra kết nối mạng rồi thử tải lại.',
                ),
                onRetry: () => ref.invalidate(framesProvider),
              ),
              data: (shop) => _FrameGrid(
                shop: shop,
                avatar: avatar,
                onOpen: (frame) => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => _FrameSheet(
                    frame: frame,
                    avatar: avatar,
                    onCoinsSpent: onCoinsSpent,
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _FrameGrid extends StatelessWidget {
  final FrameShop shop;
  final AquaAvatarSpec avatar;
  final ValueChanged<AvatarFrameStyle> onOpen;

  const _FrameGrid({
    required this.shop,
    required this.avatar,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 6 : (largeText ? 2 : 3);
        const gap = AppSpacing.xs;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final offer in shop.offers)
              SizedBox(width: width, child: _tile(offer)),
          ],
        );
      },
    );
  }

  Widget _tile(FrameOffer offer) {
    final worn = shop.worn == offer.frame;
    final status = worn
        ? 'Đang đeo'
        : offer.owned
            ? 'Đã có'
            : '${offer.price} xu';
    return AppSurface(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxs,
        vertical: AppSpacing.sm,
      ),
      borderColor: worn ? AppColors.cyan : null,
      semanticLabel: 'Khung ${offer.frame.displayName}, $status',
      onTap: () => onOpen(offer.frame),
      child: ExcludeSemantics(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: FramedAvatar(
                spec: avatar,
                frameId: offer.frame.id,
                size: 56,
              ),
            ),
            Text(
              offer.frame.displayName,
              style: AppTextStyles.labelLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 2),
            Text(
              status,
              style: AppTextStyles.labelMedium.copyWith(
                color: worn
                    ? AppColors.cyanLight
                    : offer.owned
                        ? AppColors.success
                        : AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _FrameSheet extends ConsumerStatefulWidget {
  final AvatarFrameStyle frame;
  final AquaAvatarSpec avatar;
  final VoidCallback? onCoinsSpent;

  const _FrameSheet({
    required this.frame,
    required this.avatar,
    this.onCoinsSpent,
  });

  @override
  ConsumerState<_FrameSheet> createState() => _FrameSheetState();
}

class _FrameSheetState extends ConsumerState<_FrameSheet> {
  bool _busy = false;

  /// Shown inside the sheet: a snack bar would hide behind it.
  String? _error;

  Future<void> _run(
    Future<FrameShop> Function(FramesNotifier frames) action, {
    required String failure,
    bool spendsCoins = false,
    bool close = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(ref.read(framesProvider.notifier));
      HapticFeedback.lightImpact();
      if (spendsCoins) widget.onCoinsSpent?.call();
      if (close && mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() => _error = friendlyErrorMessage(error, fallback: failure));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.frame;
    final shop = ref.watch(framesProvider).valueOrNull;
    if (shop == null) return const SizedBox.shrink();
    final offer = shop.offerFor(frame);

    return AppBottomSheetScaffold(
      title: 'Khung ${frame.displayName}',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
              child: Semantics(
                image: true,
                label: 'Ảnh đại diện của bạn trong khung ${frame.displayName}',
                child: FramedAvatar(
                  spec: widget.avatar,
                  frameId: frame.id,
                  size: 148,
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.error,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          _action(shop, offer),
        ],
      ),
    );
  }

  Widget _action(FrameShop shop, FrameOffer offer) {
    if (shop.worn == offer.frame) {
      return AppButton.secondary(
        label: 'Tháo khung',
        expand: true,
        isLoading: _busy,
        onPressed: () => _run(
          (frames) => frames.wear(null),
          failure: 'Chưa tháo được khung. Thử lại nhé.',
        ),
      );
    }
    if (offer.owned) {
      return AppButton.primary(
        label: 'Đeo khung này',
        expand: true,
        isLoading: _busy,
        onPressed: () => _run(
          (frames) => frames.wear(offer.frame),
          failure: 'Chưa đeo được khung. Thử lại nhé.',
          close: true,
        ),
      );
    }
    final missing = offer.price - shop.coins;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          missing > 0
              ? 'Còn thiếu $missing xu. Làm nhiệm vụ để kiếm thêm.'
              : 'Bạn đang có ${shop.coins} xu.',
          style: AppTextStyles.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton.primary(
          label: 'Mua, ${offer.price} xu',
          expand: true,
          isLoading: _busy,
          onPressed: missing > 0
              ? null
              : () => _run(
                    (frames) => frames.buy(offer.frame),
                    failure: 'Chưa mua được khung này. Thử lại nhé.',
                    spendsCoins: true,
                  ),
        ),
      ],
    );
  }
}

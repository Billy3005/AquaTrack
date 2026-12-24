import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/number_format.dart';

/// Shared compact coin balance pill that opens `/shop` on tap.
///
/// Maintains a 48 dp accessible touch target, >= 12 px tabular numerals,
/// visible keyboard focus, and respects [AppMotion.reduceMotion].
class CoinBadge extends StatefulWidget {
  final int amount;
  final double? size;
  final bool showPlusButton;
  final VoidCallback? onTap;

  const CoinBadge({
    super.key,
    required this.amount,
    this.size,
    this.showPlusButton = false,
    this.onTap,
  });

  @override
  State<CoinBadge> createState() => _CoinBadgeState();
}

class _CoinBadgeState extends State<CoinBadge> {
  bool _focused = false;

  void _handleTap() {
    HapticFeedback.lightImpact();
    if (widget.onTap != null) {
      widget.onTap!();
    } else {
      context.push('/shop');
    }
  }

  @override
  Widget build(BuildContext context) {
    final iconSize = (widget.size ?? 16.0).clamp(14.0, 24.0);
    final fontSize = ((widget.size ?? 14.0) * 0.92).clamp(12.0, 18.0);
    final formatted = _formatCoinCompact(widget.amount);

    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      onTap: _handleTap,
      label: '${formatThousands(widget.amount)} xu, mở cửa hàng',
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTouchTarget,
          minWidth: AppSpacing.minTouchTarget,
        ),
        child: Center(
          widthFactor: 1,
          child: Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.pill,
              side: BorderSide(
                color: _focused
                    ? AppColors.cyanLight
                    : AppColors.warning.withValues(alpha: 0.45),
                width: _focused ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _handleTap,
              onFocusChange: (value) => setState(() => _focused = value),
              borderRadius: AppRadius.pill,
              focusColor: AppColors.cyanLight.withValues(alpha: 0.16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.monetization_on_rounded,
                      size: iconSize,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$formatted xu',
                      style: AppTextStyles.labelSmall.copyWith(
                        fontSize: fontSize,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                        fontFeatures: AppTextStyles.tabularFigures,
                      ),
                    ),
                    if (widget.showPlusButton) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: AppColors.warning,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Larger coin balance row for prominent displays such as wallet or shop cards.
class LargeCoinBadge extends StatefulWidget {
  final int amount;
  final VoidCallback? onTap;
  final String? subtitle;

  /// Read out after the balance: where a tap leads.
  final String actionLabel;

  const LargeCoinBadge({
    super.key,
    required this.amount,
    this.onTap,
    this.subtitle,
    this.actionLabel = 'mở cửa hàng',
  });

  @override
  State<LargeCoinBadge> createState() => _LargeCoinBadgeState();
}

class _LargeCoinBadgeState extends State<LargeCoinBadge> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final fullAmount = formatThousands(widget.amount);
    final onTap = widget.onTap ?? () => context.push('/shop');

    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label:
          '${widget.subtitle ?? 'Số dư hiện có'}: $fullAmount xu, ${widget.actionLabel}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.surfaceAll,
            side: BorderSide(
              color: _focused
                  ? AppColors.cyanLight
                  : AppColors.warning.withValues(alpha: 0.4),
              width: _focused ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: AppRadius.surfaceAll,
            focusColor: AppColors.cyanLight.withValues(alpha: 0.14),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.monetization_on_rounded,
                      color: AppColors.warning,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.subtitle != null)
                          Text(
                            widget.subtitle!,
                            style: AppTextStyles.labelSmall.copyWith(
                              color: AppColors.textSecondary,
                            ),
                            softWrap: true,
                          ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          children: [
                            Text(
                              fullAmount,
                              style: AppTextStyles.headlineLarge.copyWith(
                                fontFeatures: AppTextStyles.tabularFigures,
                              ),
                            ),
                            Text(
                              'xu',
                              style: AppTextStyles.titleSmall.copyWith(
                                color: AppColors.warning,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _formatCoinCompact(int amount) {
  if (amount >= 1000000) {
    final text = (amount / 1000000)
        .toStringAsFixed(1)
        .replaceAll(RegExp(r'\.0$'), '')
        .replaceAll('.', ',');
    return '${text}M';
  }
  if (amount >= 10000) {
    final text = (amount / 1000)
        .toStringAsFixed(1)
        .replaceAll(RegExp(r'\.0$'), '')
        .replaceAll('.', ',');
    return '${text}K';
  }
  return formatThousands(amount);
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../providers/home_provider.dart';
import 'home_formatters.dart';

/// Today's drinks section on Home.
///
/// Distinguishes loading, error (with retry), empty, syncing, failed-to-save
/// ("Chưa lưu lên máy chủ" + "Thử lại"), and saved server entries.
class TodayDrinksSection extends StatelessWidget {
  final AsyncValue<List<TodayLogEntry>> logsAsync;
  final int confirmedTotalMl;
  final VoidCallback onRetryLoad;
  final ValueChanged<String> onRetryPendingLog;

  const TodayDrinksSection({
    super.key,
    required this.logsAsync,
    required this.confirmedTotalMl,
    required this.onRetryLoad,
    required this.onRetryPendingLog,
  });

  @override
  Widget build(BuildContext context) {
    final trailingSummary = logsAsync.whenOrNull(
      data: (entries) {
        final savedCount = entries
            .where((e) => e.syncStatus == IntakeSyncStatus.synced)
            .length;
        return '$savedCount lần, ${HomeFormatters.formatMl(confirmedTotalMl)} ml';
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Hôm nay',
          trailingText: trailingSummary,
        ),
        const SizedBox(height: AppSpacing.sm),
        logsAsync.when(
          loading: () => const _TodayDrinksSkeleton(),
          error: (_, __) => AppErrorState(
            title: 'Không tải được danh sách hôm nay',
            message: 'Kiểm tra kết nối mạng rồi thử tải lại.',
            retryLabel: 'Thử lại',
            onRetry: onRetryLoad,
          ),
          data: (entries) {
            if (entries.isEmpty) {
              return const AppEmptyState(
                icon: Icons.water_drop_outlined,
                title: 'Chưa ghi ly nào hôm nay',
                message: 'Chạm "Ghi 250 ml" ở trên để bắt đầu theo dõi.',
              );
            }

            return AppSurface(
              padding: EdgeInsets.zero,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < entries.length; i++)
                    _DrinkRow(
                      entry: entries[i],
                      showDivider: i < entries.length - 1,
                      onRetry: entries[i].id != null
                          ? () => onRetryPendingLog(entries[i].id!)
                          : null,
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

class _DrinkRow extends StatelessWidget {
  final TodayLogEntry entry;
  final bool showDivider;
  final VoidCallback? onRetry;

  const _DrinkRow({
    required this.entry,
    required this.showDivider,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isFailed = entry.isUnsaved;
    final isSyncing = entry.isSyncing;
    final time = HomeFormatters.formatTime(entry.loggedAt);
    final label = HomeFormatters.liquidLabel(entry.liquidType);

    final subtitleWidget = isFailed
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Lúc $time — ${entry.syncError ?? 'Chưa lưu lên máy chủ'}',
                style: AppTextStyles.labelSmall.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w600,
                ),
                softWrap: true,
              ),
              if (onRetry != null) ...[
                const SizedBox(height: AppSpacing.xs),
                AppButton.secondary(
                  label: 'Thử lại',
                  icon: Icons.refresh_rounded,
                  onPressed: onRetry,
                  semanticLabel: 'Thử lưu lại $label ${entry.volumeMl} ml',
                ),
              ],
            ],
          )
        : isSyncing
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.cyanLight,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Lúc $time, đang lưu lên máy chủ...',
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.cyanLight,
                      ),
                      softWrap: true,
                    ),
                  ),
                ],
              )
            : null;

    return AppListRow(
      leading: _DrinkLeadingIcon(
        liquidType: entry.liquidType,
        isFailed: isFailed,
      ),
      title: label,
      subtitle: subtitleWidget == null ? time : null,
      subtitleWidget: subtitleWidget,
      trailing: Text(
        '${HomeFormatters.formatMl(entry.volumeMl)} ml',
        style: AppTextStyles.titleMedium.copyWith(
          color: isFailed ? AppColors.textSecondary : AppColors.textPrimary,
          fontFeatures: AppTextStyles.tabularFigures,
        ),
      ),
      showDivider: showDivider,
      semanticLabel: isFailed
          ? '$label ${entry.volumeMl} mililit lúc $time, chưa lưu lên máy chủ'
          : isSyncing
              ? '$label ${entry.volumeMl} mililit lúc $time, đang lưu lên máy chủ'
              : '$label ${entry.volumeMl} mililit lúc $time',
    );
  }
}

class _DrinkLeadingIcon extends StatelessWidget {
  final String liquidType;
  final bool isFailed;

  const _DrinkLeadingIcon({
    required this.liquidType,
    required this.isFailed,
  });

  @override
  Widget build(BuildContext context) {
    final Color color;
    final IconData icon;

    if (isFailed) {
      color = AppColors.error;
      icon = Icons.cloud_off_rounded;
    } else {
      switch (liquidType) {
        case 'tea':
          color = AppColors.cyanLight;
          icon = Icons.emoji_food_beverage_outlined;
          break;
        case 'coffee':
          color = AppColors.xpPurpleLight;
          icon = Icons.coffee_outlined;
          break;
        case 'juice':
        case 'smoothie':
          color = AppColors.streakOrange;
          icon = Icons.local_drink_outlined;
          break;
        default:
          color = AppColors.cyan;
          icon = Icons.water_drop_outlined;
      }
    }

    return ExcludeSemantics(
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 18, color: color),
      ),
    );
  }
}

class _TodayDrinksSkeleton extends StatelessWidget {
  const _TodayDrinksSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải danh sách đồ uống hôm nay',
      child: const AppSurface(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            AppSkeleton(height: 20),
            SizedBox(height: AppSpacing.md),
            AppSkeleton(height: 20),
            SizedBox(height: AppSpacing.md),
            AppSkeleton(height: 20),
          ],
        ),
      ),
    );
  }
}

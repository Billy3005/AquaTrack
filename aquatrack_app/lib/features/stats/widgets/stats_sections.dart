import 'package:flutter/material.dart';

import '../../../core/repositories/stats_repository.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/app_button.dart';
import '../../../shared/widgets/ui/app_section_header.dart';
import '../../../shared/widgets/ui/app_surface.dart';
import '../providers/stats_provider.dart';
import 'stats_chart_card.dart';

/// Summary metric tiles for average daily intake, streak, and total volume.
class StatsSummaryMetrics extends StatelessWidget {
  final StatsData data;
  final VoidCallback onRetry;

  const StatsSummaryMetrics({
    super.key,
    required this.data,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final periodText = 'Tổng ${data.period.days} ngày qua';

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final stackVertically = constraints.maxWidth < 340 || textScale >= 1.5;

        final tiles = [
          _MetricTile(
            label: 'Trung bình ngày có ghi',
            value:
                data.hasAnyLogs ? formatStatsMl(data.averageIntake) : 'Chưa có',
            accentColor: AppColors.cyanLight,
          ),
          _MetricTile(
            label: 'Chuỗi ngày',
            value: data.streakFailed
                ? 'Không tải được'
                : '${data.streakDays} ngày',
            accentColor:
                data.streakFailed ? AppColors.error : AppColors.streakOrange,
            actionLabel: data.streakFailed ? 'Thử lại' : null,
            onAction: data.streakFailed ? onRetry : null,
          ),
          _MetricTile(
            label: periodText,
            value: data.hasAnyLogs
                ? formatStatsVolume(data.totalVolumeMl)
                : 'Chưa có',
            accentColor: AppColors.purpleLight,
          ),
        ];

        if (stackVertically) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < tiles.length; i++) ...[
                tiles[i],
                if (i < tiles.length - 1) const SizedBox(height: AppSpacing.sm),
              ],
            ],
          );
        }

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: tiles[0]),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: tiles[1]),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: tiles[2]),
            ],
          ),
        );
      },
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color accentColor;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.accentColor,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTextStyles.labelMedium,
            softWrap: true,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            value,
            style: AppTextStyles.titleLarge.copyWith(
              color: accentColor,
              fontFeatures: AppTextStyles.tabularFigures,
            ),
            softWrap: true,
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: AppSpacing.xs),
            AppButton.text(
              label: actionLabel!,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

/// Drink-type breakdown section with explicit error vs empty distinction.
class StatsLiquidSection extends StatelessWidget {
  final StatsData data;
  final VoidCallback onRetry;

  const StatsLiquidSection({
    super.key,
    required this.data,
    required this.onRetry,
  });

  static const Map<String, String> _liquidLabels = {
    'water': 'Nước lọc',
    'tea': 'Trà',
    'coffee': 'Cà phê',
    'juice': 'Nước ép',
    'smoothie': 'Sinh tố',
    'milk': 'Sữa',
    'soda': 'Nước ngọt',
    'other': 'Khác',
  };

  static const List<Color> _liquidColors = [
    AppColors.cyan,
    AppColors.cyanLight,
    AppColors.purpleLight,
    AppColors.streakOrange,
    AppColors.textSecondary,
  ];

  String _labelFor(String type) => _liquidLabels[type.toLowerCase()] ?? type;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppSectionHeader(title: 'Loại đồ uống'),
        const SizedBox(height: AppSpacing.sm),
        if (data.liquidsFailed)
          _InlineSectionError(
            message: 'Không tải được thống kê loại đồ uống.',
            onRetry: onRetry,
          )
        else if (data.liquidBreakdown.isEmpty)
          const AppSurface(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Text(
              'Chưa có dữ liệu loại đồ uống trong kỳ này.',
              style: AppTextStyles.bodyMedium,
            ),
          )
        else
          _buildBreakdownCard(),
      ],
    );
  }

  Widget _buildBreakdownCard() {
    final items = [...data.liquidBreakdown]
      ..sort((a, b) => b.totalVolumeMl.compareTo(a.totalVolumeMl));

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            _LiquidRow(
              label: _labelFor(items[i].liquidType),
              volumeText: formatStatsVolume(items[i].totalVolumeMl.toDouble()),
              percent: items[i].volumePercentage.clamp(0, 100).toDouble(),
              color: _liquidColors[i % _liquidColors.length],
            ),
            if (i < items.length - 1) const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
    );
  }
}

class _LiquidRow extends StatelessWidget {
  final String label;
  final String volumeText;
  final double percent;
  final Color color;

  const _LiquidRow({
    required this.label,
    required this.volumeText,
    required this.percent,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pctInt = percent.round();
    return Semantics(
      label: '$label, $volumeText, $pctInt phần trăm',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: 4,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        label,
                        style: AppTextStyles.bodyLarge,
                        softWrap: true,
                      ),
                    ),
                  ],
                ),
                Text(
                  '$volumeText, $pctInt%',
                  style: AppTextStyles.labelLarge.copyWith(
                    color: AppColors.textSecondary,
                    fontFeatures: AppTextStyles.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          ClipRRect(
            borderRadius: AppRadius.pill,
            child: LinearProgressIndicator(
              value: percent / 100.0,
              minHeight: 6,
              backgroundColor: AppColors.surfaceLight,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rule-based hydration insights section (never labeled as AI).
class StatsInsightsSection extends StatelessWidget {
  final StatsData data;
  final VoidCallback onRetry;

  const StatsInsightsSection({
    super.key,
    required this.data,
    required this.onRetry,
  });

  static Color _accentFor(String type) {
    switch (type.toLowerCase()) {
      case 'warning':
        return AppColors.streakOrange;
      case 'achievement':
        return AppColors.cyan;
      case 'suggestion':
        return AppColors.purpleLight;
      default:
        return AppColors.cyanLight;
    }
  }

  static String _categoryLabel(String type) {
    switch (type.toLowerCase()) {
      case 'warning':
        return 'Lưu ý';
      case 'achievement':
        return 'Thành tích';
      case 'suggestion':
        return 'Gợi ý';
      case 'motivational':
        return 'Động lực';
      default:
        return 'Nhận xét';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppSectionHeader(title: 'Nhận xét'),
        const SizedBox(height: AppSpacing.sm),
        if (data.insightsFailed)
          _InlineSectionError(
            message: 'Không tải được nhận xét thói quen uống nước.',
            onRetry: onRetry,
          )
        else if (data.insights.isEmpty)
          const AppSurface(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Text(
              'Ghi nhận thêm vài lần uống nước để xem nhận xét theo thói quen của bạn.',
              style: AppTextStyles.bodyMedium,
            ),
          )
        else
          Column(
            children: [
              for (int i = 0; i < data.insights.length; i++) ...[
                _InsightCard(
                  item: data.insights[i],
                  accentColor: _accentFor(data.insights[i].type),
                  categoryLabel: _categoryLabel(data.insights[i].type),
                ),
                if (i < data.insights.length - 1)
                  const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ),
      ],
    );
  }
}

class _InsightCard extends StatelessWidget {
  final InsightItem item;
  final Color accentColor;
  final String categoryLabel;

  const _InsightCard({
    required this.item,
    required this.accentColor,
    required this.categoryLabel,
  });

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  categoryLabel,
                  style: AppTextStyles.labelMedium.copyWith(color: accentColor),
                  softWrap: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            item.title,
            style: AppTextStyles.titleMedium,
            softWrap: true,
          ),
          const SizedBox(height: 4),
          Text(
            item.message,
            style: AppTextStyles.bodyMedium,
            softWrap: true,
          ),
        ],
      ),
    );
  }
}

class _InlineSectionError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _InlineSectionError({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      borderColor: AppColors.error.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppColors.error,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton.secondary(
            label: 'Thử lại',
            icon: Icons.refresh_rounded,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

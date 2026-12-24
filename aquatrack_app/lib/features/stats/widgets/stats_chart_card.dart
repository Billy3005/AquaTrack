import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/app_surface.dart';
import '../providers/stats_provider.dart';

/// Formats integer millilitres with Vietnamese dot thousands separators.
String formatStatsMl(num value) {
  final rounded = value.round();
  final raw = rounded.abs().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(raw[i]);
  }
  final prefix = rounded < 0 ? '-' : '';
  return '$prefix${buffer.toString()} ml';
}

/// Formats volume in ml (< 1000) or Vietnamese litres with comma decimal.
String formatStatsVolume(double volumeMl) {
  if (volumeMl < 1000) {
    return formatStatsMl(volumeMl);
  }
  final litres = (volumeMl / 1000).toStringAsFixed(1).replaceAll('.', ',');
  return '$litres lít';
}

/// Interactive daily hydration bar chart with goal line, day labels, tap
/// inspection, screen-reader text summary, and clear distinction between
/// "no data" and "0 ml".
class StatsChartCard extends StatefulWidget {
  final StatsData data;

  const StatsChartCard({super.key, required this.data});

  @override
  State<StatsChartCard> createState() => _StatsChartCardState();
}

class _StatsChartCardState extends State<StatsChartCard> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant StatsChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.period != widget.data.period ||
        oldWidget.data.chartData.length != widget.data.chartData.length) {
      _selectedIndex = null;
    }
  }

  static const _weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  String _weekdayLabel(DateTime date) =>
      _weekdays[(date.weekday - 1).clamp(0, 6)];

  String _shortDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m';
  }

  String _dayColumnLabel(ChartDataPoint point, StatsPeriod period) {
    if (period == StatsPeriod.week) {
      return _weekdayLabel(point.date);
    }
    return '${point.date.day}';
  }

  String _dayDetailText(ChartDataPoint point) {
    final dayTitle = '${_weekdayLabel(point.date)}, ${_shortDate(point.date)}';
    if (!point.hasData) {
      return '$dayTitle: Chưa có dữ liệu';
    }
    if (point.value <= 0) {
      return '$dayTitle: 0 ml (đã ghi ${point.logCount} lần)';
    }
    final pct = point.goal > 0 ? (point.value / point.goal * 100).round() : 0;
    if (point.goal > 0) {
      final valNum = formatStatsMl(point.value).replaceAll(' ml', '');
      return '$dayTitle: $valNum / ${formatStatsMl(point.goal)} ($pct%)';
    }
    return '$dayTitle: ${formatStatsMl(point.value)} ($pct%)';
  }

  String _daySemanticLabel(ChartDataPoint point) {
    final dayTitle =
        '${_weekdayLabel(point.date)} ngày ${_shortDate(point.date)}';
    if (!point.hasData) {
      return '$dayTitle, chưa có dữ liệu';
    }
    if (point.value <= 0) {
      return '$dayTitle, 0 ml, đã ghi ${point.logCount} lần';
    }
    final pct = point.goal > 0 ? (point.value / point.goal * 100).round() : 0;
    final achievedText = point.goal > 0 && point.value >= point.goal
        ? 'đạt mục tiêu'
        : 'chưa đạt mục tiêu';
    return '$dayTitle, ${formatStatsMl(point.value)}, $pct phần trăm, $achievedText';
  }

  String _chartSemanticSummary() {
    final days = widget.data.effectiveDaysAnalyzed;
    if (!widget.data.hasAnyLogs) {
      return 'Biểu đồ lượng nước $days ngày. Chưa có dữ liệu uống nước trong kỳ này.';
    }
    final goalText = widget.data.dailyGoalMl > 0
        ? 'Mục tiêu mỗi ngày ${formatStatsMl(widget.data.dailyGoalMl)}.'
        : '';
    return 'Biểu đồ lượng nước $days ngày. Đạt mục tiêu ${widget.data.daysAchieved} trong $days ngày. $goalText Chạm vào từng ngày để xem lượng nước cụ thể.';
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.data.chartData;
    final reduceMotion = AppMotion.reduceMotion(context);
    final goalMl = widget.data.dailyGoalMl > 0
        ? widget.data.dailyGoalMl.toDouble()
        : (points.isNotEmpty ? points.first.goal : 0.0);

    final maxPointValue = points.fold<double>(
      0.0,
      (prev, p) => math.max(prev, math.max(p.value, p.goal)),
    );
    final maxAxisMl = math.max(
      goalMl * 1.2,
      math.max(maxPointValue * 1.12, 500.0),
    );

    final selectedPoint = (_selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < points.length)
        ? points[_selectedIndex!]
        : null;

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: _chartSemanticSummary(),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  Text(
                    widget.data.period == StatsPeriod.week
                        ? 'Lượng nước 7 ngày qua'
                        : 'Lượng nước 30 ngày qua',
                    style: AppTextStyles.titleMedium,
                  ),
                  if (goalMl > 0)
                    Text(
                      'Mục tiêu ${formatStatsMl(goalMl)}',
                      style: AppTextStyles.labelMedium.copyWith(
                        color: AppColors.cyanLight,
                        fontFeatures: AppTextStyles.tabularFigures,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          // Selected day detail bar (or prompt to tap a day)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: selectedPoint != null
                  ? AppColors.surfaceLight
                  : AppColors.background,
              borderRadius: AppRadius.surfaceAll,
              border: Border.all(
                color: selectedPoint != null
                    ? AppColors.cyan.withValues(alpha: 0.45)
                    : AppColors.borderColor,
              ),
            ),
            child: Semantics(
              liveRegion: true,
              child: Text(
                selectedPoint != null
                    ? _dayDetailText(selectedPoint)
                    : 'Chạm vào một ngày trên biểu đồ để xem chi tiết.',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: selectedPoint != null
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  fontFeatures: AppTextStyles.tabularFigures,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (points.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Text(
                'Chưa có dữ liệu theo ngày.',
                style: AppTextStyles.bodyMedium,
              ),
            )
          else if (widget.data.period == StatsPeriod.week)
            _buildWeekChart(
              points: points,
              goalMl: goalMl,
              maxAxisMl: maxAxisMl,
              reduceMotion: reduceMotion,
            )
          else
            _buildMonthChart(
              points: points,
              goalMl: goalMl,
              maxAxisMl: maxAxisMl,
              reduceMotion: reduceMotion,
            ),
          const SizedBox(height: AppSpacing.sm),
          _buildLegend(),
        ],
      ),
    );
  }

  Widget _buildWeekChart({
    required List<ChartDataPoint> points,
    required double goalMl,
    required double maxAxisMl,
    required bool reduceMotion,
  }) {
    const double chartHeight = 148;
    final double goalRatio =
        goalMl > 0 ? (goalMl / maxAxisMl).clamp(0.05, 0.95) : 0.0;

    return Column(
      children: [
        SizedBox(
          height: chartHeight,
          child: Stack(
            children: [
              if (goalMl > 0)
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GoalLinePainter(goalRatio: goalRatio),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(points.length, (i) {
                  return Expanded(
                    child: _DayBarColumn(
                      point: points[i],
                      label: _dayColumnLabel(points[i], StatsPeriod.week),
                      maxAxisMl: maxAxisMl,
                      chartHeight: chartHeight,
                      selected: _selectedIndex == i,
                      reduceMotion: reduceMotion,
                      semanticLabel: _daySemanticLabel(points[i]),
                      onTap: () => setState(() => _selectedIndex = i),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMonthChart({
    required List<ChartDataPoint> points,
    required double goalMl,
    required double maxAxisMl,
    required bool reduceMotion,
  }) {
    const double chartHeight = 148;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final double columnWidth = 34 * textScale.clamp(1.0, 1.4);
    final double totalWidth = math.max(points.length * columnWidth, 260);
    final double goalRatio =
        goalMl > 0 ? (goalMl / maxAxisMl).clamp(0.05, 0.95) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          key: const Key('stats_month_chart_scroll'),
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: totalWidth,
            height: chartHeight,
            child: Stack(
              children: [
                if (goalMl > 0)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _GoalLinePainter(goalRatio: goalRatio),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(points.length, (i) {
                    return SizedBox(
                      width: columnWidth,
                      child: _DayBarColumn(
                        point: points[i],
                        label: _dayColumnLabel(points[i], StatsPeriod.month),
                        maxAxisMl: maxAxisMl,
                        chartHeight: chartHeight,
                        selected: _selectedIndex == i,
                        reduceMotion: reduceMotion,
                        semanticLabel: _daySemanticLabel(points[i]),
                        onTap: () => setState(() => _selectedIndex = i),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Vuốt ngang để xem đủ 30 ngày.',
          style: AppTextStyles.labelMedium,
        ),
      ],
    );
  }

  Widget _buildLegend() {
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: [
        _LegendItem(
          indicator: Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: AppColors.cyan,
              shape: BoxShape.circle,
            ),
          ),
          label: 'Đạt mục tiêu',
        ),
        _LegendItem(
          indicator: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: AppColors.cyan.withValues(alpha: 0.42),
              shape: BoxShape.circle,
            ),
          ),
          label: 'Chưa đạt',
        ),
        _LegendItem(
          indicator: Container(
            width: 12,
            height: 4,
            decoration: const BoxDecoration(
              color: AppColors.streakOrange,
              borderRadius: AppRadius.pill,
            ),
          ),
          label: '0 ml',
        ),
        _LegendItem(
          indicator: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: AppColors.textSecondary, width: 1.2),
            ),
          ),
          label: 'Chưa có dữ liệu',
        ),
      ],
    );
  }
}

class _DayBarColumn extends StatelessWidget {
  final ChartDataPoint point;
  final String label;
  final double maxAxisMl;
  final double chartHeight;
  final bool selected;
  final bool reduceMotion;
  final String semanticLabel;
  final VoidCallback onTap;

  const _DayBarColumn({
    required this.point,
    required this.label,
    required this.maxAxisMl,
    required this.chartHeight,
    required this.selected,
    required this.reduceMotion,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasData = point.hasData;
    final bool isZeroLogged = hasData && point.value <= 0;
    final bool reachedGoal =
        hasData && point.goal > 0 && point.value >= point.goal;

    final Duration animDuration = reduceMotion ? Duration.zero : AppMotion.fast;

    Widget buildBarVisual(double availableHeight) {
      final safePlotHeight = math.max(20.0, availableHeight - 4);
      final double barHeight = !hasData
          ? 10.0
          : isZeroLogged
              ? 6.0
              : ((point.value / maxAxisMl).clamp(0.06, 1.0) *
                  math.max(12.0, safePlotHeight - 6));

      if (!hasData) {
        // Hollow outlined capsule: unmistakably "no data recorded".
        return AnimatedContainer(
          duration: animDuration,
          width: 14,
          height: barHeight,
          decoration: BoxDecoration(
            color: selected ? AppColors.surfaceLight : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: selected ? AppColors.cyanLight : AppColors.textSecondary,
              width: selected ? 1.5 : 1,
            ),
          ),
        );
      }
      if (isZeroLogged) {
        // Solid orange baseline marker: unmistakably "logged 0 ml".
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: AppColors.streakOrange,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: animDuration,
              width: 16,
              height: barHeight,
              decoration: BoxDecoration(
                color: AppColors.streakOrange,
                borderRadius: BorderRadius.circular(3),
                border: selected
                    ? Border.all(color: AppColors.textPrimary, width: 1.5)
                    : null,
              ),
            ),
          ],
        );
      }
      return AnimatedContainer(
        duration: animDuration,
        width: 16,
        height: barHeight,
        decoration: BoxDecoration(
          color: reachedGoal
              ? AppColors.cyan
              : AppColors.cyan.withValues(alpha: 0.45),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          border: selected
              ? Border.all(color: AppColors.textPrimary, width: 1.5)
              : null,
        ),
      );
    }

    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: AppColors.surfaceLight.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: chartHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: buildBarVisual(constraints.maxHeight),
                      ),
                    );
                  },
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                decoration: BoxDecoration(
                  color: selected ? AppColors.surfaceLight : Colors.transparent,
                  borderRadius: AppRadius.pill,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: AppTextStyles.labelMedium.copyWith(
                      color: selected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      fontFeatures: AppTextStyles.tabularFigures,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoalLinePainter extends CustomPainter {
  final double goalRatio;

  const _GoalLinePainter({required this.goalRatio});

  @override
  void paint(Canvas canvas, Size size) {
    // Match the plot area above the 32 dp day-label band.
    const double labelAreaHeight = 32;
    final double plotHeight = size.height - labelAreaHeight - 4;
    if (plotHeight <= 0) return;

    final double y = plotHeight * (1 - goalRatio);
    final paint = Paint()
      ..color = AppColors.cyanLight.withValues(alpha: 0.65)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    const double dash = 5;
    const double gap = 4;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + dash, size.width), y),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _GoalLinePainter oldDelegate) =>
      oldDelegate.goalRatio != goalRatio;
}

class _LegendItem extends StatelessWidget {
  final Widget indicator;
  final String label;

  const _LegendItem({required this.indicator, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        indicator,
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: AppTextStyles.labelMedium,
            softWrap: true,
          ),
        ),
      ],
    );
  }
}

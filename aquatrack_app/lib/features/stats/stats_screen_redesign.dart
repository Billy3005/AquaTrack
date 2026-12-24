import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../shared/utils/friendly_error.dart';
import '../../shared/widgets/coin_badge.dart';
import '../../shared/widgets/ui/app_empty_state.dart';
import '../../shared/widgets/ui/app_error_state.dart';
import '../../shared/widgets/ui/app_pill_choice.dart';
import '../../shared/widgets/ui/app_skeleton.dart';
import '../profile/providers/profile_provider.dart';
import 'providers/stats_provider.dart';
import 'widgets/stats_chart_card.dart';
import 'widgets/stats_sections.dart';

/// Stats / History screen answering "am I drinking enough lately?"
///
/// Order: header + period switcher -> plain summary sentence -> daily chart ->
/// summary metrics -> drink types -> rule-based insights.
class StatsScreenRedesign extends ConsumerStatefulWidget {
  const StatsScreenRedesign({super.key});

  @override
  ConsumerState<StatsScreenRedesign> createState() =>
      _StatsScreenRedesignState();
}

class _StatsScreenRedesignState extends ConsumerState<StatsScreenRedesign> {
  bool _retrying = false;

  Future<void> _handleRefresh() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      ref.invalidate(statsNotifierProvider);
      await ref.read(statsNotifierProvider.future);
    } catch (_) {
      // Error state is reflected by statsNotifierProvider.
    } finally {
      if (mounted) {
        setState(() => _retrying = false);
      }
    }
  }

  void _selectPeriod(StatsPeriod next) {
    final current = ref.read(statsPeriodProvider);
    if (current == next) return;
    ref.read(statsPeriodProvider.notifier).state = next;
  }

  String _leadSentence(StatsData data) {
    final periodName =
        data.period == StatsPeriod.week ? 'tuần này' : 'tháng này';
    if (!data.hasAnyLogs) {
      return 'Chưa có dữ liệu uống nước trong $periodName.';
    }
    return 'Đạt mục tiêu ${data.daysAchieved} trong ${data.effectiveDaysAnalyzed} ngày.';
  }

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(statsPeriodProvider);
    final statsAsync = ref.watch(statsNotifierProvider);
    final profile = ref.watch(profileNotifierProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: _buildHeader(period, profile),
            ),
            Expanded(
              child: statsAsync.when(
                loading: _buildLoadingState,
                error: (error, _) => _buildErrorState(error),
                data: (data) => _buildContent(data),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(StatsPeriod period, ProfileState profile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Semantics(
                header: true,
                child:
                    const Text('Thống kê', style: AppTextStyles.headlineLarge),
              ),
              if (profile.isLoaded) CoinBadge(amount: profile.coins),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: AppPillChoice(
                label: 'Tuần',
                selected: period == StatsPeriod.week,
                semanticLabel: 'Xem thống kê 7 ngày',
                onTap: () => _selectPeriod(StatsPeriod.week),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AppPillChoice(
                label: 'Tháng',
                selected: period == StatsPeriod.month,
                semanticLabel: 'Xem thống kê 30 ngày',
                onTap: () => _selectPeriod(StatsPeriod.month),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLoadingState() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: const [
        AppSkeleton(width: 240, height: 24),
        SizedBox(height: AppSpacing.md),
        AppSkeleton(height: 240),
        SizedBox(height: AppSpacing.md),
        AppSkeleton(height: 92),
        SizedBox(height: AppSpacing.lg),
        AppSkeleton(width: 140, height: 22),
        SizedBox(height: AppSpacing.sm),
        AppSkeleton(height: 132),
      ],
    );
  }

  Widget _buildErrorState(Object error) {
    final message = friendlyErrorMessage(
      error,
      fallback:
          'Không tải được dữ liệu thống kê. Kiểm tra kết nối mạng rồi thử lại.',
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: AppErrorState(
          title: 'Không tải được thống kê',
          message: message,
          onRetry: _retrying ? null : _handleRefresh,
        ),
      ),
    );
  }

  Widget _buildContent(StatsData data) {
    if (data.chartData.isEmpty && !data.hasAnyLogs) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppEmptyState(
            icon: Icons.bar_chart_rounded,
            title: 'Chưa có dữ liệu thống kê',
            message:
                'Hãy ghi nhận ly nước đầu tiên để theo dõi tiến độ theo tuần và tháng.',
            actionLabel: 'Tải lại',
            onAction: _retrying ? null : _handleRefresh,
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.cyan,
      backgroundColor: AppColors.surface,
      onRefresh: _handleRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          Text(
            _leadSentence(data),
            style: AppTextStyles.headlineMedium,
            softWrap: true,
          ),
          const SizedBox(height: AppSpacing.md),
          StatsChartCard(data: data),
          const SizedBox(height: AppSpacing.md),
          StatsSummaryMetrics(
            data: data,
            onRetry: _handleRefresh,
          ),
          const SizedBox(height: AppSpacing.xl),
          StatsLiquidSection(
            data: data,
            onRetry: _handleRefresh,
          ),
          const SizedBox(height: AppSpacing.xl),
          StatsInsightsSection(
            data: data,
            onRetry: _handleRefresh,
          ),
        ],
      ),
    );
  }
}

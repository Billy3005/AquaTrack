import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/user_stats_provider.dart';
import '../../core/providers/weather_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../shared/models/daily_summary.dart';
import '../../shared/widgets/ui/ui.dart';
import '../level/providers/level_provider.dart';
import 'providers/home_provider.dart';
import 'widgets/aqua_coach_banner.dart';
import 'widgets/home_formatters.dart';
import 'widgets/home_loading_skeleton.dart';
import 'widgets/home_top_bar.dart';
import 'widgets/quick_log_bar.dart';
import 'widgets/today_drinks_section.dart';
import 'widgets/water_formula_info_sheet.dart';
import 'widgets/waterline_hero.dart';

/// Home Screen — "Mực nước" (the waterline).
///
/// Order: slim top line (streak, weather when known, level, coins) -> full-width
/// waterline hero with floating drop, `1.250 / 2.350 ml` and one plain sentence
/// -> quick log (250 / 100 / 500 / Khác) in thumb reach -> AI coach line ->
/// today's drinks. Smart Scan stays one tap away via the FAB.
class HomeScreenRedesign extends ConsumerStatefulWidget {
  /// Optional clock override for deterministic state/screenshot tests (e.g. night).
  final DateTime Function()? nowProvider;

  const HomeScreenRedesign({super.key, this.nowProvider});

  @override
  ConsumerState<HomeScreenRedesign> createState() => _HomeScreenRedesignState();
}

class _HomeScreenRedesignState extends ConsumerState<HomeScreenRedesign>
    with WidgetsBindingObserver {
  static const double _hotThresholdC = 33.0;

  int _activeQuickAmount = 250;
  int _logRippleTrigger = 0;
  bool _showXpGain = false;
  Timer? _xpHideTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _xpHideTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _refreshHome();
    }
  }

  Future<void> _refreshHome() async {
    try {
      await ref.read(homeNotifierProvider.notifier).refresh();
      ref.read(userStatsRefreshProvider.notifier).state++;
    } catch (e) {
      debugPrint('HomeScreen: Error refreshing data: $e');
    }
  }

  Future<void> _handleQuickLog(int amount) async {
    setState(() {
      _activeQuickAmount = amount;
      _logRippleTrigger++;
    });

    HapticFeedback.lightImpact();

    try {
      await ref.read(homeNotifierProvider.notifier).quickLog(amount);
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(
          context,
          'Không thể ghi $amount ml lúc này. Vui lòng thử lại.',
        );
      }
    }
  }

  void _celebrateConfirmedXp(ConfirmedXpEvent event) {
    if (event.xpEarned <= 0 || !mounted) return;

    if (event.xpEarned == 20) {
      setState(() => _showXpGain = true);
      _xpHideTimer?.cancel();
      _xpHideTimer = Timer(const Duration(milliseconds: 1400), () {
        if (mounted) {
          setState(() => _showXpGain = false);
        }
      });
    } else {
      AppSnackBar.showSuccess(context, '+${event.xpEarned} XP');
    }
  }

  Future<void> _handleRetryPendingLog(String localId) async {
    HapticFeedback.lightImpact();
    await ref.read(homeNotifierProvider.notifier).retryPendingLog(localId);
  }

  Future<void> _handleDeleteRefusedLog(String localId) async {
    HapticFeedback.lightImpact();
    await ref.read(homeNotifierProvider.notifier).deleteRefusedLog(localId);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ConfirmedXpEvent?>(lastConfirmedXpEventProvider, (prev, next) {
      if (next != null && next.sequence != prev?.sequence) {
        _celebrateConfirmedXp(next);
      }
    });

    final homeSummaryAsync = ref.watch(homeNotifierProvider);
    final levelState = ref.watch(levelNotifierProvider).valueOrNull;
    final userStats = ref.watch(userStatsProvider).valueOrNull;
    final todayLogsAsync = ref.watch(todayIntakeLogsProvider);
    final weather = ref.watch(homeWeatherProvider).valueOrNull;
    final isOffline = ref.watch(homeIsOfflineProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: homeSummaryAsync.when(
        loading: () => const SafeArea(
          bottom: false,
          child: HomeLoadingSkeleton(),
        ),
        error: (error, _) => SafeArea(
          bottom: false,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: AppErrorState(
                title: 'Không tải được lượng nước hôm nay',
                message:
                    'Chưa kết nối được máy chủ nên chưa hiển thị lượng nước của bạn. Kiểm tra mạng rồi thử lại.',
                retryLabel: 'Thử lại',
                onRetry: () =>
                    ref.read(homeNotifierProvider.notifier).refresh(),
              ),
            ),
          ),
        ),
        data: (summary) => _buildContent(
          context: context,
          summary: summary,
          userStats: userStats,
          levelState: levelState,
          todayLogsAsync: todayLogsAsync,
          weatherTempC: weather?.temperatureCelsius,
          weatherLocation: weather?.locationName,
          isOffline: isOffline,
        ),
      ),
    );
  }

  Widget _buildContent({
    required BuildContext context,
    required DailySummary summary,
    required UserStatsData? userStats,
    required LevelState? levelState,
    required AsyncValue<List<TodayLogEntry>> todayLogsAsync,
    required double? weatherTempC,
    required String? weatherLocation,
    required bool isOffline,
  }) {
    final now = (widget.nowProvider ?? DateTime.now)();
    final currentMl = summary.totalEffectiveMl;
    final goalMl = (userStats != null && userStats.dailyGoalMl > 0)
        ? userStats.dailyGoalMl
        : summary.dailyGoalMl;
    final rawPercent = goalMl > 0 ? (currentMl / goalMl) * 100.0 : 0.0;

    final streak = userStats?.currentStreak ??
        levelState?.currentStreak ??
        summary.streakDays;
    final level = levelState?.currentLevel ??
        userStats?.currentLevel ??
        summary.currentLevel;
    final rankName = userStats?.levelName ?? HomeFormatters.levelName(level);

    final isHot = weatherTempC != null && weatherTempC >= _hotThresholdC;
    final isNight = now.hour >= 22 || now.hour < 6;

    final coachMessage = HomeFormatters.aquaCoachLine(
      rawPercent: rawPercent,
      streak: streak,
      hour: now.hour,
      isNight: isNight,
      isHot: isHot,
      temperatureC: weatherTempC,
    );

    return RefreshIndicator(
      color: AppColors.cyan,
      backgroundColor: AppColors.surfaceLight,
      onRefresh: _refreshHome,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Edge-to-edge waterline hero starting behind the status bar and
            //    slim top line, fading smoothly into the page background.
            WaterlineHero(
              topBar: HomeTopBar(
                streakDays: streak,
                level: level,
                levelName: rankName,
                coins: userStats?.coins,
                weatherLocation: weatherLocation,
                weatherTempC: weatherTempC,
                isHot: isHot,
                isNight: isNight,
                onTapLevel: () => context.go('/level'),
                onTapCoins: () => context.push('/shop'),
              ),
              currentMl: currentMl,
              goalMl: goalMl,
              isNight: isNight,
              logRippleTrigger: _logRippleTrigger,
              showXpGain: _showXpGain,
              onTapFormula: () {
                HapticFeedback.lightImpact();
                showWaterFormulaInfoSheet(context);
              },
            ),

            // 2. Quiet content sections below the waterline
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isOffline) ...[
                    _OfflineNoticeBanner(onRetry: _refreshHome),
                    const SizedBox(height: AppSpacing.md),
                  ],

                  // Quick log + Smart Scan in thumb reach
                  QuickLogBar(
                    activeAmount: _activeQuickAmount,
                    onQuickLog: _handleQuickLog,
                    onCustomTap: () => context.push('/log-drink'),
                    onSmartScanTap: () => context.push('/smart-scan'),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Quiet AI coach line
                  AquaCoachBanner(
                    message: coachMessage,
                    isHot: isHot,
                    onTap: () => context.go('/coach'),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // Today's drinks (with waiting / retry / refused-delete states)
                  TodayDrinksSection(
                    logsAsync: todayLogsAsync,
                    confirmedTotalMl: currentMl,
                    onRetryLoad: _refreshHome,
                    onRetryPendingLog: _handleRetryPendingLog,
                    onDeleteRefusedLog: _handleDeleteRefusedLog,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineNoticeBanner extends StatelessWidget {
  final VoidCallback onRetry;

  const _OfflineNoticeBanner({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: AppSurface(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Đang ngoại tuyến — hiển thị dữ liệu đã lưu, đồ uống mới sẽ tự đồng bộ khi có mạng.',
                style: AppTextStyles.labelSmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            TextButton(
              onPressed: onRetry,
              child: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

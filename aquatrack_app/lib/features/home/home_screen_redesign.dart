import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/user_stats_provider.dart';
import '../../core/providers/weather_provider.dart';
import '../../core/storage/intake_outbox.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/level_name.dart';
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
  int _lastXpGainAmount = 0;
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

    setState(() {
      _lastXpGainAmount = event.xpEarned;
      _showXpGain = true;
    });
    _xpHideTimer?.cancel();
    _xpHideTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _showXpGain = false);
      }
    });
  }

  Future<void> _handleRetryPendingLog(String localId) async {
    HapticFeedback.lightImpact();
    await ref.read(homeNotifierProvider.notifier).retryPendingLog(localId);
  }

  Future<void> _handleDeleteRefusedLog(String localId) async {
    HapticFeedback.lightImpact();
    await ref.read(homeNotifierProvider.notifier).deleteRefusedLog(localId);
  }

  void _showEarlierDaysOutboxSheet() {
    showAppBottomSheet<void>(
      context: context,
      builder: (_) => _EarlierDaysOutboxSheet(
        onRetry: _handleRetryPendingLog,
        onDelete: (id) async {
          HapticFeedback.lightImpact();
          await ref.read(homeNotifierProvider.notifier).deleteOutboxItem(id);
        },
      ),
    );
  }

  Future<void> _useOwnLocationForWeather() async {
    HapticFeedback.lightImpact();
    final allowed = await ref.read(locationServiceProvider).requestPermission();
    if (!mounted) return;
    if (allowed) {
      ref.invalidate(homeWeatherProvider);
      final weather = await ref.read(homeWeatherProvider.future);
      if (!mounted || weather.locationName != kDefaultLocation.city) return;
      AppSnackBar.showInfo(
        context,
        'Chưa xác định được vị trí của bạn nên vẫn xem thời tiết ${kDefaultLocation.city}. Thử lại sau nhé.',
      );
      return;
    }
    AppSnackBar.showInfo(
      context,
      'Đang xem thời tiết ${kDefaultLocation.city}. Bật quyền vị trí cho Wafubi để xem nơi bạn ở.',
      actionLabel: 'Mở cài đặt',
      onAction: Geolocator.openAppSettings,
      duration: const Duration(seconds: 6),
    );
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
    final earlierDaysItems = ref.watch(earlierDaysOutboxProvider);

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
          earlierDaysItems: earlierDaysItems,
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
    required List<OutboxDrinkItem> earlierDaysItems,
  }) {
    final now = (widget.nowProvider ?? DateTime.now)();
    final currentMl = summary.totalEffectiveMl;
    final goalMl = (userStats != null && userStats.dailyGoalMl > 0)
        ? userStats.dailyGoalMl
        : summary.dailyGoalMl;
    final rawPercent = goalMl > 0 ? (currentMl / goalMl) * 100.0 : 0.0;

    final streak = userStats?.currentStreak ?? summary.streakDays;
    final level = levelState?.currentLevel ??
        userStats?.currentLevel ??
        summary.currentLevel;
    final rankName = levelNameFor(level);

    // Judged on the number shown, so 33°C always looks the same.
    final isHot =
        weatherTempC != null && weatherTempC.round() >= _hotThresholdC;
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
                onTapWeather: weatherLocation == kDefaultLocation.city
                    ? _useOwnLocationForWeather
                    : null,
                onTapLevel: () => context.go('/level'),
                onTapCoins: () => context.push('/shop'),
              ),
              currentMl: currentMl,
              goalMl: goalMl,
              isNight: isNight,
              logRippleTrigger: _logRippleTrigger,
              showXpGain: _showXpGain,
              xpGainAmount: _lastXpGainAmount,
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

                  if (earlierDaysItems.isNotEmpty) ...[
                    _EarlierDaysNoticeLine(
                      count: earlierDaysItems.length,
                      onTap: _showEarlierDaysOutboxSheet,
                    ),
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
                'Đang ngoại tuyến. Đồ uống mới sẽ tự đồng bộ khi có mạng.',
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

class _EarlierDaysNoticeLine extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const _EarlierDaysNoticeLine({
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = '$count lần uống từ hôm trước chưa gửi được';
    return Semantics(
      container: true,
      button: true,
      label: '$text. Chạm để xem và xử lý.',
      child: AppSurface(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.surfaceAll,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSpacing.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        text,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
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

class _EarlierDaysOutboxSheet extends ConsumerWidget {
  final ValueChanged<String> onRetry;
  final ValueChanged<String> onDelete;

  const _EarlierDaysOutboxSheet({
    required this.onRetry,
    required this.onDelete,
  });

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d/$m lúc $hh:$mm';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(earlierDaysOutboxProvider);

    return AppBottomSheetScaffold(
      title: 'Lần uống từ hôm trước',
      subtitle: items.isEmpty
          ? 'Tất cả lần uống cũ đã được xử lý.'
          : 'Các lần uống này chưa gửi lên máy chủ. Bạn có thể gửi lại hoặc xoá.',
      child: items.isEmpty
          ? Align(
              alignment: Alignment.centerRight,
              child: AppButton.secondary(
                label: 'Đóng',
                onPressed: () => Navigator.of(context).pop(),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      color: AppColors.dividerColor,
                      height: AppSpacing.md,
                    ),
                  _EarlierOutboxRow(
                    item: items[i],
                    dateText: _formatDate(items[i].loggedAt),
                    onRetry: items[i].status == OutboxItemStatus.pending
                        ? () => onRetry(items[i].clientLogId)
                        : null,
                    onDelete: items[i].status == OutboxItemStatus.sending
                        ? null
                        : () => onDelete(items[i].clientLogId),
                  ),
                ],
              ],
            ),
    );
  }
}

class _EarlierOutboxRow extends StatelessWidget {
  final OutboxDrinkItem item;
  final String dateText;
  final VoidCallback? onRetry;
  final VoidCallback? onDelete;

  const _EarlierOutboxRow({
    required this.item,
    required this.dateText,
    required this.onRetry,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isRefused = item.status == OutboxItemStatus.refused;
    final isSending = item.status == OutboxItemStatus.sending;
    final label = HomeFormatters.liquidLabel(item.liquidType);
    final statusText = isRefused
        ? (item.errorMessage ?? 'Không thể lưu lần uống này.')
        : isSending
            ? 'Đang gửi lên máy chủ...'
            : item.waitingForSignIn
                ? 'Cần đăng nhập lại để lưu'
                : 'Đang chờ mạng, sẽ tự lưu';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '$label (${HomeFormatters.formatMl(item.volumeMl)} ml)',
                style: AppTextStyles.titleMedium,
              ),
            ),
            Text(
              dateText,
              style: AppTextStyles.labelSmall,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          statusText,
          style: AppTextStyles.labelSmall.copyWith(
            color: isRefused ? AppColors.error : AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (onRetry != null)
              AppButton.secondary(
                label: 'Thử lại',
                icon: Icons.refresh_rounded,
                onPressed: onRetry,
              ),
            if (onDelete != null)
              AppButton.text(
                label: 'Xoá',
                icon: Icons.delete_outline_rounded,
                onPressed: onDelete,
              ),
          ],
        ),
      ],
    );
  }
}

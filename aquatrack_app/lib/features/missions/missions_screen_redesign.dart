import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/number_format.dart';
import '../../shared/widgets/coin_badge.dart';
import '../../shared/widgets/ui/ui.dart';
import 'models/quest.dart';
import 'providers/quests_provider.dart';
import 'widgets/chest_reward_overlay.dart';
import 'widgets/missions_sections.dart';

/// Missions screen showing daily and weekly quests in the "Mực nước" design
/// language: one quiet progress waterline up top, followed by grouped quests
/// (ready to claim, in progress, completed).
class MissionsScreenRedesign extends ConsumerStatefulWidget {
  /// Optional clock override for deterministic countdown rendering in tests.
  final DateTime Function()? nowProvider;

  const MissionsScreenRedesign({
    super.key,
    this.nowProvider,
  });

  @override
  ConsumerState<MissionsScreenRedesign> createState() =>
      _MissionsScreenRedesignState();
}

class _MissionsScreenRedesignState
    extends ConsumerState<MissionsScreenRedesign> {
  String _selectedTab = 'daily';
  bool _showCompleted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = ref.read(questsProvider);
      if (current.data == null && !current.isLoading && current.error == null) {
        ref.read(questsProvider.notifier).load();
      }
    });
  }

  void _switchTab(String tab) {
    if (tab == _selectedTab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedTab = tab;
      _showCompleted = false;
    });
  }

  Future<void> _claim(String id) async {
    final outcome = await ref.read(questsProvider.notifier).claim(id);
    if (!mounted) return;
    if (outcome.status == ClaimOutcomeStatus.skippedInFlight) {
      return;
    }
    if (outcome.status == ClaimOutcomeStatus.failed || outcome.result == null) {
      AppSnackBar.showError(
        context,
        outcome.errorMessage ?? 'Chưa thể nhận thưởng. Vui lòng thử lại.',
      );
      return;
    }

    final result = outcome.result!;
    if (id == 'weekly_bonus') {
      await showChestReward(context, coins: result.rewardCoin);
      return;
    }

    final rewardParts = <String>[];
    if (result.rewardCoin > 0) {
      rewardParts.add('${formatThousands(result.rewardCoin)} xu');
    }
    if (result.rewardXp > 0) {
      rewardParts.add('${formatThousands(result.rewardXp)} XP');
    }
    final summary = rewardParts.isEmpty
        ? 'Đã nhận thưởng.'
        : 'Đã nhận ${rewardParts.join(' và ')}.';
    AppSnackBar.showSuccess(context, summary);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(questsProvider);
    final data = state.data;
    final now = (widget.nowProvider ?? DateTime.now)();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: _buildBody(state, data, now),
      ),
    );
  }

  Widget _buildBody(QuestsState state, QuestsData? data, DateTime now) {
    if (data == null && state.isLoading) {
      return const MissionsLoadingSkeleton();
    }

    if (data == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppErrorState(
            title: 'Không tải được nhiệm vụ',
            message: state.error != null && state.error!.isNotEmpty
                ? state.error!
                : 'Kiểm tra kết nối mạng rồi thử tải lại.',
            onRetry: () => ref.read(questsProvider.notifier).load(),
            isRetrying: state.isLoading,
          ),
        ),
      );
    }

    final dailyClaimable = data.daily.where((q) => q.done && !q.claimed).length;
    final weeklyClaimable =
        data.weekly.where((q) => q.done && !q.claimed).length;

    return RefreshIndicator(
      color: AppColors.cyan,
      backgroundColor: AppColors.surface,
      onRefresh: () => ref.read(questsProvider.notifier).load(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          _buildHeader(data),
          const SizedBox(height: AppSpacing.md),
          _buildPeriodSwitcher(dailyClaimable, weeklyClaimable),
          if (state.error != null && state.error!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            AppErrorState(
              title: 'Có lỗi khi cập nhật',
              message: state.error!,
              onRetry: () => ref.read(questsProvider.notifier).load(),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          if (_selectedTab == 'daily')
            ..._buildDailySections(data, state.claimingId, now)
          else
            ..._buildWeeklySections(data, state.claimingId, now),
        ],
      ),
    );
  }

  Widget _buildHeader(QuestsData data) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        Semantics(
          container: true,
          header: true,
          child: const Text('Nhiệm vụ', style: AppTextStyles.headlineLarge),
        ),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (data.currentStreak > 0)
              Semantics(
                label: 'Chuỗi ${data.currentStreak} ngày liên tiếp',
                excludeSemantics: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.pill,
                    border: Border.all(
                      color: AppColors.streakOrange.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        size: 16,
                        color: AppColors.streakOrange,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${formatThousands(data.currentStreak)} ngày',
                        style: AppTextStyles.labelSmall.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppTextStyles.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            CoinBadge(amount: data.coins),
          ],
        ),
      ],
    );
  }

  Widget _buildPeriodSwitcher(int dailyClaimable, int weeklyClaimable) {
    final dailyLabel =
        dailyClaimable > 0 ? 'Hôm nay ($dailyClaimable)' : 'Hôm nay';
    final weeklyLabel =
        weeklyClaimable > 0 ? 'Tuần này ($weeklyClaimable)' : 'Tuần này';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AppPillChoice(
              label: dailyLabel,
              selected: _selectedTab == 'daily',
              onTap: () => _switchTab('daily'),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: AppPillChoice(
              label: weeklyLabel,
              selected: _selectedTab == 'weekly',
              onTap: () => _switchTab('weekly'),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildDailySections(
    QuestsData data,
    String? claimingId,
    DateTime now,
  ) {
    if (data.daily.isEmpty) {
      return [
        AppEmptyState(
          icon: Icons.task_alt_rounded,
          title: 'Chưa có nhiệm vụ hôm nay',
          message:
              'Nhiệm vụ mới sẽ xuất hiện vào đầu ngày. Bạn có thể kéo xuống để kiểm tra lại.',
          actionLabel: 'Tải lại',
          onAction: () => ref.read(questsProvider.notifier).load(),
        ),
      ];
    }

    return [
      MissionsTodaySummary(
        dailyQuests: data.daily,
        resetAt: data.dailyResetAt,
        now: now,
      ),
      const SizedBox(height: AppSpacing.xl),
      ..._buildQuestGroups(data.daily, claimingId),
    ];
  }

  List<Widget> _buildWeeklySections(
    QuestsData data,
    String? claimingId,
    DateTime now,
  ) {
    if (data.weekly.isEmpty) {
      return [
        AppEmptyState(
          icon: Icons.calendar_today_rounded,
          title: 'Chưa có nhiệm vụ tuần này',
          message:
              'Nhiệm vụ tuần sẽ được cập nhật vào đầu tuần mới. Kéo xuống để tải lại.',
          actionLabel: 'Tải lại',
          onAction: () => ref.read(questsProvider.notifier).load(),
        ),
      ];
    }

    Quest? chest;
    final others = <Quest>[];
    for (final q in data.weekly) {
      if (q.isChest || q.id == 'weekly_bonus') {
        chest = q;
      } else {
        others.add(q);
      }
    }

    return [
      if (chest != null) ...[
        WeeklyChestRow(
          chestQuest: chest,
          claimingId: claimingId,
          onClaim: _claim,
          resetAt: data.weeklyResetAt,
          now: now,
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (data.weekStrip.isNotEmpty) ...[
        MissionsWeekStrip(days: data.weekStrip, now: now),
        const SizedBox(height: AppSpacing.xl),
      ],
      ..._buildQuestGroups(others, claimingId),
    ];
  }

  List<Widget> _buildQuestGroups(List<Quest> quests, String? claimingId) {
    final ready = quests.where((q) => q.done && !q.claimed).toList();
    final inProgress = quests.where((q) => !q.done && !q.claimed).toList()
      ..sort((a, b) {
        final ra = a.target > 0 ? a.progress / a.target : 0.0;
        final rb = b.target > 0 ? b.progress / b.target : 0.0;
        return rb.compareTo(ra);
      });
    final completed = quests.where((q) => q.claimed).toList();

    final widgets = <Widget>[];

    if (ready.isNotEmpty) {
      widgets.add(
        AppSectionHeader(
          title: 'Sẵn sàng nhận',
          trailingText: '${ready.length} phần thưởng',
        ),
      );
      widgets.add(const SizedBox(height: AppSpacing.sm));
      widgets.add(
        AppSurface(
          padding: EdgeInsets.zero,
          borderColor: AppColors.cyan.withValues(alpha: 0.5),
          child: Column(
            children: [
              for (var i = 0; i < ready.length; i++)
                QuestItemRow(
                  quest: ready[i],
                  claimingId: claimingId,
                  onClaim: _claim,
                  showDivider: i < ready.length - 1,
                ),
            ],
          ),
        ),
      );
      widgets.add(const SizedBox(height: AppSpacing.xl));
    }

    if (inProgress.isNotEmpty) {
      widgets.add(
        AppSectionHeader(
          title: 'Đang thực hiện',
          trailingText: '${inProgress.length} nhiệm vụ',
        ),
      );
      widgets.add(const SizedBox(height: AppSpacing.sm));
      widgets.add(
        AppSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < inProgress.length; i++)
                QuestItemRow(
                  quest: inProgress[i],
                  claimingId: claimingId,
                  onClaim: _claim,
                  showDivider: i < inProgress.length - 1,
                ),
            ],
          ),
        ),
      );
      widgets.add(const SizedBox(height: AppSpacing.xl));
    }

    if (completed.isNotEmpty) {
      widgets.add(_buildCompletedToggle(completed, claimingId));
    }

    return widgets;
  }

  Widget _buildCompletedToggle(List<Quest> completed, String? claimingId) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          expanded: _showCompleted,
          child: AppSurface(
            semanticLabel: 'Đã hoàn thành, ${completed.length} nhiệm vụ',
            padding: EdgeInsets.zero,
            onTap: () => setState(() => _showCompleted = !_showCompleted),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 20,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Đã hoàn thành (${completed.length})',
                      style: AppTextStyles.titleMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Icon(
                    _showCompleted
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_showCompleted) ...[
          const SizedBox(height: AppSpacing.sm),
          AppSurface(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < completed.length; i++)
                  QuestItemRow(
                    quest: completed[i],
                    claimingId: claimingId,
                    onClaim: _claim,
                    showDivider: i < completed.length - 1,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

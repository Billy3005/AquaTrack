import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/number_format.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../models/quest.dart';

/// Formats remaining time until [resetAt] as plain Vietnamese.
String formatResetCountdown(DateTime resetAt, DateTime now) {
  final diff = resetAt.difference(now);
  if (diff.isNegative || diff.inMinutes < 1) {
    return 'Sắp làm mới';
  }
  final days = diff.inDays;
  final hours = diff.inHours % 24;
  final minutes = diff.inMinutes % 60;
  if (days > 0) {
    return 'Làm mới sau $days ngày $hours giờ';
  }
  if (hours > 0) {
    return 'Làm mới sau $hours giờ $minutes phút';
  }
  return 'Làm mới sau $minutes phút';
}

/// Builds the active button label telling the user exactly what claiming gives.
String buildClaimButtonLabel(Quest quest) {
  if (quest.isChest || quest.id == 'weekly_bonus') {
    return 'Mở rương';
  }
  final parts = <String>[];
  if (quest.rewardCoin > 0) {
    parts.add('${formatThousands(quest.rewardCoin)} xu');
  }
  if (quest.rewardXp > 0) {
    parts.add('${formatThousands(quest.rewardXp)} XP');
  }
  if (parts.isEmpty) {
    return 'Nhận thưởng';
  }
  return 'Nhận ${parts.join(', ')}';
}

/// Lead summary card for Daily missions: one quiet waterline ([AppLevelBar])
/// and one plain line naming what is ready to claim or nearest to finishing.
class MissionsTodaySummary extends StatelessWidget {
  final List<Quest> dailyQuests;
  final DateTime resetAt;
  final DateTime now;

  const MissionsTodaySummary({
    super.key,
    required this.dailyQuests,
    required this.resetAt,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final regular = dailyQuests.where((q) => !q.isBonus).toList();
    final tracked = regular.isNotEmpty ? regular : dailyQuests;
    final doneCount = tracked.where((q) => q.done || q.claimed).length;
    final totalCount = tracked.length;
    final progress = totalCount > 0 ? doneCount / totalCount : 0.0;

    final claimable = dailyQuests.where((q) => q.done && !q.claimed).toList();
    final regularInProgress =
        regular.where((q) => !q.done && !q.claimed).toList();
    final startedInProgress = regularInProgress
        .where((q) => q.progress > 0)
        .toList()
      ..sort((a, b) => _ratio(b).compareTo(_ratio(a)));

    final String nextLine;
    if (claimable.isNotEmpty) {
      final first = claimable.first;
      nextLine = claimable.length == 1
          ? 'Sẵn sàng nhận: ${first.name}.'
          : 'Có ${claimable.length} phần thưởng sẵn sàng nhận, bắt đầu từ ${first.name}.';
    } else if (startedInProgress.isNotEmpty) {
      final nearest = startedInProgress.first;
      final remaining =
          (nearest.target - nearest.progress).clamp(0, nearest.target);
      final unitSuffix = nearest.unit.isNotEmpty ? ' ${nearest.unit}' : '';
      nextLine =
          'Gần xong nhất: ${nearest.name}, còn ${formatThousands(remaining)}$unitSuffix.';
    } else if (regularInProgress.isNotEmpty) {
      nextLine = 'Bắt đầu hôm nay với: ${regularInProgress.first.name}.';
    } else if (tracked.isNotEmpty) {
      nextLine = 'Bạn đã hoàn thành toàn bộ nhiệm vụ hôm nay.';
    } else {
      nextLine = 'Chưa có nhiệm vụ nào cho hôm nay.';
    }

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLevelBar.progress(
            label: 'Tiến độ hôm nay',
            progressText: '$doneCount / $totalCount nhiệm vụ',
            progress: progress,
            fillColor: AppColors.cyan,
            crestColor: AppColors.cyanLight,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            nextLine,
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textPrimary,
            ),
            softWrap: true,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            formatResetCountdown(resetAt, now),
            style: AppTextStyles.labelSmall.copyWith(
              color: AppColors.textSecondary,
              fontFeatures: AppTextStyles.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }

  static double _ratio(Quest q) =>
      q.target > 0 ? (q.progress / q.target).clamp(0.0, 1.0) : 0.0;
}

/// Single quiet row for the weekly chest summarizing how many quests remain
/// or letting the user open the chest when ready.
class WeeklyChestRow extends StatelessWidget {
  final Quest chestQuest;
  final String? claimingId;
  final ValueChanged<String> onClaim;
  final DateTime resetAt;
  final DateTime now;

  const WeeklyChestRow({
    super.key,
    required this.chestQuest,
    required this.claimingId,
    required this.onClaim,
    required this.resetAt,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final remaining =
        (chestQuest.target - chestQuest.progress).clamp(0, chestQuest.target);
    final progress = chestQuest.target > 0
        ? (chestQuest.progress / chestQuest.target).clamp(0.0, 1.0)
        : 0.0;
    final isReady = chestQuest.done && !chestQuest.claimed;
    final isClaiming = claimingId == chestQuest.id;

    final String statusSentence;
    if (chestQuest.claimed) {
      statusSentence = 'Đã mở rương tuần này.';
    } else if (isReady) {
      statusSentence =
          'Bạn đã xong đủ nhiệm vụ tuần. Mở rương để nhận 50 đến 150 xu.';
    } else {
      statusSentence = 'Còn $remaining nhiệm vụ nữa để mở rương 50 đến 150 xu.';
    }

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      borderColor: isReady
          ? AppColors.cyan
          : (chestQuest.claimed
              ? AppColors.borderColor
              : AppColors.warning.withValues(alpha: 0.4)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLevelBar.progress(
            label: 'Rương tuần',
            progressText:
                '${chestQuest.progress} / ${chestQuest.target} nhiệm vụ',
            progress: progress,
            fillColor: isReady || chestQuest.claimed
                ? AppColors.cyan
                : AppColors.warning,
            crestColor: isReady || chestQuest.claimed
                ? AppColors.cyanLight
                : AppColors.warning,
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                chestQuest.claimed
                    ? Icons.check_circle_rounded
                    : Icons.card_giftcard_rounded,
                size: 20,
                color:
                    chestQuest.claimed ? AppColors.success : AppColors.warning,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusSentence,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.textPrimary,
                      ),
                      softWrap: true,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatResetCountdown(resetAt, now),
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.textSecondary,
                        fontFeatures: AppTextStyles.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isReady) ...[
            const SizedBox(height: AppSpacing.sm),
            AppButton.primary(
              label: buildClaimButtonLabel(chestQuest),
              isLoading: isClaiming,
              expand: true,
              onPressed:
                  claimingId == null ? () => onClaim(chestQuest.id) : null,
            ),
          ],
        ],
      ),
    );
  }
}

/// Quiet 7-day consistency strip (`T2` to `CN`) using shape + icon + color.
///
/// The backend marks missed past days with `status: "future"`, so this widget
/// compares [WeekDayStatus.dateIso] against [now] to distinguish missed past
/// days (`đã lỡ`) from upcoming days (`chưa tới`).
class MissionsWeekStrip extends StatelessWidget {
  final List<WeekDayStatus> days;
  final DateTime now;

  const MissionsWeekStrip({
    super.key,
    required this.days,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return const SizedBox.shrink();
    final today = DateTime(now.year, now.month, now.day);

    return AppSurface(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: days.map((day) {
          final parsed = DateTime.tryParse(day.dateIso);
          final isPastDate = parsed != null &&
              DateTime(parsed.year, parsed.month, parsed.day).isBefore(today);

          final isDone = day.status == 'done';
          final isToday = day.status == 'today';
          final isPartial = day.status == 'partial';
          final isBeforeSignup = day.beforeSignup;
          final isMissed =
              day.status == 'future' && isPastDate && !isBeforeSignup;

          final Color circleFill;
          final Color borderColor;
          final IconData? icon;
          final Color iconColor;
          final String stateWord;

          if (isDone) {
            circleFill = AppColors.cyan;
            borderColor = AppColors.cyan;
            icon = Icons.check_rounded;
            iconColor = AppColors.onCyan;
            stateWord = 'hoàn thành';
          } else if (isToday) {
            circleFill = AppColors.surfaceLight;
            borderColor = AppColors.cyanLight;
            icon = Icons.water_drop_rounded;
            iconColor = AppColors.cyanLight;
            stateWord = 'hôm nay';
          } else if (isPartial) {
            circleFill = AppColors.surfaceLight;
            borderColor = AppColors.borderColor;
            icon = Icons.remove_rounded;
            iconColor = AppColors.textSecondary;
            stateWord = 'đang thực hiện';
          } else if (isMissed) {
            circleFill = AppColors.surfaceLight;
            borderColor = AppColors.disabled;
            icon = Icons.close_rounded;
            iconColor = AppColors.textSecondary;
            stateWord = 'đã lỡ';
          } else {
            circleFill = Colors.transparent;
            borderColor = AppColors.borderColor;
            icon = null;
            iconColor = AppColors.disabled;
            stateWord = isBeforeSignup ? 'chưa dùng Wafubi' : 'chưa tới';
          }

          return Expanded(
            child: Semantics(
              container: true,
              excludeSemantics: true,
              label: '${day.dayLabel}, $stateWord',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: circleFill,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: borderColor,
                        width: isToday ? 1.5 : 1,
                      ),
                    ),
                    child: icon != null
                        ? Icon(icon, size: 16, color: iconColor)
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    day.dayLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.labelSmall.copyWith(
                      color: isToday
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: isToday ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Quest row used across ready-to-claim, in-progress, and completed sections.
class QuestItemRow extends StatelessWidget {
  final Quest quest;
  final String? claimingId;
  final ValueChanged<String> onClaim;
  final bool showDivider;

  const QuestItemRow({
    super.key,
    required this.quest,
    required this.claimingId,
    required this.onClaim,
    this.showDivider = false,
  });

  @override
  Widget build(BuildContext context) {
    final isReady = quest.done && !quest.claimed;
    final isClaimed = quest.claimed;
    final isClaiming = claimingId == quest.id;
    final progress = quest.target > 0
        ? (quest.progress / quest.target).clamp(0.0, 1.0)
        : 0.0;
    final unitSuffix = quest.unit.isNotEmpty ? ' ${quest.unit}' : '';
    final progressLabel =
        '${formatThousands(quest.progress)} / ${formatThousands(quest.target)}$unitSuffix';

    // One stop per quest for screen readers, instead of the whole list at once.
    return Semantics(
      container: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        isClaimed
                            ? Icons.check_circle_rounded
                            : (isReady
                                ? Icons.card_giftcard_rounded
                                : Icons.radio_button_unchecked_rounded),
                        size: 20,
                        color: isClaimed
                            ? AppColors.success
                            : (isReady
                                ? AppColors.cyanLight
                                : AppColors.textSecondary),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            quest.name,
                            style: AppTextStyles.titleMedium.copyWith(
                              color: isClaimed
                                  ? AppColors.textSecondary
                                  : AppColors.textPrimary,
                            ),
                            softWrap: true,
                          ),
                          if (quest.description.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              quest.description,
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: AppColors.textSecondary,
                              ),
                              softWrap: true,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                // Progress & rewards meta line (wraps safely at large text scale)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isClaimed ? 'Đã nhận thưởng' : progressLabel,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: isClaimed
                            ? AppColors.success
                            : AppColors.textSecondary,
                        fontFeatures: AppTextStyles.tabularFigures,
                      ),
                    ),
                    if (!isReady && quest.rewardCoin > 0)
                      Text(
                        '+${formatThousands(quest.rewardCoin)} xu',
                        style: AppTextStyles.labelSmall.copyWith(
                          color: isClaimed
                              ? AppColors.textSecondary
                              : AppColors.warning,
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppTextStyles.tabularFigures,
                        ),
                      ),
                    if (!isReady && quest.rewardXp > 0)
                      Text(
                        '+${formatThousands(quest.rewardXp)} XP',
                        style: AppTextStyles.labelSmall.copyWith(
                          color: isClaimed
                              ? AppColors.textSecondary
                              : AppColors.xpPurpleLight,
                          fontWeight: FontWeight.w600,
                          fontFeatures: AppTextStyles.tabularFigures,
                        ),
                      ),
                  ],
                ),
                if (!isReady && !isClaimed) ...[
                  const SizedBox(height: AppSpacing.xs),
                  ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: AppRadius.pill,
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        backgroundColor: AppColors.surfaceLight,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.cyan,
                        ),
                      ),
                    ),
                  ),
                ],
                if (isReady) ...[
                  const SizedBox(height: AppSpacing.sm),
                  AppButton.primary(
                    label: buildClaimButtonLabel(quest),
                    isLoading: isClaiming,
                    expand: true,
                    onPressed:
                        claimingId == null ? () => onClaim(quest.id) : null,
                  ),
                ],
              ],
            ),
          ),
          if (showDivider)
            const Divider(
              height: 1,
              thickness: 1,
              color: AppColors.dividerColor,
              indent: AppSpacing.md,
              endIndent: AppSpacing.md,
            ),
        ],
      ),
    );
  }
}

/// Loading skeleton matching the Missions layout (static under reduced motion).
class MissionsLoadingSkeleton extends StatelessWidget {
  const MissionsLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: const [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AppSkeleton(width: 140, height: 28),
            AppSkeleton(width: 96, height: 36, borderRadius: AppRadius.pill),
          ],
        ),
        SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: AppSkeleton(height: 48, borderRadius: AppRadius.pill),
            ),
            SizedBox(width: AppSpacing.xs),
            Expanded(
              child: AppSkeleton(height: 48, borderRadius: AppRadius.pill),
            ),
          ],
        ),
        SizedBox(height: AppSpacing.lg),
        AppSkeleton(height: 108),
        SizedBox(height: AppSpacing.lg),
        AppSkeleton(width: 120, height: 20),
        SizedBox(height: AppSpacing.sm),
        AppSkeleton(height: 112),
        SizedBox(height: AppSpacing.sm),
        AppSkeleton(height: 112),
      ],
    );
  }
}

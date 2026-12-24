import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/user_stats_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../shared/utils/friendly_error.dart';
import '../../shared/widgets/coin_badge.dart';
import '../../shared/widgets/ui/app_error_state.dart';
import '../../shared/widgets/ui/app_skeleton.dart';
import '../../shared/widgets/ui/app_snack_bar.dart';
import '../../shared/widgets/xp_reward_popup.dart';
import '../avatars/avatar_collection_screen.dart';
import 'providers/level_data_provider.dart';
import 'providers/level_provider.dart';
import 'widgets/level_sections.dart';

/// Level & Achievements screen answering "how far to the next level, and what
/// do I get?".
///
/// Order: header -> single [AppLevelBar] card -> next level reward ->
/// achievements (ready to claim, locked, claimed).
class LevelScreenRedesign extends ConsumerStatefulWidget {
  const LevelScreenRedesign({super.key});

  @override
  ConsumerState<LevelScreenRedesign> createState() =>
      _LevelScreenRedesignState();
}

class _LevelScreenRedesignState extends ConsumerState<LevelScreenRedesign> {
  final Set<String> _claiming = <String>{};
  bool _retrying = false;

  Future<void> _handleRefresh() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      ref.invalidate(levelDataProvider);
      ref.invalidate(userStatsProvider);
      await ref.read(levelDataProvider.future);
    } catch (_) {
      // Error state is rendered by levelDataProvider.
    } finally {
      if (mounted) {
        setState(() => _retrying = false);
      }
    }
  }

  Future<void> _claim(LevelAchievement achievement) async {
    if (_claiming.contains(achievement.id)) return;
    setState(() => _claiming.add(achievement.id));
    try {
      final res = await claimLevelAchievement(ref, achievement.id);
      if (!mounted) return;
      if (res.isSuccess) {
        HapticFeedback.lightImpact();
        XpRewardPopup.show(
          context,
          amount: achievement.rewardXp,
          label: achievement.title,
        );
      } else {
        AppSnackBar.showError(
          context,
          friendlyErrorMessage(
            res.error ?? '',
            fallback: 'Chưa thể nhận thưởng thành tựu. Vui lòng thử lại.',
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        friendlyErrorMessage(
          e,
          fallback: 'Chưa thể nhận thưởng thành tựu. Vui lòng thử lại.',
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _claiming.remove(achievement.id));
      }
    }
  }

  void _openCollection() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const AvatarCollectionScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final statsAsync = ref.watch(userStatsProvider);
    final levelAsync = ref.watch(levelDataProvider);
    final levelState = ref.watch(levelNotifierProvider).valueOrNull;
    final coins = statsAsync.valueOrNull?.coins;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: levelAsync.when(
          loading: _buildLoadingState,
          error: (error, _) => _buildErrorState(error),
          data: (level) {
            final currentLevel = levelState?.currentLevel ?? level.currentLevel;
            final currentXp = levelState?.currentXP ?? level.currentXP;
            final nextLevelXp = levelState?.nextLevelXP ?? level.nextLevelXP;

            return RefreshIndicator(
              color: AppColors.cyan,
              backgroundColor: AppColors.surface,
              onRefresh: _handleRefresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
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
                          container: true,
                          header: true,
                          child: const Text(
                            'Cấp độ',
                            style: AppTextStyles.headlineLarge,
                          ),
                        ),
                        if (coins != null) CoinBadge(amount: coins),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  LevelProgressCard(
                    currentLevel: currentLevel,
                    currentXp: currentXp,
                    nextLevelXp: nextLevelXp,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  NextLevelRewardCard(
                    currentLevel: currentLevel,
                    onOpenCollection: _openCollection,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  LevelAchievementsSection(
                    levelData: level,
                    claimingIds: _claiming,
                    onClaim: _claim,
                    onRetry: _handleRefresh,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: const [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AppSkeleton(width: 120, height: 28),
            AppSkeleton(width: 88, height: 36, borderRadius: AppRadius.pill),
          ],
        ),
        SizedBox(height: AppSpacing.md),
        AppSkeleton(height: 128),
        SizedBox(height: AppSpacing.xl),
        AppSkeleton(width: 180, height: 22),
        SizedBox(height: AppSpacing.sm),
        AppSkeleton(height: 136),
        SizedBox(height: AppSpacing.xl),
        AppSkeleton(width: 120, height: 22),
        SizedBox(height: AppSpacing.sm),
        AppSkeleton(height: 120),
        SizedBox(height: AppSpacing.sm),
        AppSkeleton(height: 120),
      ],
    );
  }

  Widget _buildErrorState(Object error) {
    final message = friendlyErrorMessage(
      error,
      fallback:
          'Không tải được dữ liệu cấp độ. Kiểm tra kết nối mạng rồi thử lại.',
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: AppErrorState(
          title: 'Không tải được cấp độ',
          message: message,
          onRetry: _retrying ? null : _handleRefresh,
        ),
      ),
    );
  }
}

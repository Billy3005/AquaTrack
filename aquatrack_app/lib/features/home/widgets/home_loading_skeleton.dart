import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/ui/ui.dart';

/// Full-screen loading placeholder for Home so unknown data never displays `0 ml`.
class HomeLoadingSkeleton extends StatelessWidget {
  const HomeLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải lượng nước hôm nay',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top bar skeleton
            const Row(
              children: [
                AppSkeleton(
                    width: 88, height: 32, borderRadius: AppRadius.pill),
                SizedBox(width: AppSpacing.xs),
                AppSkeleton(
                    width: 104, height: 32, borderRadius: AppRadius.pill),
                Spacer(),
                AppSkeleton(
                    width: 80, height: 32, borderRadius: AppRadius.pill),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Waterline vessel skeleton
            const AppSkeleton(height: 180),
            const SizedBox(height: AppSpacing.md),

            // Hero readout skeleton
            const Center(
              child: Column(
                children: [
                  AppSkeleton(width: 210, height: 36),
                  SizedBox(height: AppSpacing.xs),
                  AppSkeleton(width: 240, height: 18),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Quick log buttons skeleton
            const AppSkeleton(height: 48, borderRadius: AppRadius.pill),
            const SizedBox(height: AppSpacing.xs),
            const Row(
              children: [
                Expanded(
                  child: AppSkeleton(height: 48, borderRadius: AppRadius.pill),
                ),
                SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: AppSkeleton(height: 48, borderRadius: AppRadius.pill),
                ),
                SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: AppSkeleton(height: 48, borderRadius: AppRadius.pill),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            // AI coach skeleton
            const AppSkeleton(height: 72),
            const SizedBox(height: AppSpacing.lg),

            // Today's drinks skeleton
            const AppSkeleton(width: 110, height: 20),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.surfaceAll,
                border: Border.all(color: AppColors.borderColor),
              ),
              child: const Column(
                children: [
                  AppSkeleton(height: 20),
                  SizedBox(height: AppSpacing.md),
                  AppSkeleton(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

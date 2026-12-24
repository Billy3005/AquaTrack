import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/user_stats_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../shared/widgets/ui/ui.dart';
import '../home/providers/home_provider.dart';
import '../home/widgets/home_formatters.dart';
import 'body_figure.dart';
import 'body_parts.dart';

/// "Nước trong cơ thể": today's progress as water in a body, plus how much
/// water each part holds. Works offline, since the facts ship with the app.
class BodyMapScreen extends ConsumerStatefulWidget {
  const BodyMapScreen({super.key});

  @override
  ConsumerState<BodyMapScreen> createState() => _BodyMapScreenState();
}

class _BodyMapScreenState extends ConsumerState<BodyMapScreen> {
  final _cardKey = GlobalKey();
  BodyPart? _selected;

  void _select(String id) {
    HapticFeedback.selectionClick();
    setState(() => _selected = bodyParts.firstWhere((part) => part.id == id));
    // On short phones the answer may sit just outside the view.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (final edge in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        final card = _cardKey.currentContext;
        if (card == null || !card.mounted) return;
        await Scrollable.ensureVisible(
          card,
          alignmentPolicy: edge,
          duration: AppMotion.resolve(card, AppMotion.standard),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(homeNotifierProvider);
    final today = summary.valueOrNull;
    // Same goal source as Home, so both screens always agree.
    final statsGoal = ref.watch(userStatsProvider).valueOrNull?.dailyGoalMl;
    final goal =
        statsGoal != null && statsGoal > 0 ? statsGoal : today?.dailyGoalMl;
    final drunk = today?.totalEffectiveMl ?? 0;
    final level =
        today != null && goal != null && goal > 0 ? drunk / goal : 0.0;

    final status = today != null && goal != null
        ? 'Hôm nay bạn đã uống ${HomeFormatters.formatMl(drunk)} trên '
            '${HomeFormatters.formatMl(goal)} ml.'
        : summary.hasError
            ? 'Chưa tải được lượng nước hôm nay.'
            : 'Đang tải lượng nước hôm nay.';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppScreenHeader(
                      title: 'Nước trong cơ thể',
                      subtitle: status,
                      showBack: false,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height:
                          (constraints.maxHeight * 0.55).clamp(300.0, 620.0),
                      child: Center(
                        child: Semantics(
                          image: true,
                          label: 'Hình cơ thể, nước dâng tới '
                              '${(level.clamp(0, 1) * 100).round()}% theo '
                              'lượng bạn uống hôm nay',
                          child: BodyFigure(
                            level: level.toDouble(),
                            selected: _selected?.id,
                            onSelect: _select,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    KeyedSubtree(key: _cardKey, child: _answer()),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final part in bodyParts)
                          AppPillChoice(
                            label: part.name,
                            selected: part.id == _selected?.id,
                            onTap: () => _select(part.id),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Tỉ lệ nước theo Cục Khảo sát Địa chất Mỹ (USGS). Mực '
                      'nước trong hình là tiến độ hôm nay, không phải lượng '
                      'nước thật trong cơ thể bạn.',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _answer() {
    final part = _selected;
    if (part == null) {
      return const AppSurface(
        child: Text(
          'Chạm vào một bộ phận để xem nơi đó chứa bao nhiêu nước.',
          style: AppTextStyles.bodyLarge,
        ),
      );
    }
    return AppSurface(
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              children: [
                Text(
                  '${part.waterPercent}%',
                  style: AppTextStyles.displayMedium.copyWith(
                    color: AppColors.cyanLight,
                  ),
                ),
                Text(
                  '${part.name.toLowerCase()} là nước',
                  style: AppTextStyles.bodyMedium,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(part.title, style: AppTextStyles.titleMedium),
            const SizedBox(height: AppSpacing.xxs),
            Text(part.fact, style: AppTextStyles.bodyMedium),
          ],
        ),
      ),
    );
  }
}

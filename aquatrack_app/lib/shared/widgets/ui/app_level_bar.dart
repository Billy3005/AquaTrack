import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Level and XP progress indicator rendered as a small horizontal waterline.
///
/// Uses XP purple (`#7B5EA7`) for the progress fill and light purple
/// (`#B8A0D4`) for level labels and the crisp waterline crest. Respects
/// `MediaQuery.disableAnimations`.
class AppLevelBar extends StatefulWidget {
  final int level;
  final String? rankName;
  final int currentXp;
  final int nextLevelXp;
  final VoidCallback? onTap;
  final bool compact;

  const AppLevelBar({
    super.key,
    required this.level,
    this.rankName,
    required this.currentXp,
    required this.nextLevelXp,
    this.onTap,
    this.compact = false,
  });

  @override
  State<AppLevelBar> createState() => _AppLevelBarState();
}

class _AppLevelBarState extends State<AppLevelBar> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final progress = widget.nextLevelXp > 0
        ? (widget.currentXp / widget.nextLevelXp).clamp(0.0, 1.0)
        : 0.0;
    final duration = AppMotion.resolve(context, AppMotion.standard);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xs,
          runSpacing: 2,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Cấp ${widget.level}',
                  style: AppTextStyles.labelLarge.copyWith(
                    color: AppColors.xpPurpleLight,
                    fontFeatures: AppTextStyles.tabularFigures,
                  ),
                ),
                if (widget.rankName != null && widget.rankName!.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      widget.rankName!,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
            Text(
              '${widget.currentXp} / ${widget.nextLevelXp} XP',
              style: AppTextStyles.labelSmall.copyWith(
                color: AppColors.textSecondary,
                fontFeatures: AppTextStyles.tabularFigures,
              ),
            ),
          ],
        ),
        SizedBox(height: widget.compact ? 6 : AppSpacing.xs),
        ClipRRect(
          borderRadius: AppRadius.pill,
          child: SizedBox(
            height: widget.compact ? 6 : 8,
            width: double.infinity,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: progress),
              duration: duration,
              curve: AppMotion.standardCurve,
              builder: (context, value, _) {
                return CustomPaint(
                  painter: _WaterlineBarPainter(progress: value),
                );
              },
            ),
          ),
        ),
      ],
    );

    final semanticText =
        'Cấp ${widget.level}${widget.rankName != null ? ', ${widget.rankName}' : ''}, '
        '${widget.currentXp} trên ${widget.nextLevelXp} XP';

    if (widget.onTap == null) {
      return Semantics(label: semanticText, child: content);
    }

    return Semantics(
      button: true,
      label: semanticText,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.surfaceAll,
            side: _focused
                ? const BorderSide(color: AppColors.cyanLight, width: 2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: AppRadius.surfaceAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xs,
              ),
              child: Center(child: content),
            ),
          ),
        ),
      ),
    );
  }
}

class _WaterlineBarPainter extends CustomPainter {
  final double progress;

  const _WaterlineBarPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final trackPaint = Paint()..color = AppColors.surfaceLight;
    canvas.drawRect(Offset.zero & size, trackPaint);

    final fillWidth = (size.width * progress).clamp(0.0, size.width);
    if (fillWidth <= 0) return;

    // XP purple fill body
    final fillPaint = Paint()..color = AppColors.xpPurple;
    canvas.drawRect(Rect.fromLTWH(0, 0, fillWidth, size.height), fillPaint);

    // Subtle top waterline meniscus along the filled span
    final crestPaint = Paint()..color = AppColors.xpPurpleLight;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, fillWidth, size.height * 0.28),
      crestPaint,
    );
  }

  @override
  bool shouldRepaint(_WaterlineBarPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

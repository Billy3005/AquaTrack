import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/number_format.dart';

/// Quiet horizontal waterline progress indicator.
///
/// Defaults to level & XP progress using XP purple (`#7B5EA7`) for the fill
/// and light purple (`#B8A0D4`) for labels and the crisp waterline crest.
/// Use [AppLevelBar.progress] for non-XP progress (such as daily mission or
/// collection completion) while keeping the same restrained waterline language.
/// Respects `MediaQuery.disableAnimations`.
class AppLevelBar extends StatefulWidget {
  final int level;
  final String? rankName;
  final int currentXp;
  final int nextLevelXp;
  final String? label;
  final String? progressText;
  final double? progressValue;
  final Color? fillColor;
  final Color? crestColor;
  final Color? labelColor;
  final String? semanticLabel;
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
  })  : label = null,
        progressText = null,
        progressValue = null,
        fillColor = null,
        crestColor = null,
        labelColor = null,
        semanticLabel = null;

  /// Quiet waterline progress bar for generic progress (e.g. today's missions
  /// or avatar collection completion).
  const AppLevelBar.progress({
    super.key,
    required String this.label,
    required String this.progressText,
    required double progress,
    this.fillColor = AppColors.cyan,
    this.crestColor = AppColors.cyanLight,
    this.labelColor = AppColors.textPrimary,
    this.semanticLabel,
    this.onTap,
    this.compact = false,
  })  : level = 0,
        rankName = null,
        currentXp = 0,
        nextLevelXp = 0,
        progressValue = progress;

  @override
  State<AppLevelBar> createState() => _AppLevelBarState();
}

class _AppLevelBarState extends State<AppLevelBar> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final isGeneric = widget.progressValue != null;
    final progress = isGeneric
        ? widget.progressValue!.clamp(0.0, 1.0)
        : (widget.nextLevelXp > 0
            ? (widget.currentXp / widget.nextLevelXp).clamp(0.0, 1.0)
            : 0.0);
    final duration = AppMotion.resolve(context, AppMotion.standard);
    final fill = widget.fillColor ?? AppColors.xpPurple;
    final crest = widget.crestColor ?? AppColors.xpPurpleLight;
    final titleColor = widget.labelColor ?? AppColors.xpPurpleLight;

    final leftLabel = isGeneric ? widget.label! : 'Cấp ${widget.level}';
    final rightLabel = isGeneric
        ? widget.progressText!
        : '${formatThousands(widget.currentXp)} / ${formatThousands(widget.nextLevelXp)} XP';

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.xs,
            runSpacing: 2,
            children: [
              if (!isGeneric &&
                  widget.rankName != null &&
                  widget.rankName!.isNotEmpty)
                Wrap(
                  spacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      leftLabel,
                      style: AppTextStyles.labelLarge.copyWith(
                        color: titleColor,
                        fontFeatures: AppTextStyles.tabularFigures,
                      ),
                    ),
                    Text(
                      widget.rankName!,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                )
              else
                Text(
                  leftLabel,
                  style: AppTextStyles.labelLarge.copyWith(
                    color: titleColor,
                    fontFeatures: AppTextStyles.tabularFigures,
                  ),
                ),
              Text(
                rightLabel,
                style: AppTextStyles.labelSmall.copyWith(
                  color: AppColors.textSecondary,
                  fontFeatures: AppTextStyles.tabularFigures,
                ),
              ),
            ],
          ),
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
                  painter: _WaterlineBarPainter(
                    progress: value,
                    fillColor: fill,
                    crestColor: crest,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );

    final semanticText = widget.semanticLabel ??
        (isGeneric
            ? '$leftLabel, $rightLabel'
            : 'Cấp ${widget.level}${widget.rankName != null ? ', ${widget.rankName}' : ''}, '
                '${widget.currentXp} trên ${widget.nextLevelXp} XP');

    if (widget.onTap == null) {
      return Semantics(
        label: semanticText,
        child: ExcludeSemantics(child: content),
      );
    }

    return Semantics(
      container: true,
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
              child: ExcludeSemantics(child: Center(child: content)),
            ),
          ),
        ),
      ),
    );
  }
}

class _WaterlineBarPainter extends CustomPainter {
  final double progress;
  final Color fillColor;
  final Color crestColor;

  const _WaterlineBarPainter({
    required this.progress,
    required this.fillColor,
    required this.crestColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final trackPaint = Paint()..color = AppColors.surfaceLight;
    canvas.drawRect(Offset.zero & size, trackPaint);

    final fillWidth = (size.width * progress).clamp(0.0, size.width);
    if (fillWidth <= 0) return;

    final fillPaint = Paint()..color = fillColor;
    canvas.drawRect(Rect.fromLTWH(0, 0, fillWidth, size.height), fillPaint);

    // Subtle top waterline meniscus along the filled span
    final crestPaint = Paint()..color = crestColor;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, fillWidth, size.height * 0.28),
      crestPaint,
    );
  }

  @override
  bool shouldRepaint(_WaterlineBarPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.crestColor != crestColor;
  }
}

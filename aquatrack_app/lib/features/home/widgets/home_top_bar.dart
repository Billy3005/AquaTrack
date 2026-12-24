import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import 'home_formatters.dart';

/// Single-row slim top line sitting inside the top of the Home waterline vessel.
///
/// Always stays on one row: keeps streak and level, hiding coins first and
/// weather second when horizontal space or large text scale is tight.
class HomeTopBar extends StatelessWidget {
  final int streakDays;
  final int level;
  final String? levelName;
  final int? coins;
  final String? weatherLocation;
  final double? weatherTempC;
  final bool isHot;
  final bool isNight;
  final VoidCallback? onTapWeather;
  final VoidCallback onTapLevel;
  final VoidCallback onTapCoins;

  const HomeTopBar({
    super.key,
    required this.streakDays,
    required this.level,
    this.levelName,
    this.coins,
    this.weatherLocation,
    this.weatherTempC,
    required this.isHot,
    required this.isNight,
    this.onTapWeather,
    required this.onTapLevel,
    required this.onTapCoins,
  });

  @override
  Widget build(BuildContext context) {
    final hasWeather = weatherTempC != null;
    final hasCoins = coins != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xxs,
        AppSpacing.sm,
        0,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
          final effectiveWidth = constraints.maxWidth / textScale;

          // Progressive single-row budget: hide coins first, then weather,
          // so streak + level always stay on one crisp line.
          final showWeather = hasWeather && effectiveWidth >= 255;
          final showCoins = hasCoins && effectiveWidth >= 335;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Streak (always kept, ellipsizes safely at 320 dp scale 2.0)
              Flexible(
                flex: showWeather ? 0 : 1,
                fit: showWeather ? FlexFit.loose : FlexFit.tight,
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: showWeather ? 1 : null,
                  child: _InlineMetric(
                    icon: Icons.local_fire_department_rounded,
                    iconColor: AppColors.streakOrange,
                    label: '$streakDays ngày',
                    labelColor: AppColors.streakOrange,
                    semanticLabel: 'Chuỗi $streakDays ngày uống đủ nước',
                  ),
                ),
              ),

              // Weather (only when known and fits cleanly on the single row)
              if (showWeather) ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _WeatherMetric(
                    onTap: onTapWeather,
                    icon: isHot
                        ? Icons.wb_sunny_rounded
                        : isNight
                            ? Icons.nightlight_round
                            : Icons.thermostat_rounded,
                    iconColor:
                        isHot ? AppColors.streakOrange : AppColors.cyanLight,
                    label:
                        weatherLocation != null && weatherLocation!.isNotEmpty
                            ? '$weatherLocation ${weatherTempC!.round()}°C'
                            : '${weatherTempC!.round()}°C',
                    labelColor: isHot
                        ? AppColors.streakOrange
                        : AppColors.textSecondary,
                    semanticLabel: weatherLocation != null &&
                            weatherLocation!.isNotEmpty
                        ? 'Thời tiết $weatherLocation ${weatherTempC!.round()} độ C'
                        : 'Thời tiết ${weatherTempC!.round()} độ C',
                  ),
                ),
              ],

              const SizedBox(width: AppSpacing.xs),

              // Level (always kept)
              Flexible(
                flex: 0,
                child: _TappableTopItem(
                  icon: Icons.auto_awesome_rounded,
                  iconColor: AppColors.xpPurpleLight,
                  label: 'Cấp $level',
                  labelColor: AppColors.xpPurpleLight,
                  semanticLabel:
                      'Cấp $level${levelName != null ? ', $levelName' : ''}, mở màn hình cấp độ',
                  onTap: onTapLevel,
                ),
              ),

              // Coins (hidden first when tight)
              if (showCoins)
                _TappableTopItem(
                  icon: Icons.monetization_on_outlined,
                  iconColor: AppColors.warning,
                  label: HomeFormatters.formatMl(coins!),
                  labelColor: AppColors.textSecondary,
                  semanticLabel: '$coins xu, mở cửa hàng',
                  onTap: onTapCoins,
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Temperature. Tappable only while it shows the default city, to offer the
/// user's own location instead.
class _WeatherMetric extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final Color labelColor;
  final String semanticLabel;
  final VoidCallback? onTap;

  const _WeatherMetric({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.labelColor,
    required this.semanticLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (onTap == null) {
      return _InlineMetric(
        icon: icon,
        iconColor: iconColor,
        label: label,
        labelColor: labelColor,
        semanticLabel: semanticLabel,
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: _TappableTopItem(
        icon: icon,
        iconColor: iconColor,
        label: label,
        labelColor: labelColor,
        semanticLabel: '$semanticLabel. Chạm để xem thời tiết nơi bạn ở',
        onTap: onTap!,
      ),
    );
  }
}

class _InlineMetric extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final Color labelColor;
  final String semanticLabel;

  const _InlineMetric({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.labelColor,
    required this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: iconColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelMedium.copyWith(
                color: labelColor,
                fontWeight: FontWeight.w600,
                fontFeatures: AppTextStyles.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TappableTopItem extends StatefulWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final Color labelColor;
  final String semanticLabel;
  final VoidCallback onTap;

  const _TappableTopItem({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.labelColor,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  State<_TappableTopItem> createState() => _TappableTopItemState();
}

class _TappableTopItemState extends State<_TappableTopItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: widget.semanticLabel,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTouchTarget,
          minWidth: AppSpacing.minTouchTarget,
        ),
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.pill,
            side: _focused
                ? const BorderSide(color: AppColors.cyanLight, width: 2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: AppRadius.pill,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: 15, color: widget.iconColor),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.labelMedium.copyWith(
                        color: widget.labelColor,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppTextStyles.tabularFigures,
                      ),
                    ),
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

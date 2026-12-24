import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import 'home_formatters.dart';

/// Measured tick mark on the right edge of [WaterlineHero].
class MeasuringCupTick {
  final double fraction;
  final double tickY;
  final double tickLength;
  final String label;
  final Rect labelRect;

  const MeasuringCupTick({
    required this.fraction,
    required this.tickY,
    required this.tickLength,
    required this.label,
    required this.labelRect,
  });
}

/// Horizontal exclusion span `[left, right]` where the bright waterline crest
/// fades to zero opacity so it never strikes through text.
class WaterlineExclusionSpan {
  final double left;
  final double right;

  const WaterlineExclusionSpan(this.left, this.right);
}

/// Shared geometry helper used by BOTH [WaterlineHero] painting and layout
/// verification tests so waterline Y coordinates, wave amplitude, tick label
/// rectangles, and text-fade spans stay mathematically identical.
class WaterlineGeometry {
  static const List<double> tickFractions = <double>[0.25, 0.50, 0.75, 1.00];
  static const double ticksLaneWidth = 54;
  static const double maxIdleWaveAmp = 2.2;
  static const double labelAboveTickGap = 5.0;

  final double width;
  final double height;
  final double waterTopY;
  final double waterBottomY;
  final int goalMl;
  final double dropWidth;

  const WaterlineGeometry({
    required this.width,
    required this.height,
    required this.waterTopY,
    required this.waterBottomY,
    required this.goalMl,
    required this.dropWidth,
  });

  /// Exact Y coordinate of the waterline for a hydration fraction `0.0..1.0`.
  double yForFraction(double fraction) {
    final f = fraction.clamp(0.0, 1.0);
    return waterBottomY - (waterBottomY - waterTopY) * f;
  }

  /// Maximum vertical wave amplitude around [yForFraction] at rest (without
  /// active tap ripple).
  double idleWaveAmplitude(double progress) {
    final p = progress.clamp(0.0, 1.0);
    if (p >= 1.0 || p <= 0.005) return 0.0;
    return maxIdleWaveAmp;
  }

  /// Computes each measuring-cup tick and its label [Rect] positioned cleanly
  /// ABOVE the tick line so the waterline at that tick never touches the text.
  List<MeasuringCupTick> computeTicks(TextDirection textDirection) {
    if (goalMl <= 0) return const <MeasuringCupTick>[];

    final result = <MeasuringCupTick>[];
    for (final fraction in tickFractions) {
      final y = yForFraction(fraction);
      final isTopMark = fraction >= 0.999;
      final tickLength = isTopMark ? 12.0 : 8.0;
      final mlValue = HomeFormatters.measuringCupTickMl(goalMl, fraction);
      final label = HomeFormatters.formatMl(mlValue);

      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: AppTextStyles.fontText,
            fontSize: 12,
            fontWeight: isTopMark ? FontWeight.w600 : FontWeight.w500,
            fontFeatures: AppTextStyles.tabularFigures,
          ),
        ),
        textDirection: textDirection,
        maxLines: 1,
      )..layout();

      final labelLeft = width - tickLength - 4 - tp.width;
      final labelBottom = y - labelAboveTickGap;
      final labelTop = labelBottom - tp.height;

      result.add(
        MeasuringCupTick(
          fraction: fraction,
          tickY: y,
          tickLength: tickLength,
          label: label,
          labelRect: Rect.fromLTWH(labelLeft, labelTop, tp.width, tp.height),
        ),
      );
    }
    return result;
  }

  /// Returns horizontal exclusion spans where the bright waterline crest must
  /// be faded to zero opacity because the waterline band `[y - bandHalf, y + bandHalf]`
  /// vertically intersects [heroTextRect] or any right-edge tick label.
  List<WaterlineExclusionSpan> computeCrestExclusions({
    required double progress,
    required double waveAmplitude,
    required Rect? heroTextRect,
    required List<MeasuringCupTick> ticks,
  }) {
    final y = yForFraction(progress);
    const double strokeClearance = 3.0;
    final lineTop = y - waveAmplitude - strokeClearance;
    final lineBottom = y + waveAmplitude + strokeClearance;

    bool overlapsY(Rect rect) =>
        lineBottom >= rect.top && lineTop <= rect.bottom;

    final spans = <WaterlineExclusionSpan>[];

    if (heroTextRect != null && overlapsY(heroTextRect)) {
      spans.add(
        WaterlineExclusionSpan(
          (heroTextRect.left - 8).clamp(0.0, width),
          (heroTextRect.right + 10).clamp(0.0, width),
        ),
      );
    }

    for (final tick in ticks) {
      if (overlapsY(tick.labelRect)) {
        spans.add(
          WaterlineExclusionSpan(
            (tick.labelRect.left - 6).clamp(0.0, width),
            (tick.labelRect.right + 6).clamp(0.0, width),
          ),
        );
      }
    }

    spans.sort((a, b) => a.left.compareTo(b.left));
    return spans;
  }
}

/// The signature "Mực nước" (waterline) hero vessel at the very top of Home.
///
/// - Starts edge-to-edge behind the status bar and [topBar], spanning ~44% of
///   viewport height (`clamp(272, 420)` dp).
/// - Water deepens smoothly into [AppColors.background] at the bottom with no
///   hard seam.
/// - Calibrated measuring-cup ticks & rounded ml labels sit on the right edge
///   at 25%, 50%, 75%, and 100%, with each label placed just above its tick and
///   clear of the wave.
/// - The bright waterline crest smoothly fades behind the hero text block and
///   any overlapping tick label so text is never struck by the line.
/// - The Living Drop mascot (~86–112 dp) floats buoyantly on the surface with
///   an opaque body that hides the waterline behind it (calm & bright at 100%,
///   static under reduced motion).
/// - Logging a drink raises the water over ~700 ms with one expanding ripple
///   from the drop while the hero number counts up in step.
class WaterlineHero extends StatefulWidget {
  final Widget topBar;
  final int currentMl;
  final int goalMl;
  final bool isNight;

  /// Increment this counter whenever the user logs a drink to play one outward
  /// surface ripple from the drop.
  final int logRippleTrigger;
  final bool showXpGain;

  /// Real server-confirmed XP earned for the last drink; when `<= 0` the pill
  /// stays hidden so we never promise XP after the 200 XP daily cap.
  final int? xpGainAmount;
  final VoidCallback onTapFormula;

  const WaterlineHero({
    super.key,
    required this.topBar,
    required this.currentMl,
    required this.goalMl,
    required this.isNight,
    required this.logRippleTrigger,
    required this.showXpGain,
    this.xpGainAmount,
    required this.onTapFormula,
  });

  /// Computes the hero geometry for a given [MediaQueryData] and [goalMl],
  /// shared by the widget and geometry verification tests.
  static WaterlineGeometry computeGeometry({
    required double viewportWidth,
    required double viewportHeight,
    required double topInset,
    required double textScale,
    required int goalMl,
  }) {
    final baseHeight = (viewportHeight * 0.44).clamp(272.0, 420.0);
    final minForText = textScale >= 1.8 ? 320.0 : 272.0;
    final vesselHeight = math.max(baseHeight, minForText);

    final double dropWidth = viewportWidth >= 600
        ? 112
        : viewportWidth >= 360
            ? 100
            : 86;

    final double dropHeight = dropWidth * 1.13;
    final double waterTopY = topInset + 52 + dropHeight * 0.58;
    final double waterBottomY = vesselHeight - dropHeight * 0.42 - 8;

    return WaterlineGeometry(
      width: viewportWidth,
      height: vesselHeight,
      waterTopY: waterTopY,
      waterBottomY: waterBottomY,
      goalMl: goalMl,
      dropWidth: dropWidth,
    );
  }

  @override
  State<WaterlineHero> createState() => _WaterlineHeroState();
}

class _WaterlineHeroState extends State<WaterlineHero>
    with TickerProviderStateMixin {
  final GlobalKey _vesselKey = GlobalKey();
  final GlobalKey _heroTextKey = GlobalKey();

  late AnimationController _levelController;
  late Animation<double> _levelAnimation;
  late Animation<int> _mlCountAnimation;
  late AnimationController _rippleController;
  AnimationController? _ambientController;

  double _displayedProgress = 0.0;
  int _displayedMl = 0;
  Rect? _measuredHeroTextRect;

  double get _targetProgress => widget.goalMl > 0
      ? (widget.currentMl / widget.goalMl).clamp(0.0, 1.0)
      : 0.0;

  bool get _isGoal => widget.goalMl > 0 && widget.currentMl >= widget.goalMl;

  @override
  void initState() {
    super.initState();
    _displayedProgress = _targetProgress;
    _displayedMl = widget.currentMl;
    _levelController = AnimationController(
      vsync: this,
      duration: AppMotion.waterRise,
    );
    _levelAnimation = AlwaysStoppedAnimation<double>(_displayedProgress);
    _mlCountAnimation = AlwaysStoppedAnimation<int>(_displayedMl);
    _rippleController = AnimationController(
      vsync: this,
      duration: AppMotion.waterRipple,
    );
  }

  void _syncAmbientMotion(BuildContext context) {
    final reduce = AppMotion.reduceMotion(context);
    final shouldRun = !reduce && !_isGoal;

    if (!shouldRun) {
      _ambientController?.stop();
      _ambientController?.dispose();
      _ambientController = null;
    } else {
      _ambientController ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3400),
      )..repeat();
    }
  }

  void _scheduleHeroTextMeasurement() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vesselBox =
          _vesselKey.currentContext?.findRenderObject() as RenderBox?;
      final textBox =
          _heroTextKey.currentContext?.findRenderObject() as RenderBox?;
      if (vesselBox == null ||
          textBox == null ||
          !vesselBox.hasSize ||
          !textBox.hasSize) {
        return;
      }
      final offset = textBox.localToGlobal(Offset.zero, ancestor: vesselBox);
      final nextRect = offset & textBox.size;
      if (_measuredHeroTextRect == null ||
          (_measuredHeroTextRect!.top - nextRect.top).abs() > 0.5 ||
          (_measuredHeroTextRect!.bottom - nextRect.bottom).abs() > 0.5 ||
          (_measuredHeroTextRect!.left - nextRect.left).abs() > 0.5 ||
          (_measuredHeroTextRect!.right - nextRect.right).abs() > 0.5) {
        setState(() {
          _measuredHeroTextRect = nextRect;
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = AppMotion.reduceMotion(context);
    if (reduce) {
      _levelController.stop();
      _rippleController.stop();
      _rippleController.value = 0;
      _displayedProgress = _targetProgress;
      _displayedMl = widget.currentMl;
      _levelAnimation = AlwaysStoppedAnimation<double>(_targetProgress);
      _mlCountAnimation = AlwaysStoppedAnimation<int>(_displayedMl);
    }
    _syncAmbientMotion(context);
  }

  @override
  void didUpdateWidget(WaterlineHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reduce = AppMotion.reduceMotion(context);
    final nextProgress = _targetProgress;
    final nextMl = widget.currentMl;

    if ((nextProgress - _displayedProgress).abs() > 0.0005 ||
        nextMl != _displayedMl) {
      if (reduce) {
        _levelController.stop();
        _displayedProgress = nextProgress;
        _displayedMl = nextMl;
        _levelAnimation = AlwaysStoppedAnimation<double>(nextProgress);
        _mlCountAnimation = AlwaysStoppedAnimation<int>(nextMl);
      } else {
        final fromProgress = _levelAnimation.value;
        final fromMl = _mlCountAnimation.value;
        final curved = CurvedAnimation(
          parent: _levelController,
          curve: AppMotion.waterCurve,
        );
        _levelAnimation = Tween<double>(
          begin: fromProgress,
          end: nextProgress,
        ).animate(curved);
        _mlCountAnimation = IntTween(
          begin: fromMl,
          end: nextMl,
        ).animate(curved);
        _displayedProgress = nextProgress;
        _displayedMl = nextMl;
        _levelController.forward(from: 0);
      }
    }

    if (widget.logRippleTrigger != oldWidget.logRippleTrigger) {
      if (reduce) {
        _rippleController.stop();
        _rippleController.value = 0;
      } else {
        _rippleController.forward(from: 0);
      }
    }

    _syncAmbientMotion(context);
  }

  @override
  void dispose() {
    _levelController.dispose();
    _rippleController.dispose();
    _ambientController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final topInset = media.padding.top;
    final viewportHeight = media.size.height;
    final viewportWidth = media.size.width;
    final textScale = media.textScaler.scale(14) / 14;

    final geometry = WaterlineHero.computeGeometry(
      viewportWidth: viewportWidth,
      viewportHeight: viewportHeight,
      topInset: topInset,
      textScale: textScale,
      goalMl: widget.goalMl,
    );

    final double rightReserved =
        WaterlineGeometry.ticksLaneWidth + geometry.dropWidth + 12;

    // Conservative fallback rect on frame 0 before post-frame measurement so
    // the waterline crest never strikes hero text even on the initial frame.
    final fallbackHeroRect = Rect.fromLTRB(
      AppSpacing.lg,
      topInset + 56,
      (viewportWidth - rightReserved).clamp(AppSpacing.lg, viewportWidth),
      geometry.height - AppSpacing.md,
    );
    final effectiveHeroTextRect = _measuredHeroTextRect ?? fallbackHeroRect;
    _scheduleHeroTextMeasurement();

    final rawPercent =
        widget.goalMl > 0 ? (widget.currentMl / widget.goalMl) * 100.0 : 0.0;
    final isGoal = rawPercent >= 100.0;
    final isLow = rawPercent < 31.0;

    final statusSentence = HomeFormatters.heroStatusSentence(
      currentMl: widget.currentMl,
      goalMl: widget.goalMl,
      isNight: widget.isNight,
    );

    final Color waterTopColor;
    final Color crestColor;
    if (isGoal) {
      waterTopColor = const Color(0xFF135070);
      crestColor = AppColors.cyanLight;
    } else if (isLow) {
      waterTopColor = const Color(0xFF0E324C);
      crestColor = AppColors.cyan;
    } else if (widget.isNight) {
      waterTopColor = const Color(0xFF0B304A);
      crestColor = AppColors.cyan;
    } else {
      waterTopColor = const Color(0xFF0F4461);
      crestColor = AppColors.cyan;
    }

    final listenables = <Listenable>[
      _levelController,
      _rippleController,
      if (_ambientController != null) _ambientController!,
    ];

    const heroTextShadows = <Shadow>[
      Shadow(color: Color(0xD90D1B2A), blurRadius: 10),
      Shadow(color: Color(0x990D1B2A), blurRadius: 2),
    ];

    return SizedBox(
      key: _vesselKey,
      height: geometry.height,
      width: double.infinity,
      child: Stack(
        children: [
          // 1. Full-bleed water, depth gradient, measuring-cup ticks & mascot drop
          Positioned.fill(
            child: AnimatedBuilder(
              animation: Listenable.merge(listenables),
              builder: (context, _) {
                return CustomPaint(
                  painter: _WaterlineVesselPainter(
                    geometry: geometry,
                    progress: _levelAnimation.value,
                    rippleProgress: _rippleController.value,
                    ambientPhase:
                        (_ambientController?.value ?? 0.0) * 2 * math.pi,
                    animateAmbient: _ambientController != null,
                    waterTopColor: waterTopColor,
                    crestColor: crestColor,
                    heroTextRect: effectiveHeroTextRect,
                    isGoal: isGoal,
                    isLow: isLow,
                    isNight: widget.isNight,
                    textDirection: Directionality.of(context),
                  ),
                );
              },
            ),
          ),

          // 2. Slim top line inside the vessel, below status bar inset
          Positioned(
            top: topInset,
            left: 0,
            right: 0,
            child: widget.topBar,
          ),

          // 3. Large hero number & one plain sentence INSIDE the vessel
          Positioned(
            top: topInset + 56,
            left: AppSpacing.lg,
            right: rightReserved,
            bottom: AppSpacing.md,
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedBuilder(
                animation: _levelController,
                builder: (context, _) {
                  final shownMl = _mlCountAnimation.value;
                  return Column(
                    key: _heroTextKey,
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.showXpGain &&
                          (widget.xpGainAmount ?? 0) > 0) ...[
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceLight,
                              borderRadius: AppRadius.pill,
                              border: Border.all(
                                color: AppColors.xpPurple,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              '+${widget.xpGainAmount} XP',
                              style: AppTextStyles.labelSmall.copyWith(
                                color: AppColors.xpPurpleLight,
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppTextStyles.tabularFigures,
                              ),
                            ),
                          ),
                        ),
                      ],
                      Semantics(
                        label: 'Đã uống $shownMl trên ${widget.goalMl} mililit',
                        excludeSemantics: true,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            HomeFormatters.formatMl(shownMl),
                            maxLines: 1,
                            style: AppTextStyles.waterAmount.copyWith(
                              fontSize: 48,
                              height: 1.0,
                              color: isGoal
                                  ? AppColors.cyanLight
                                  : AppColors.textPrimary,
                              shadows: heroTextShadows,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '/ ${HomeFormatters.formatMl(widget.goalMl)} ml',
                                // Already said with the amount above.
                                semanticsLabel: '',
                                maxLines: 1,
                                style: AppTextStyles.titleLarge.copyWith(
                                  fontFamily: AppTextStyles.fontDisplay,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFFD8E9F7),
                                  fontFeatures: AppTextStyles.tabularFigures,
                                  shadows: heroTextShadows,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          _FormulaIconButton(onTap: widget.onTapFormula),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        statusSentence,
                        softWrap: true,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: const Color(0xFFE6F1FA),
                          height: 1.4,
                          shadows: heroTextShadows,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormulaIconButton extends StatefulWidget {
  final VoidCallback onTap;

  const _FormulaIconButton({required this.onTap});

  @override
  State<_FormulaIconButton> createState() => _FormulaIconButtonState();
}

class _FormulaIconButtonState extends State<_FormulaIconButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: 'Xem công thức tính mục tiêu nước',
      child: Tooltip(
        message: 'Công thức mục tiêu nước',
        child: Material(
          color: Colors.transparent,
          shape: CircleBorder(
            side: _focused
                ? const BorderSide(color: AppColors.cyanLight, width: 2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            customBorder: const CircleBorder(),
            child: const SizedBox(
              width: AppSpacing.minTouchTarget,
              height: AppSpacing.minTouchTarget,
              child: Icon(
                Icons.info_outline_rounded,
                size: 19,
                color: Color(0xFFD8E9F7),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the full-bleed water depth gradient, text-respecting waterline crest,
/// calibrated measuring-cup ticks & labels on the right edge, ripple on drink
/// log, and the opaque, breathing, wave-tilted Living Drop mascot.
class _WaterlineVesselPainter extends CustomPainter {
  final WaterlineGeometry geometry;
  final double progress;
  final double rippleProgress;
  final double ambientPhase;
  final bool animateAmbient;
  final Color waterTopColor;
  final Color crestColor;
  final Rect heroTextRect;
  final bool isGoal;
  final bool isLow;
  final bool isNight;
  final TextDirection textDirection;

  const _WaterlineVesselPainter({
    required this.geometry,
    required this.progress,
    required this.rippleProgress,
    required this.ambientPhase,
    required this.animateAmbient,
    required this.waterTopColor,
    required this.crestColor,
    required this.heroTextRect,
    required this.isGoal,
    required this.isLow,
    required this.isNight,
    required this.textDirection,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = progress.clamp(0.0, 1.0);

    // Base deep navy canvas
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.background,
    );

    final surfaceY = geometry.yForFraction(p);
    final dropCenterX =
        w - WaterlineGeometry.ticksLaneWidth - (geometry.dropWidth / 2) - 4;

    final activeRipple = rippleProgress > 0.0 && rippleProgress < 1.0;
    final rippleDecay = activeRipple ? (1.0 - rippleProgress) : 0.0;
    final rippleAmp = (isGoal ? 2.0 : 5.5) * rippleDecay;

    final double idleAmp = geometry.idleWaveAmplitude(p);
    final double phase = animateAmbient ? ambientPhase : 0.4;
    final double maxAmp = idleAmp + rippleAmp;

    double waveDyAt(double x) {
      double dy = 0.0;
      if (idleAmp > 0) {
        dy += math.sin((x / w) * 2.2 * math.pi + phase) * idleAmp;
      }
      if (activeRipple) {
        final dist = ((x - dropCenterX).abs() / (w * 0.65)).clamp(0.0, 1.0);
        final front = rippleProgress * 1.15;
        final env = math.exp(-((dist - front) * (dist - front)) * 12);
        dy += math.sin((dist * 9 - rippleProgress * 11) * math.pi) *
            rippleAmp *
            env;
      }
      return dy;
    }

    // Build full-width waterline surface path
    final waterPath = Path();
    final crestPath = Path();
    const int segments = 72;
    for (int i = 0; i <= segments; i++) {
      final x = (w / segments) * i;
      final y = (surfaceY + waveDyAt(x)).clamp(geometry.waterTopY - 8, h - 2);
      if (i == 0) {
        waterPath.moveTo(x, y);
        crestPath.moveTo(x, y);
      } else {
        waterPath.lineTo(x, y);
        crestPath.lineTo(x, y);
      }
    }
    waterPath
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    // 1. Water depth gradient: rich under the waterline -> exact page background
    //    at the bottom so there is NO hard bottom seam.
    final waterRect = Rect.fromLTWH(0, surfaceY - 8, w, h - surfaceY + 8);
    final midColor = Color.lerp(waterTopColor, AppColors.background, 0.42)!;
    canvas.drawPath(
      waterPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            waterTopColor,
            midColor,
            AppColors.background,
          ],
          stops: const <double>[0.0, 0.62, 1.0],
        ).createShader(waterRect),
    );

    // 2. Soft subsurface light band right below the waterline
    if (p > 0.005) {
      canvas.save();
      canvas.clipPath(waterPath);
      final bandRect = Rect.fromLTWH(0, surfaceY - 6, w, 28);
      canvas.drawRect(
        bandRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              crestColor.withValues(alpha: isGoal ? 0.30 : 0.20),
              crestColor.withValues(alpha: 0.0),
            ],
          ).createShader(bandRect),
      );
      canvas.restore();
    }

    // 3. Compute calibrated ticks & horizontal crest exclusions so the bright
    //    waterline stroke fades to 0 alpha behind hero text & overlapping labels.
    final ticks = geometry.computeTicks(textDirection);
    final exclusions = geometry.computeCrestExclusions(
      progress: p,
      waveAmplitude: maxAmp,
      heroTextRect: heroTextRect,
      ticks: ticks,
    );

    // 4. Expanding ripple ring centered on the floating drop after a drink log
    if (activeRipple) {
      final rippleRadiusX = 24.0 + rippleProgress * (w * 0.42);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(dropCenterX, surfaceY + 1),
          width: rippleRadiusX * 2,
          height: 8 + rippleProgress * 6,
        ),
        Paint()
          ..color = crestColor.withValues(alpha: 0.48 * rippleDecay)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // 5. Crisp full-width waterline meniscus, faded smoothly to zero alpha over
    //    any text block or tick label that the line would otherwise strike.
    _drawFadedCrest(
      canvas,
      width: w,
      crestPath: crestPath,
      baseAlpha: p <= 0.005 ? 0.5 : 0.95,
      exclusions: exclusions,
    );

    // 6. Calibrated measuring-cup ticks & labels (each label sits cleanly ABOVE
    //    its tick, clear of the wave).
    _drawMeasuringCupMarks(canvas, w, p, ticks);

    // 7. Opaque Living Drop mascot floating at the waterline — drawn AFTER the
    //    waterline so the drop body cleanly hides the line behind its face.
    final dropSurfaceY = surfaceY + waveDyAt(dropCenterX);
    final slope =
        (waveDyAt(dropCenterX + 12) - waveDyAt(dropCenterX - 12)) / 24;
    final double tiltRad =
        isGoal ? 0.0 : (math.atan(slope) * 0.85).clamp(-0.08, 0.08);
    final double breathScale =
        animateAmbient ? (1.0 + math.sin(ambientPhase) * 0.018) : 1.0;

    _drawLivingDropMascot(
      canvas,
      centerX: dropCenterX,
      surfaceY: dropSurfaceY,
      progress: p,
      tiltRad: tiltRad,
      breathScale: breathScale,
    );
  }

  /// Draws [crestPath] with a horizontal [LinearGradient] that smoothly fades
  /// to `alpha = 0` inside every [WaterlineExclusionSpan] so text is never
  /// struck by the line.
  void _drawFadedCrest(
    Canvas canvas, {
    required double width,
    required Path crestPath,
    required double baseAlpha,
    required List<WaterlineExclusionSpan> exclusions,
  }) {
    final fullColor = crestColor.withValues(alpha: baseAlpha);
    final transparentColor = crestColor.withValues(alpha: 0.0);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = isGoal ? 2.5 : 2.0
      ..strokeCap = StrokeCap.round;

    if (exclusions.isEmpty || width <= 0) {
      paint.color = fullColor;
      canvas.drawPath(crestPath, paint);
      return;
    }

    const double fadeWidth = 14.0;
    final colors = <Color>[];
    final stops = <double>[];

    void addStop(double x, Color color) {
      final t = (x / width).clamp(0.0, 1.0);
      if (stops.isNotEmpty && t < stops.last) {
        return;
      }
      stops.add(t);
      colors.add(color);
    }

    double cursor = 0.0;
    for (final span in exclusions) {
      final fadeInStart = math.max(cursor, span.left - fadeWidth);
      final hideStart = math.max(fadeInStart, span.left);
      final hideEnd = math.max(hideStart, span.right);
      final fadeOutEnd = math.min(width, hideEnd + fadeWidth);

      if (cursor == 0.0) {
        addStop(0.0, hideStart <= 0.0 ? transparentColor : fullColor);
      }
      if (fadeInStart > cursor) {
        addStop(fadeInStart, fullColor);
      }
      addStop(hideStart, transparentColor);
      addStop(hideEnd, transparentColor);
      if (fadeOutEnd > hideEnd) {
        addStop(fadeOutEnd, fullColor);
      }
      cursor = fadeOutEnd;
    }

    if (cursor < width) {
      addStop(width, fullColor);
    }

    if (stops.length < 2) {
      paint.color = fullColor;
    } else {
      paint.shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: colors,
        stops: stops,
      ).createShader(Rect.fromLTWH(0, 0, width, 10));
    }

    canvas.drawPath(crestPath, paint);
  }

  void _drawMeasuringCupMarks(
    Canvas canvas,
    double w,
    double currentProgress,
    List<MeasuringCupTick> ticks,
  ) {
    for (final tick in ticks) {
      final reached = currentProgress + 0.005 >= tick.fraction;
      final isTopMark = tick.fraction >= 0.999;

      final tickPaint = Paint()
        ..color = reached
            ? AppColors.cyanLight.withValues(alpha: isTopMark ? 0.9 : 0.65)
            : AppColors.textSecondary.withValues(alpha: 0.55)
        ..strokeWidth = isTopMark ? 1.5 : 1.0
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(w - tick.tickLength, tick.tickY),
        Offset(w, tick.tickY),
        tickPaint,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: tick.label,
          style: TextStyle(
            fontFamily: AppTextStyles.fontText,
            fontSize: 12,
            fontWeight: isTopMark ? FontWeight.w600 : FontWeight.w500,
            color: reached ? AppColors.cyanLight : const Color(0xFFA9C0DC),
            fontFeatures: AppTextStyles.tabularFigures,
            shadows: const <Shadow>[
              Shadow(color: Color(0xCC0D1B2A), blurRadius: 6),
            ],
          ),
        ),
        textDirection: textDirection,
        maxLines: 1,
      )..layout();

      tp.paint(canvas, tick.labelRect.topLeft);
    }
  }

  void _drawLivingDropMascot(
    Canvas canvas, {
    required double centerX,
    required double surfaceY,
    required double progress,
    required double tiltRad,
    required double breathScale,
  }) {
    final dropWidth = geometry.dropWidth;
    final dropH = dropWidth * 1.13;
    // Buoyantly nestled in the waterline (lower ~40% gently submerged so the
    // drop sits in the water and its tip stays cleanly below the top bar).
    final anchorY = surfaceY - dropH * 0.08;

    canvas.save();
    canvas.translate(centerX, anchorY);
    canvas.rotate(tiltRad);
    canvas.scale(breathScale, breathScale);

    final left = -dropWidth / 2;
    final top = -dropH / 2;
    final k = dropWidth / 100.0;

    // Classic Wafubi teardrop silhouette (100 x 113 viewBox)
    final dropPath = Path()
      ..moveTo(left + 50 * k, top + 5 * k)
      ..cubicTo(
        left + 50 * k,
        top + 5 * k,
        left + 12 * k,
        top + 55 * k,
        left + 12 * k,
        top + 76 * k,
      )
      ..cubicTo(
        left + 12 * k,
        top + 96 * k,
        left + 30 * k,
        top + 108 * k,
        left + 50 * k,
        top + 108 * k,
      )
      ..cubicTo(
        left + 70 * k,
        top + 108 * k,
        left + 88 * k,
        top + 96 * k,
        left + 88 * k,
        top + 76 * k,
      )
      ..cubicTo(
        left + 88 * k,
        top + 55 * k,
        left + 50 * k,
        top + 5 * k,
        left + 50 * k,
        top + 5 * k,
      )
      ..close();

    // Subtle serene aura ONLY at 100% calm & bright state
    if (isGoal) {
      canvas.drawCircle(
        Offset(0, 8 * k),
        dropWidth * 0.56,
        Paint()
          ..shader = RadialGradient(
            colors: [
              AppColors.cyanLight.withValues(alpha: 0.24),
              AppColors.cyanLight.withValues(alpha: 0.0),
            ],
          ).createShader(
            Rect.fromCircle(center: Offset(0, 8 * k), radius: dropWidth * 0.56),
          ),
      );
    }

    // 100% opaque navy body shell so the waterline is completely hidden behind
    // the drop (never cutting across the drop's face at 0% or 10%).
    canvas.drawPath(
      dropPath,
      Paint()..color = const Color(0xFF0A223A),
    );

    // Inner living fill level reflecting today's hydration (at least a tiny
    // meniscus at 0% so the mascot feels alive even on a fresh morning)
    final visualFill = isGoal ? 1.0 : math.max(0.14, progress);
    final fillTop = top + (108 - visualFill * 98) * k;

    final Color fillBottom = isGoal
        ? AppColors.cyan
        : isLow
            ? AppColors.dropLow
            : isNight
                ? AppColors.cyanDark
                : AppColors.cyan;
    final Color fillTopColor = isGoal
        ? AppColors.cyanLight
        : isLow
            ? AppColors.cyan.withValues(alpha: 0.72)
            : AppColors.cyanLight;

    canvas.save();
    canvas.clipPath(dropPath);

    final fillRect = Rect.fromLTWH(
      left,
      fillTop,
      dropWidth,
      top + dropH - fillTop + 4,
    );
    canvas.drawRect(
      fillRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [fillTopColor, fillBottom],
        ).createShader(fillRect),
    );

    // Subtle internal highlight bubbles
    if (progress > 0.25) {
      canvas.drawCircle(
        Offset(left + 38 * k, math.max(fillTop + 14 * k, top + 46 * k)),
        2.5 * k,
        Paint()..color = Colors.white.withValues(alpha: 0.45),
      );
    }
    if (progress > 0.55) {
      canvas.drawCircle(
        Offset(left + 64 * k, math.max(fillTop + 24 * k, top + 58 * k)),
        1.7 * k,
        Paint()..color = Colors.white.withValues(alpha: 0.35),
      );
    }
    canvas.restore();

    // Crisp drop outline
    canvas.drawPath(
      dropPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = isGoal
            ? AppColors.textPrimary.withValues(alpha: 0.75)
            : AppColors.cyanLight.withValues(alpha: 0.65),
    );

    // Specular shell gloss curve
    canvas.drawPath(
      Path()
        ..moveTo(left + 30 * k, top + 34 * k)
        ..quadraticBezierTo(
          left + 25 * k,
          top + 58 * k,
          left + 37 * k,
          top + 76 * k,
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: isGoal ? 0.6 : 0.42),
    );

    // Friendly minimal eyes for the mascot character (quiet, never cartoony)
    final eyeY = top + 72 * k;
    final eyeColor = isGoal ? AppColors.onCyan : AppColors.textPrimary;
    canvas.drawCircle(
      Offset(left + 40 * k, eyeY),
      2.3 * k,
      Paint()..color = eyeColor.withValues(alpha: 0.85),
    );
    canvas.drawCircle(
      Offset(left + 60 * k, eyeY),
      2.3 * k,
      Paint()..color = eyeColor.withValues(alpha: 0.85),
    );
    // Calm subtle smile
    canvas.drawPath(
      Path()
        ..moveTo(left + 45 * k, top + 80 * k)
        ..quadraticBezierTo(
          left + 50 * k,
          top + (isGoal ? 85.5 : 83.5) * k,
          left + 55 * k,
          top + 80 * k,
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = eyeColor.withValues(alpha: 0.8),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(_WaterlineVesselPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.rippleProgress != rippleProgress ||
        oldDelegate.ambientPhase != ambientPhase ||
        oldDelegate.animateAmbient != animateAmbient ||
        oldDelegate.waterTopColor != waterTopColor ||
        oldDelegate.crestColor != crestColor ||
        oldDelegate.heroTextRect != heroTextRect ||
        oldDelegate.geometry.waterTopY != geometry.waterTopY ||
        oldDelegate.geometry.waterBottomY != geometry.waterBottomY ||
        oldDelegate.geometry.goalMl != geometry.goalMl ||
        oldDelegate.geometry.dropWidth != geometry.dropWidth ||
        oldDelegate.isGoal != isGoal ||
        oldDelegate.isLow != isLow ||
        oldDelegate.isNight != isNight;
  }
}

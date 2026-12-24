import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/app_button.dart';
import '../../../shared/widgets/ui/app_level_bar.dart';
import '../../../shared/widgets/ui/app_surface.dart';

/// Level-up celebration overlay shown when the user reaches a higher level.
///
/// Respects [AppMotion.reduceMotion]: when reduced motion is active, all
/// repeating animations, confetti drops, and timed entrances are disabled and
/// the final state is shown immediately with zero active animation tickers.
class LevelUpOverlay extends StatefulWidget {
  final int fromLevel;
  final int toLevel;
  final int currentXp;
  final int xpForNextLevel;
  final int coinsAwarded;
  final String rankName;
  final VoidCallback onDone;

  const LevelUpOverlay({
    super.key,
    required this.fromLevel,
    required this.toLevel,
    required this.currentXp,
    required this.xpForNextLevel,
    required this.coinsAwarded,
    required this.rankName,
    required this.onDone,
  });

  @override
  State<LevelUpOverlay> createState() => _LevelUpOverlayState();
}

class _LevelUpOverlayState extends State<LevelUpOverlay>
    with TickerProviderStateMixin {
  AnimationController? _spin;
  AnimationController? _ripple;
  AnimationController? _confetti;
  bool _reduceMotion = false;
  bool _controllersInitialized = false;

  late final List<_Drop> _drops;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random(42);
    const palette = [
      AppColors.cyanLight,
      AppColors.cyan,
      AppColors.purpleLight,
      AppColors.streakOrange,
    ];
    _drops = List.generate(18, (i) {
      return _Drop(
        left: 0.06 + rnd.nextDouble() * 0.88,
        size: 7 + rnd.nextDouble() * 10,
        color: palette[i % palette.length],
        delay: 0.05 + rnd.nextDouble() * 0.4,
        drift: (rnd.nextDouble() - 0.5) * 80,
        rot: (rnd.nextDouble() - 0.5) * 2 * math.pi,
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = AppMotion.reduceMotion(context);
    _reduceMotion = reduce;

    if (reduce) {
      _stopAndDisposeControllers();
      return;
    }

    if (!_controllersInitialized) {
      _controllersInitialized = true;
      _spin = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 12),
      )..repeat();
      _ripple = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2600),
      )..repeat();
      _confetti = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3600),
      )..forward();
    }
  }

  void _stopAndDisposeControllers() {
    _spin?.stop();
    _spin?.dispose();
    _spin = null;
    _ripple?.stop();
    _ripple?.dispose();
    _ripple = null;
    _confetti?.stop();
    _confetti?.dispose();
    _confetti = null;
    _controllersInitialized = false;
  }

  @override
  void dispose() {
    _stopAndDisposeControllers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = _reduceMotion;

    return Material(
      color: AppColors.background.withValues(alpha: 0.96),
      child: SafeArea(
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (!reduce && _ripple != null) _rippleRings(_ripple!),
            if (!reduce && _confetti != null) ..._confettiDrops(_confetti!),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xl,
                  vertical: AppSpacing.lg,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _badge(reduce),
                      const SizedBox(height: AppSpacing.lg),
                      _headline(reduce),
                      const SizedBox(height: AppSpacing.lg),
                      AppSurface(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: AppLevelBar(
                          level: widget.toLevel,
                          currentXp: widget.currentXp,
                          nextLevelXp: widget.xpForNextLevel,
                        ),
                      ),
                      if (widget.coinsAwarded > 0) ...[
                        const SizedBox(height: AppSpacing.md),
                        _rewardChip(reduce),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      AppButton.primary(
                        label: 'Tuyệt vời!',
                        expand: true,
                        onPressed: widget.onDone,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rippleRings(AnimationController ripple) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: ripple,
        builder: (context, _) {
          return SizedBox(
            width: 140,
            height: 140,
            child: Stack(
              alignment: Alignment.center,
              children: [0.0, 0.33, 0.66].map((phase) {
                final t = (ripple.value + phase) % 1.0;
                final scale = 0.5 + t * 2.4;
                final opacity = (1.0 - t) * 0.45;
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.cyanLight.withValues(alpha: opacity),
                        width: 1.5,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _confettiDrops(AnimationController confetti) {
    final size = MediaQuery.of(context).size;
    return _drops.map((d) {
      return IgnorePointer(
        child: AnimatedBuilder(
          animation: confetti,
          builder: (context, _) {
            final raw = (confetti.value - d.delay) / (1 - d.delay);
            final t = raw.clamp(0.0, 1.0);
            if (t <= 0) return const SizedBox.shrink();
            final dy = size.height * 0.64 - t * 420;
            final dx = d.drift * t;
            final opacity = t < 0.12 ? t / 0.12 : (1.0 - t).clamp(0.0, 1.0);
            return Positioned(
              left: size.width * d.left + dx,
              top: dy,
              child: Opacity(
                opacity: opacity,
                child: Transform.rotate(
                  angle: math.pi + d.rot * t,
                  child: Container(
                    width: d.size,
                    height: d.size * 1.25,
                    decoration: BoxDecoration(
                      color: d.color,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.elliptical(20, 26),
                        bottom: Radius.elliptical(20, 14),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    }).toList();
  }

  Widget _badge(bool reduce) {
    final badgeCore = SizedBox(
      width: 156,
      height: 156,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!reduce && _spin != null)
            RotationTransition(
              turns: _spin!,
              child: Container(
                width: 154,
                height: 154,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.cyan.withValues(alpha: 0.45),
                    width: 2,
                  ),
                ),
              ),
            ),
          ClipPath(
            clipper: _HexClipper(),
            child: Container(
              width: 132,
              height: 144,
              color: AppColors.surfaceLight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Cấp',
                    style: AppTextStyles.labelLarge.copyWith(
                      color: AppColors.cyanLight,
                    ),
                  ),
                  Text(
                    '${widget.toLevel}',
                    style: AppTextStyles.waterAmount.copyWith(
                      fontSize: 52,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (reduce) return badgeCore;
    return badgeCore.animate().scale(
          begin: const Offset(0.75, 0.75),
          end: const Offset(1, 1),
          duration: 360.ms,
          curve: Curves.easeOutBack,
        );
  }

  Widget _headline(bool reduce) {
    final content = Column(
      children: [
        Text(
          'Chúc mừng lên cấp ${widget.toLevel}!',
          textAlign: TextAlign.center,
          style: AppTextStyles.headlineLarge,
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xs,
          runSpacing: 4,
          children: [
            Text(
              'Cấp ${widget.fromLevel}',
              style: AppTextStyles.bodyMedium.copyWith(
                decoration: TextDecoration.lineThrough,
              ),
            ),
            const Icon(
              Icons.arrow_forward_rounded,
              color: AppColors.cyanLight,
              size: 16,
            ),
            Text(
              widget.rankName,
              style: AppTextStyles.titleMedium.copyWith(
                color: AppColors.purpleLight,
              ),
            ),
          ],
        ),
      ],
    );

    if (reduce) return content;
    return content.animate().fadeIn(duration: 280.ms);
  }

  Widget _rewardChip(bool reduce) {
    final chip = AppSurface(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      borderColor: AppColors.cyan.withValues(alpha: 0.4),
      child: Row(
        children: [
          const Icon(
            Icons.monetization_on_rounded,
            color: AppColors.streakOrange,
            size: 22,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Thưởng lên cấp: +${widget.coinsAwarded} xu',
              style: AppTextStyles.titleMedium.copyWith(
                fontFeatures: AppTextStyles.tabularFigures,
              ),
            ),
          ),
          const Icon(
            Icons.check_circle_rounded,
            color: AppColors.cyan,
            size: 20,
          ),
        ],
      ),
    );

    if (reduce) return chip;
    return chip.animate().fadeIn(delay: 160.ms, duration: 240.ms);
  }
}

class _Drop {
  final double left;
  final double size;
  final Color color;
  final double delay;
  final double drift;
  final double rot;

  const _Drop({
    required this.left,
    required this.size,
    required this.color,
    required this.delay,
    required this.drift,
    required this.rot,
  });
}

class _HexClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(w * 0.5, 0)
      ..lineTo(w, h * 0.25)
      ..lineTo(w, h * 0.75)
      ..lineTo(w * 0.5, h)
      ..lineTo(0, h * 0.75)
      ..lineTo(0, h * 0.25)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Inserts [LevelUpOverlay] into the root overlay (above modal routes) and
/// removes it when dismissed. One at a time.
class LevelUpOverlayHost {
  static OverlayEntry? _entry;

  static void show(
    BuildContext context, {
    required int fromLevel,
    required int toLevel,
    required int currentXp,
    required int xpForNextLevel,
    required int coinsAwarded,
    required String rankName,
    VoidCallback? onClosed,
  }) {
    hide();
    final overlay = Overlay.of(context, rootOverlay: true);
    _entry = OverlayEntry(
      builder: (_) => LevelUpOverlay(
        fromLevel: fromLevel,
        toLevel: toLevel,
        currentXp: currentXp,
        xpForNextLevel: xpForNextLevel,
        coinsAwarded: coinsAwarded,
        rankName: rankName,
        onDone: () {
          hide();
          onClosed?.call();
        },
      ),
    );
    overlay.insert(_entry!);
  }

  static void hide() {
    _entry?.remove();
    _entry = null;
  }
}

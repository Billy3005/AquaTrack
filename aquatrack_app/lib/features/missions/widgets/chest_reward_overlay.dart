import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/ui/ui.dart';

// Named illustration palette for the wooden reward chest artwork.
const Color _kChestWoodLight = Color(0xFFF59E0B);
const Color _kChestWoodMid = Color(0xFFB45309);
const Color _kChestWoodDark = Color(0xFF78350F);
const Color _kChestTrim = Color(0xFFFCD34D);
const Color _kChestLockInk = Color(0xFF92400E);
const Color _kCoinHighlight = Color(0xFFFDE68A);

/// Full-screen treasure-chest reward overlay shown when the weekly chest
/// (`weekly_bonus`) is claimed.
///
/// Respects [AppMotion.reduceMotion]: when reduced motion is active, shows the
/// open chest and coin reward immediately with no looping rays or burst.
Future<void> showChestReward(BuildContext context, {required int coins}) {
  final reduce = AppMotion.reduceMotion(context);
  return showGeneralDialog(
    context: context,
    barrierDismissible: reduce,
    barrierColor: AppColors.overlay,
    barrierLabel: 'Rương thưởng tuần',
    transitionDuration: reduce ? Duration.zero : AppMotion.standard,
    pageBuilder: (_, __, ___) => _ChestRewardDialog(coins: coins),
    transitionBuilder: (_, anim, __, child) =>
        FadeTransition(opacity: anim, child: child),
  );
}

class _CoinParticle {
  final double angle;
  final double distance;
  final double size;
  final double spin;
  final double delay;
  final Color color;

  const _CoinParticle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.spin,
    required this.delay,
    required this.color,
  });
}

class _ChestRewardDialog extends StatefulWidget {
  final int coins;
  const _ChestRewardDialog({required this.coins});

  @override
  State<_ChestRewardDialog> createState() => _ChestRewardDialogState();
}

class _ChestRewardDialogState extends State<_ChestRewardDialog>
    with TickerProviderStateMixin {
  AnimationController? _mainController;
  AnimationController? _raysController;
  late final List<_CoinParticle> _coins;
  bool _poppedHaptic = false;
  bool _initialized = false;

  static const _chestIn = Interval(0.04, 0.30, curve: Curves.easeOutBack);
  static const _shake = Interval(0.30, 0.46);
  static const _lid = Interval(0.46, 0.66, curve: Curves.easeOutCubic);
  static const _flash = Interval(0.46, 0.64, curve: Curves.easeOut);
  static const _burst = Interval(0.50, 1.0, curve: Curves.easeOut);
  static const _glow = Interval(0.50, 0.78, curve: Curves.easeOutBack);
  static const _card = Interval(0.66, 0.92, curve: Curves.easeOutBack);
  static const _count = Interval(0.66, 0.96, curve: Curves.easeOut);

  @override
  void initState() {
    super.initState();
    final rnd = math.Random(42);
    const palette = [
      _kChestTrim,
      AppColors.warning,
      _kChestWoodLight,
      _kCoinHighlight,
    ];
    _coins = List.generate(16, (_) {
      final a = (-160 + rnd.nextDouble() * 140) * math.pi / 180;
      return _CoinParticle(
        angle: a,
        distance: 90 + rnd.nextDouble() * 120,
        size: 12 + rnd.nextDouble() * 10,
        spin: 1 + rnd.nextDouble() * 2.5,
        delay: rnd.nextDouble() * 0.25,
        color: palette[rnd.nextInt(palette.length)],
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = AppMotion.reduceMotion(context);
    if (reduce) {
      _raysController?.stop();
      _raysController?.dispose();
      _raysController = null;
      _mainController?.stop();
      _mainController?.dispose();
      _mainController = null;
      _initialized = true;
      return;
    }

    if (_initialized) return;
    _initialized = true;

    _raysController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();

    _mainController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2100),
    )..addListener(_onTick);

    HapticFeedback.lightImpact();
    _mainController!.forward();
  }

  void _onTick() {
    final c = _mainController;
    if (c == null) return;
    if (!_poppedHaptic && c.value >= 0.50) {
      _poppedHaptic = true;
      HapticFeedback.heavyImpact();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _mainController?.dispose();
    _raysController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = AppMotion.reduceMotion(context);
    final t = reduce ? 1.0 : (_mainController?.value ?? 1.0);
    final chestIn = reduce ? 1.0 : _chestIn.transform(t);
    final shake = reduce ? 0.0 : _shake.transform(t);
    final lid = reduce ? 1.0 : _lid.transform(t);
    final flash = reduce ? 0.0 : _flash.transform(t);
    final burst = reduce ? 0.0 : _burst.transform(t);
    final glow = reduce ? 1.0 : _glow.transform(t);
    final card = reduce ? 1.0 : _card.transform(t);
    final count = reduce ? 1.0 : _count.transform(t);

    final wiggle = math.sin(shake * math.pi * 6) * (1 - shake) * 0.05;
    final coinValue = (widget.coins * count).round();
    final finished = reduce || t >= 0.96;

    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: finished ? () => Navigator.of(context).maybePop() : null,
        behavior: HitTestBehavior.opaque,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 220,
                    height: 200,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (!reduce && glow > 0 && _raysController != null)
                          AnimatedBuilder(
                            animation: _raysController!,
                            builder: (_, __) => Transform.rotate(
                              angle: _raysController!.value * 2 * math.pi,
                              child: Transform.scale(
                                scale: 0.4 + glow * 1.0,
                                child: Opacity(
                                  opacity: (glow * (1.0 - 0.35 * burst))
                                      .clamp(0.0, 1.0),
                                  child: CustomPaint(
                                    size: const Size(220, 220),
                                    painter: _RaysPainter(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (!reduce)
                          ..._coins.map((coin) => _buildCoin(coin, burst)),
                        Transform.scale(
                          scale: (0.2 + chestIn * 0.8).clamp(0.0, 1.0),
                          child: Transform.rotate(
                            angle: wiggle,
                            child: _buildChest(lid, flash),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (card > 0)
                    Opacity(
                      opacity: card.clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, (1 - card) * 16),
                        child: _buildRewardCard(coinValue, finished),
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

  Widget _buildCoin(_CoinParticle coin, double burst) {
    final p = ((burst - coin.delay) / (1 - coin.delay)).clamp(0.0, 1.0);
    if (p <= 0) return const SizedBox.shrink();
    final out = Curves.easeOutCubic.transform(p);
    final dx = math.cos(coin.angle) * coin.distance * out;
    final dy = math.sin(coin.angle) * coin.distance * out + 180 * p * p;
    final opacity = (1.0 - math.pow(p, 2.2)).toDouble().clamp(0.0, 1.0);

    return Transform.translate(
      offset: Offset(dx, dy - 8),
      child: Opacity(
        opacity: opacity,
        child: Transform.rotate(
          angle: coin.spin * 2 * math.pi * p,
          child: Container(
            width: coin.size,
            height: coin.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: coin.color,
              border: Border.all(color: _kChestWoodDark, width: 1),
            ),
            child: Icon(
              Icons.monetization_on_rounded,
              size: coin.size * 0.62,
              color: _kChestWoodDark,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChest(double lid, double flash) {
    return SizedBox(
      width: 120,
      height: 104,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          if (flash > 0)
            Positioned(
              bottom: 34,
              child: Opacity(
                opacity: (flash * (1 - 0.4 * lid)).clamp(0.0, 1.0),
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _kCoinHighlight.withValues(alpha: 0.45),
                  ),
                ),
              ),
            ),
          Container(
            width: 120,
            height: 64,
            decoration: BoxDecoration(
              color: _kChestWoodMid,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(14),
                bottomRight: Radius.circular(14),
              ),
              border: Border.all(color: _kChestTrim, width: 2),
            ),
            child: Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: _kChestTrim,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: _kChestLockInk),
                  ),
                  child: const Icon(
                    Icons.circle,
                    size: 7,
                    color: _kChestLockInk,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 56,
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0014)
                ..rotateX(lid * 2.1),
              child: Container(
                width: 120,
                height: 40,
                decoration: BoxDecoration(
                  color: _kChestWoodLight,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                  ),
                  border: Border.all(color: _kChestTrim, width: 2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRewardCard(int coinValue, bool finished) {
    final formatted = coinValue.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]}.',
        );

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Rương thưởng tuần',
            style: AppTextStyles.titleMedium.copyWith(
              color: AppColors.warning,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.xs,
            children: [
              const Icon(
                Icons.monetization_on_rounded,
                size: 28,
                color: AppColors.warning,
              ),
              Text(
                '+$formatted xu',
                style: AppTextStyles.displayMedium.copyWith(
                  color: AppColors.textPrimary,
                  fontFeatures: AppTextStyles.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          IgnorePointer(
            ignoring: !finished,
            child: Opacity(
              opacity: finished ? 1.0 : 0.0,
              child: AppButton.primary(
                label: 'Đóng',
                expand: true,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RaysPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    const count = 12;
    final paint = Paint()
      ..style = PaintingStyle.fill
      ..color = AppColors.warning.withValues(alpha: 0.2);

    for (var i = 0; i < count; i++) {
      final a = (i / count) * 2 * math.pi;
      const half = 0.14;
      final p1 =
          center + Offset(math.cos(a - half), math.sin(a - half)) * radius;
      final p2 =
          center + Offset(math.cos(a + half), math.sin(a + half)) * radius;
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

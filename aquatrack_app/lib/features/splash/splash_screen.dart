import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/app_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/logger.dart';
import '../../shared/widgets/brand/wafubi_mark.dart';
import '../../shared/widgets/brand/water_backdrop.dart';
import '../../shared/widgets/ui/ui.dart';

/// Shown while services start and the saved session is checked. Stays only as
/// long as the water takes to rise.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rise = AnimationController(
    vsync: this,
    duration: AppMotion.waterRise,
  );
  bool _started = false;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AppMotion.reduceMotion(context) ? _rise.value = 1 : _rise.forward();
    _start();
  }

  @override
  void dispose() {
    _rise.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_failed) setState(() => _failed = false);
    try {
      final minimum = Future<void>.delayed(AppMotion.waterRise);
      if (!AppService().isInitialized) await AppService().initialize();
      final signedIn = await AppService().isUserAuthenticated();
      await minimum;
      if (mounted) context.go(signedIn ? '/' : '/login');
    } catch (e) {
      AppLogger.error('Splash', 'App startup failed', e);
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _rise, curve: AppMotion.waterCurve);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: LayoutBuilder(
        builder: (context, constraints) => AnimatedBuilder(
          animation: curve,
          builder: (context, child) => CustomPaint(
            painter: WaterBackdropPainter(
              surfaceY: constraints.maxHeight * (1 - 0.5 * curve.value),
            ),
            child: child,
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: AppSpacing.screenPadding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const WafubiMark(size: 128),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Wafubi',
                      style: AppTextStyles.displayLarge,
                      semanticsLabel:
                          _failed ? 'Wafubi' : 'Wafubi, đang khởi động',
                    ),
                    if (_failed) ...[
                      const SizedBox(height: AppSpacing.xl),
                      AppErrorState(
                        title: 'Chưa mở được ứng dụng',
                        message: 'Dữ liệu trên máy chưa đọc được. Thử lại, '
                            'hoặc đóng hẳn ứng dụng rồi mở lại.',
                        onRetry: _start,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

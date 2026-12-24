import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/logger.dart';
import '../../shared/widgets/ui/ui.dart';
import 'walkthrough_targets.dart';

/// One spotlight stop: a widget to cut out of the scrim, plus what to say
/// about it.
@immutable
class WalkthroughStep {
  final GlobalKey targetKey;
  final String title;
  final String body;

  /// Corner radius of the cut-out. Circular targets (the FAB) pass a big
  /// number and get clamped to a true circle.
  final double radius;

  const WalkthroughStep({
    required this.targetKey,
    required this.title,
    required this.body,
    this.radius = 14,
  });
}

/// First-run walkthrough over the real UI (ADR-style note: coach marks, not a
/// separate carousel, so what the user is told is anchored to what they will
/// actually tap).
///
/// Shown once per install, right after the nav shell first mounts on the home
/// route. The "seen" flag is versioned — bump [seenKey] to re-show it to
/// existing users after the tour materially changes.
class WalkthroughHost {
  const WalkthroughHost._();

  static const String _tag = 'Walkthrough';
  static const String seenKey = 'walkthrough_seen_v1';

  /// Guards against a second insert while one is already on screen (a rebuild
  /// of the shell must not stack two overlays).
  static bool _showing = false;

  /// How long to wait for Home to finish loading before giving up until the
  /// next launch.
  static const int _maxChecks = 40;
  static const Duration _checkEvery = Duration(milliseconds: 200);

  /// Not `const`: [WalkthroughTargets] holds GlobalKeys, which never are.
  static final List<WalkthroughStep> defaultSteps = [
    WalkthroughStep(
      targetKey: WalkthroughTargets.quickLog,
      title: 'Uống xong thì ghi lại',
      body: 'Bấm "Ghi 250 ml" sau mỗi cốc. Mực nước sẽ dâng dần tới mục tiêu '
          'của bạn.',
      radius: 999,
    ),
    WalkthroughStep(
      targetKey: WalkthroughTargets.smartScan,
      title: 'Chụp thay vì nhập',
      body: 'Chụp ly nước, app ước lượng dung tích để bạn kiểm tra rồi lưu.',
      radius: 999,
    ),
    WalkthroughStep(
      targetKey: WalkthroughTargets.coach,
      title: 'Hỏi Coach',
      body: 'Hỏi về thói quen uống nước. Coach trả lời dựa trên nhật ký của '
          'bạn.',
    ),
    WalkthroughStep(
      targetKey: WalkthroughTargets.missions,
      title: 'Làm nhiệm vụ',
      body:
          'Xong nhiệm vụ mỗi ngày để nhận XP và xu, lên cấp và mở ảnh đại diện.',
    ),
    WalkthroughStep(
      targetKey: WalkthroughTargets.friends,
      title: 'Uống cùng bạn bè',
      body: 'Kết bạn, xem bảng xếp hạng tuần, gửi quà và thách đấu nhau.',
    ),
    WalkthroughStep(
      targetKey: WalkthroughTargets.more,
      title: 'Xem thêm',
      body: 'Thống kê, Cấp độ và Nước trong cơ thể nằm trong nút "Thêm".',
    ),
  ];

  /// Show the tour unless this install has already seen it.
  ///
  /// Never throws: a storage failure must not block the user from reaching the
  /// home screen, so it is logged and treated as "already seen".
  static Future<void> maybeShow(
    BuildContext context,
    WidgetRef ref, {
    List<WalkthroughStep>? steps,
    bool Function()? isWanted,
  }) async {
    if (_showing) return;

    final storage = ref.read(storageServiceProvider);
    bool alreadySeen = true;
    try {
      alreadySeen = (await storage.getBool(seenKey)) ?? false;
    } catch (e) {
      AppLogger.error(_tag, 'Could not read $seenKey, skipping walkthrough', e);
      return;
    }
    if (alreadySeen) return;

    // Home shows a skeleton first. Starting then would silently drop the
    // steps that point at Home's own buttons.
    for (var check = 0;; check++) {
      if (!context.mounted || !(isWanted?.call() ?? true)) return;
      final ready = (steps ?? defaultSteps)
          .every((step) => _rectOfTarget(step.targetKey) != null);
      if (ready) break;
      if (check >= _maxChecks) return;
      await Future<void>.delayed(_checkEvery);
    }
    if (_showing || !context.mounted) return;

    show(
      context,
      steps: steps,
      onFinished: () async {
        try {
          await storage.setBool(seenKey, true);
        } catch (e) {
          // Worst case the tour shows again next launch — better than crashing.
          AppLogger.error(_tag, 'Could not persist $seenKey', e);
        }
      },
    );
  }

  /// Force the tour on, ignoring the seen flag. Public so a "Xem lại hướng
  /// dẫn" entry in Profile can replay it later; for now only tests call it.
  static void show(
    BuildContext context, {
    List<WalkthroughStep>? steps,
    VoidCallback? onFinished,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      AppLogger.error(_tag, 'No root Overlay available, skipping walkthrough');
      return;
    }

    _showing = true;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _WalkthroughView(
        steps: steps ?? defaultSteps,
        onClose: () {
          if (!_showing) return;
          _showing = false;
          entry.remove();
          onFinished?.call();
        },
      ),
    );
    overlay.insert(entry);
  }
}

/// Where a target is on screen, or null while it is not laid out.
Rect? _rectOfTarget(GlobalKey key) {
  final box = key.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

class _WalkthroughView extends StatefulWidget {
  final List<WalkthroughStep> steps;
  final VoidCallback onClose;

  const _WalkthroughView({required this.steps, required this.onClose});

  @override
  State<_WalkthroughView> createState() => _WalkthroughViewState();
}

class _WalkthroughViewState extends State<_WalkthroughView> {
  /// Steps whose target actually rendered. A tab hidden behind a sheet, or a
  /// FAB on a screen we are not on, would otherwise spotlight empty space.
  List<WalkthroughStep> _steps = const [];
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // Targets only have a RenderBox after the frame that mounted them.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final laidOut = widget.steps
          .where((s) => _rectOfTarget(s.targetKey) != null)
          .toList();
      if (laidOut.isEmpty) {
        widget.onClose();
        return;
      }
      setState(() => _steps = laidOut);
    });
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_index >= _steps.length - 1) {
      widget.onClose();
      return;
    }
    setState(() => _index++);
  }

  void _skip() {
    HapticFeedback.lightImpact();
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    // Nothing measured yet — paint nothing rather than a bare scrim flash.
    if (_steps.isEmpty) return const SizedBox.shrink();

    final step = _steps[_index];
    final screen = MediaQuery.sizeOf(context);
    final target = _rectOfTarget(step.targetKey);
    // A target can disappear mid-tour (orientation change); fall back to a
    // centred card with no cut-out instead of crashing.
    // Kept inside the screen so the outline of an edge tab is not cut off.
    final hole = target
        ?.inflate(4)
        .intersect((Offset.zero & screen).deflate(AppSpacing.xxs));
    final isLast = _index == _steps.length - 1;

    // The app behind the scrim cannot be tapped, so hide it from screen
    // readers as well.
    return BlockSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: Semantics(
          container: true,
          label: 'Hướng dẫn sử dụng, bước ${_index + 1} trên ${_steps.length}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _next,
            child: Stack(
              children: [
                Positioned.fill(
                  child: TweenAnimationBuilder<Rect?>(
                    duration: AppMotion.resolve(context, AppMotion.standard),
                    curve: Curves.easeOutCubic,
                    tween: RectTween(begin: hole, end: hole),
                    builder: (context, animated, _) => CustomPaint(
                      painter: _SpotlightPainter(
                        hole: animated ?? hole,
                        radius: step.radius,
                      ),
                    ),
                  ),
                ),
                _buildCard(screen, hole, isLast),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(Size screen, Rect? hole, bool isLast) {
    final insets = MediaQuery.paddingOf(context);
    // Put the card on the roomier side of the cut-out. The nav bar and the
    // scan button both sit low, so in practice this resolves to "above".
    final below = hole != null && hole.center.dy < screen.height / 2;

    return Positioned(
      left: AppSpacing.md,
      right: AppSpacing.md,
      top: below ? hole.bottom + AppSpacing.md : insets.top + AppSpacing.md,
      bottom: below || hole == null
          ? insets.bottom + AppSpacing.md
          : screen.height - hole.top + AppSpacing.md,
      child: Align(
        alignment: hole == null
            ? Alignment.center
            : below
                ? Alignment.topCenter
                : Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: _StepCard(
            title: _steps[_index].title,
            body: _steps[_index].body,
            index: _index,
            total: _steps.length,
            isLast: isLast,
            onNext: _next,
            onSkip: _skip,
          ),
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final String title;
  final String body;
  final int index;
  final int total;
  final bool isLast;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  const _StepCard({
    required this.title,
    required this.body,
    required this.index,
    required this.total,
    required this.isLast,
    required this.onNext,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      raised: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Scrolls instead of overflowing at very large text sizes.
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTextStyles.titleLarge),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    body,
                    style: AppTextStyles.bodyLarge.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              ExcludeSemantics(
                child: Text(
                  '${index + 1}/$total',
                  style: AppTextStyles.bodyMedium,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: AppSpacing.xs,
                  children: [
                    if (!isLast)
                      AppButton.text(label: 'Bỏ qua', onPressed: onSkip),
                    AppButton.primary(
                      label: isLast ? 'Xong' : 'Tiếp',
                      onPressed: onNext,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dims the whole screen except a rounded cut-out over the current target.
class _SpotlightPainter extends CustomPainter {
  final Rect? hole;
  final double radius;

  const _SpotlightPainter({required this.hole, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final scrim = Paint()..color = AppColors.background.withValues(alpha: 0.9);
    final full = Path()..addRect(Offset.zero & size);

    if (hole == null) {
      canvas.drawPath(full, scrim);
      return;
    }

    // Clamp so a "999" radius becomes a true circle rather than an assert.
    final r = Radius.circular(
      math.min(radius, math.min(hole!.width, hole!.height) / 2),
    );
    final cutout = RRect.fromRectAndRadius(hole!, r);

    canvas.drawPath(
      Path.combine(PathOperation.difference, full, Path()..addRRect(cutout)),
      scrim,
    );
    canvas.drawRRect(
      cutout,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.cyan.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.hole != hole || old.radius != radius;
}

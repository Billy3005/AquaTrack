import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../onboarding/walkthrough_targets.dart';

/// Quick-log controls positioned directly in thumb reach below the waterline.
///
/// Offers one-tap 250 ml primary action ("Ghi 250 ml") alongside the one-tap
/// Smart Scan camera button, plus 100 ml, 500 ml, and "Khác".
///
/// Keeps all three secondary chips in one balanced row on standard and compact
/// phones (including 320x568 at text scale 1.3), and uses a balanced 2-column
/// layout at very large text scales (2.0x) so "Khác" is never orphaned alone.
class QuickLogBar extends StatelessWidget {
  final int activeAmount;
  final ValueChanged<int> onQuickLog;
  final VoidCallback onCustomTap;
  final VoidCallback onSmartScanTap;

  const QuickLogBar({
    super.key,
    required this.activeAmount,
    required this.onQuickLog,
    required this.onCustomTap,
    required this.onSmartScanTap,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        // Keep all three secondary chips in one even row on 360+ phones at
        // normal scale; use a balanced 2-column grid on tight 320 dp / large
        // text screens so no chip wraps mid-word or sits orphaned alone.
        final useTwoColumnGrid =
            constraints.maxWidth / textScale < 245 || textScale >= 1.6;

        if (useTwoColumnGrid) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppButton.primary(
                key: WalkthroughTargets.quickLog,
                label: 'Ghi 250 ml',
                icon: Icons.water_drop_rounded,
                expand: true,
                onPressed: () => onQuickLog(250),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: AppPillChoice(
                      label: '100 ml',
                      selected: activeAmount == 100,
                      semanticLabel: 'Ghi 100 ml',
                      onTap: () => onQuickLog(100),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: AppPillChoice(
                      label: '500 ml',
                      selected: activeAmount == 500,
                      semanticLabel: 'Ghi 500 ml',
                      onTap: () => onQuickLog(500),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: AppPillChoice(
                      label: 'Khác',
                      icon: Icons.add_rounded,
                      semanticLabel: 'Ghi loại đồ uống hoặc lượng nước khác',
                      onTap: onCustomTap,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Tooltip(
                      message: 'Quét ly nước',
                      child: AppPillChoice(
                        key: WalkthroughTargets.smartScan,
                        label: 'Quét',
                        icon: Icons.camera_alt_outlined,
                        semanticLabel: 'Quét ly nước bằng camera',
                        onTap: onSmartScanTap,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Primary 1-tap action + 1-tap Smart Scan circle right beside it
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: AppButton.primary(
                    key: WalkthroughTargets.quickLog,
                    label: 'Ghi 250 ml',
                    icon: Icons.water_drop_rounded,
                    expand: true,
                    onPressed: () => onQuickLog(250),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                _SmartScanButton(onTap: onSmartScanTap),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),

            // Secondary quick amounts: always one even row of 3 equal pills
            Row(
              children: [
                Expanded(
                  child: AppPillChoice(
                    label: '100 ml',
                    selected: activeAmount == 100,
                    semanticLabel: 'Ghi 100 ml',
                    onTap: () => onQuickLog(100),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: AppPillChoice(
                    label: '500 ml',
                    selected: activeAmount == 500,
                    semanticLabel: 'Ghi 500 ml',
                    onTap: () => onQuickLog(500),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: AppPillChoice(
                    label: 'Khác',
                    icon: Icons.add_rounded,
                    semanticLabel: 'Ghi loại đồ uống hoặc lượng nước khác',
                    onTap: onCustomTap,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SmartScanButton extends StatefulWidget {
  final VoidCallback onTap;

  const _SmartScanButton({required this.onTap});

  @override
  State<_SmartScanButton> createState() => _SmartScanButtonState();
}

class _SmartScanButtonState extends State<_SmartScanButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: 'Quét ly nước bằng camera',
      child: Tooltip(
        message: 'Quét ly nước',
        child: Material(
          key: WalkthroughTargets.smartScan,
          color: AppColors.surfaceLight,
          shape: CircleBorder(
            side: BorderSide(
              color: _focused ? AppColors.cyanLight : AppColors.cyan,
              width: _focused ? 2 : 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            customBorder: const CircleBorder(),
            child: const SizedBox(
              width: 50,
              height: 50,
              child: Icon(
                Icons.camera_alt_outlined,
                size: 22,
                color: AppColors.cyanLight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

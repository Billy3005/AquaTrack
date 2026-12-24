import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Bottom controls on the live Smart Scan camera view: close, shutter, and
/// direct fallback to manual entry ("Nhập tay"). All targets >= 48 dp.
class ScanControls extends StatelessWidget {
  final bool isScanning;
  final VoidCallback onCapture;
  final VoidCallback onClose;
  final VoidCallback onManualEntry;

  const ScanControls({
    super.key,
    required this.isScanning,
    required this.onCapture,
    required this.onClose,
    required this.onManualEntry,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        color: Colors.black.withValues(alpha: 0.65),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Equal sides keep the shutter in the middle of the screen.
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      container: true,
                      button: true,
                      label: 'Đóng máy ảnh',
                      child: Material(
                        color: AppColors.surface,
                        shape: const CircleBorder(
                          side: BorderSide(color: AppColors.borderColor),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onClose,
                          customBorder: const CircleBorder(),
                          child: const SizedBox(
                            width: AppSpacing.minTouchTarget,
                            height: AppSpacing.minTouchTarget,
                            child: Icon(
                              Icons.close_rounded,
                              color: AppColors.textPrimary,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  container: true,
                  button: true,
                  enabled: !isScanning,
                  label: isScanning ? 'Đang phân tích ảnh' : 'Chụp ảnh đồ uống',
                  child: Material(
                    color: isScanning ? AppColors.surfaceLight : AppColors.cyan,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: isScanning ? null : onCapture,
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: 68,
                        height: 68,
                        child: isScanning
                            ? const Center(
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      AppColors.cyanLight,
                                    ),
                                  ),
                                ),
                              )
                            : const Icon(
                                Icons.camera_alt_rounded,
                                color: AppColors.onCyan,
                                size: 30,
                              ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Semantics(
                      container: true,
                      button: true,
                      label: 'Nhập tay lượng nước',
                      child: Material(
                        color: AppColors.surface,
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadius.pill,
                          side: BorderSide(color: AppColors.borderColor),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: isScanning ? null : onManualEntry,
                          borderRadius: AppRadius.pill,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: AppSpacing.minTouchTarget,
                              minHeight: AppSpacing.minTouchTarget,
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                              ),
                              child: ExcludeSemantics(
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    'Nhập tay',
                                    style: AppTextStyles.labelLarge,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

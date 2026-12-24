import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/vision_result.dart';
import '../../../core/network/api_client.dart';
import '../../../core/repositories/vision_repository.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/utils/friendly_error.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../home/providers/home_provider.dart';
import '../../home/widgets/home_formatters.dart';
import '../scan_camera.dart';
import '../widgets/scan_controls.dart';
import '../widgets/scan_overlay.dart';
import '../widgets/scan_result_sheet.dart';

/// Smart Scan screen ("Mực nước"): point, shoot, check, save.
///
/// Lifecycle safety:
/// - Leaving the front clears `_cameraSession` before disposing it, so the tree
///   never draws a disposed preview.
/// - Only one camera is opened at a time, and one that finishes opening while
///   the app is not in front is let go and opened again on return.
class SmartScanScreen extends ConsumerStatefulWidget {
  final ScanCameraClient? cameraClient;
  final VisionRepository? visionRepository;
  final Future<bool> Function()? openAppSettings;
  final VoidCallback? onOpenManualLog;

  /// Optional initial overrides for deterministic state & screenshot tests.
  final ScanCameraStatus? initialCameraStatus;
  final VisionResult? initialResult;
  final String? initialScanFailureMessage;
  final bool initialDailyLimitReached;

  const SmartScanScreen({
    super.key,
    this.cameraClient,
    this.visionRepository,
    this.openAppSettings,
    this.onOpenManualLog,
    this.initialCameraStatus,
    this.initialResult,
    this.initialScanFailureMessage,
    this.initialDailyLimitReached = false,
  });

  @override
  ConsumerState<SmartScanScreen> createState() => _SmartScanScreenState();
}

class _SmartScanScreenState extends ConsumerState<SmartScanScreen>
    with WidgetsBindingObserver {
  late final ScanCameraClient _cameraClient;
  late final VisionRepository _visionRepository;

  ScanCameraSession? _cameraSession;
  ScanCameraStatus _cameraStatus = ScanCameraStatus.loading;
  bool _isInitializingCamera = false;
  Future<void>? _releasing;

  /// Whether the app is in front. The system's permission dialog also takes it
  /// out of front for a moment, while the camera is still being opened.
  bool _inForeground = true;
  bool _openedSettings = false;

  bool _isScanning = false;
  bool _isLogging = false;
  VisionResult? _result;
  String? _scanFailureMessage;
  bool _dailyLimitReached = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cameraClient = widget.cameraClient ?? const DefaultScanCameraClient();
    _visionRepository = widget.visionRepository ?? VisionRepository();
    _result = widget.initialResult;
    _scanFailureMessage = widget.initialScanFailureMessage;
    _dailyLimitReached = widget.initialDailyLimitReached;

    if (widget.initialCameraStatus != null) {
      _cameraStatus = widget.initialCameraStatus!;
    } else if (_result != null ||
        _scanFailureMessage != null ||
        _dailyLimitReached) {
      _cameraStatus = ScanCameraStatus.ready;
    } else {
      _initializeCamera();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _inForeground = false;
      _releaseCamera();
    } else if (state == AppLifecycleState.resumed) {
      _inForeground = true;
      _resumeCamera();
    }
  }

  void _resumeCamera() {
    if (_cameraSession != null || _dailyLimitReached) return;
    // Asking on every return would bring the system dialog back in a loop, so
    // after a refusal only a visit to the settings is worth another try.
    if (_cameraStatus == ScanCameraStatus.permissionDenied &&
        !_openedSettings) {
      return;
    }
    _openedSettings = false;
    _initializeCamera();
  }

  void _releaseCamera() {
    final session = _cameraSession;
    if (session == null) return;
    setState(() {
      _cameraSession = null;
      _cameraStatus = ScanCameraStatus.loading;
    });
    _releasing = session.dispose();
  }

  Future<void> _initializeCamera() async {
    if (_isInitializingCamera || _cameraSession != null) return;
    _isInitializingCamera = true;
    setState(() => _cameraStatus = ScanCameraStatus.loading);

    ScanCameraSession? session;
    var status = ScanCameraStatus.ready;
    try {
      await _releasing;
      session = await _cameraClient.openSession();
    } on CameraPermissionDeniedException {
      status = ScanCameraStatus.permissionDenied;
    } on CameraUnavailableException {
      status = ScanCameraStatus.unavailable;
    } catch (_) {
      status = ScanCameraStatus.error;
    }

    if (session != null && !(mounted && _inForeground)) {
      // Left the screen or the app meanwhile: never hold the camera unseen.
      await session.dispose();
      session = null;
      status = ScanCameraStatus.loading;
    }
    _isInitializingCamera = false;
    if (!mounted) return;
    setState(() {
      _cameraSession = session;
      _cameraStatus = status;
    });
    // The app came back to front while that camera was being let go.
    if (status == ScanCameraStatus.loading && _inForeground) {
      _initializeCamera();
    }
  }

  Future<void> _takePicture() async {
    final session = _cameraSession;
    if (session == null || session.isDisposed || _isScanning) return;

    setState(() {
      _isScanning = true;
      _scanFailureMessage = null;
    });

    try {
      HapticFeedback.mediumImpact();
      final imagePath = await session.takePicturePath();
      if (!mounted) return;
      await _processImagePath(imagePath);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scanFailureMessage =
            'Không chụp được ảnh lúc này. Bạn thử chụp lại hoặc nhập tay nhé.';
      });
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
  }

  Future<void> _processImagePath(String imagePath) async {
    try {
      final result = await _visionRepository.estimateVolume(imagePath);
      if (!mounted) return;

      // Zero confidence is how the server says it could not read the photo; the
      // amount that comes with it is only a placeholder.
      if (result.estimatedVolumeMl <= 0 || result.confidence <= 0) {
        setState(() {
          _result = null;
          _scanFailureMessage =
              'Chưa nhận ra ly nước trong ảnh. Bạn thử chụp lại gần hơn hoặc nhập tay nhé.';
        });
        return;
      }

      HapticFeedback.selectionClick();
      setState(() {
        _result = result;
        _scanFailureMessage = null;
        _dailyLimitReached = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isRateLimited) {
        final isDailyCap =
            e.retryAfterSeconds == null || e.retryAfterSeconds! >= 3600;
        setState(() {
          _result = null;
          _dailyLimitReached = isDailyCap;
          _scanFailureMessage = formatRateLimitMessage(e.retryAfterSeconds);
        });
        return;
      }
      setState(() {
        _result = null;
        _scanFailureMessage = friendlyErrorMessage(
          e,
          fallback:
              'Không phân tích được ảnh lúc này. Bạn thử chụp lại hoặc nhập tay nhé.',
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _result = null;
        _scanFailureMessage =
            'Không phân tích được ảnh lúc này. Bạn thử chụp lại hoặc nhập tay nhé.';
      });
    }
  }

  void _rescan() {
    setState(() {
      _result = null;
      _scanFailureMessage = null;
      _dailyLimitReached = false;
    });
  }

  void _openManualLog() {
    if (widget.onOpenManualLog != null) {
      widget.onOpenManualLog!();
      return;
    }
    context.pushReplacement('/log-drink');
  }

  Future<void> _openSettings() async {
    final opener = widget.openAppSettings ?? Geolocator.openAppSettings;
    _openedSettings = true;
    try {
      await opener();
    } catch (_) {
      if (mounted) {
        AppSnackBar.showError(
          context,
          'Không mở được cài đặt. Bạn hãy cấp quyền máy ảnh trong Cài đặt của máy.',
        );
      }
    }
  }

  Future<void> _logSelected(int ml, String liquidType) async {
    final result = _result;
    if (result == null || _isLogging) return;

    setState(() => _isLogging = true);
    HapticFeedback.mediumImpact();

    if (result.scanId != null) {
      final isCorrection = ml != result.estimatedVolumeMl;
      _visionRepository.submitValidation(
        scanId: result.scanId!,
        correctedVolumeMl: isCorrection ? ml : null,
      );
    }

    try {
      final outcome = await ref.read(homeNotifierProvider.notifier).logDrink(
            volumeMl: ml,
            liquidType: liquidType,
            source: 'smart_scan',
            awaitFirstAttempt: true,
          );

      if (!mounted) return;
      if (outcome.status == DrinkLogResultStatus.refused) {
        setState(() => _isLogging = false);
        AppSnackBar.showError(
          context,
          outcome.errorMessage ?? 'Không thể lưu lần uống này.',
        );
        return;
      }

      final formattedMl = HomeFormatters.formatMl(ml);
      if (outcome.status == DrinkLogResultStatus.confirmed) {
        final msg = outcome.xpEarned > 0
            ? 'Đã ghi $formattedMl ml. +${outcome.xpEarned} XP'
            : 'Đã ghi $formattedMl ml.';
        AppSnackBar.showSuccess(context, msg);
      } else {
        AppSnackBar.showInfo(
          context,
          'Đã lưu trên máy. Sẽ gửi khi có mạng.',
        );
      }
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _isLogging = false);
        AppSnackBar.showError(
          context,
          friendlyErrorMessage(
            e,
            fallback: 'Không thể lưu lần uống này. Thử lại nhé.',
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final session = _cameraSession;
    _cameraSession = null;
    session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_cameraStatus == ScanCameraStatus.permissionDenied) {
      return _buildCameraFallbackScaffold(
        icon: Icons.no_photography_outlined,
        title: 'Cần quyền máy ảnh để quét đồ uống',
        message:
            'Wafubi dùng máy ảnh để chụp ly nước và ước tính lượng nước giúp bạn. Bạn có thể mở cài đặt để cấp quyền hoặc nhập lượng nước bằng tay.',
        primaryLabel: 'Mở cài đặt',
        onPrimary: _openSettings,
        secondaryLabel: 'Nhập tay',
        onSecondary: _openManualLog,
      );
    }

    if (_cameraStatus == ScanCameraStatus.unavailable ||
        _cameraStatus == ScanCameraStatus.error) {
      return _buildCameraFallbackScaffold(
        icon: Icons.videocam_off_outlined,
        title: 'Không mở được máy ảnh',
        message:
            'Thiết bị hiện chưa dùng được máy ảnh. Bạn vẫn có thể ghi lượng nước nhanh bằng cách nhập tay.',
        primaryLabel: 'Nhập tay',
        onPrimary: _openManualLog,
        secondaryLabel: 'Thử lại',
        onSecondary: _initializeCamera,
      );
    }

    if (_dailyLimitReached) {
      return _buildCameraFallbackScaffold(
        icon: Icons.hourglass_bottom_rounded,
        title: 'Đã hết lượt quét hôm nay',
        message: _scanFailureMessage ??
            'Bạn đã dùng hết lượt hôm nay. Mai dùng tiếp nhé.',
        primaryLabel: 'Nhập tay',
        onPrimary: _openManualLog,
        secondaryLabel: 'Đóng',
        onSecondary: () => Navigator.of(context).maybePop(),
      );
    }

    final detected = _result != null;
    final hasFailureCard = _scanFailureMessage != null && !detected;
    final session = _cameraSession;
    final canDrawPreview = _cameraStatus == ScanCameraStatus.ready &&
        session != null &&
        !session.isDisposed;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // With an answer the picture moves up as one piece, so the glass stays
          // framed above the panel.
          AnimatedSlide(
            offset: Offset(0, detected ? -0.23 : 0),
            duration: AppMotion.reduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 260),
            curve: AppMotion.standardCurve,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (canDrawPreview)
                  session.buildPreview()
                else if (_cameraStatus == ScanCameraStatus.loading)
                  const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.cyan),
                    ),
                  )
                else
                  const ColoredBox(color: AppColors.background),
                if (_cameraStatus == ScanCameraStatus.ready && !hasFailureCard)
                  ScanOverlay(detectedConfidence: _result?.confidence),
              ],
            ),
          ),
          if (_cameraStatus == ScanCameraStatus.ready &&
              !detected &&
              !hasFailureCard)
            ScanControls(
              isScanning: _isScanning,
              onCapture: _takePicture,
              onClose: () => Navigator.of(context).maybePop(),
              onManualEntry: _openManualLog,
            ),
          if (detected ||
              hasFailureCard ||
              _cameraStatus == ScanCameraStatus.loading)
            SafeArea(
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: 'Đóng màn hình quét',
                    child: Material(
                      color: AppColors.surface,
                      shape: const CircleBorder(
                        side: BorderSide(color: AppColors.borderColor),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _isLogging
                            ? null
                            : () => Navigator.of(context).maybePop(),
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
            ),
          if (detected)
            Align(
              alignment: Alignment.bottomCenter,
              child: ScanResultPanel(
                result: _result!,
                isLogging: _isLogging,
                onRescan: _rescan,
                onLog: _logSelected,
              ),
            ),
          if (hasFailureCard)
            Align(
              alignment: Alignment.bottomCenter,
              child: _ScanFailurePanel(
                message: _scanFailureMessage!,
                onRescan: _rescan,
                onManualLog: _openManualLog,
              ),
            ),
          if (_isScanning)
            Container(
              color: Colors.black.withValues(alpha: 0.65),
              child: const Center(
                child: AppSurface(
                  padding: EdgeInsets.symmetric(
                    horizontal: AppSpacing.xl,
                    vertical: AppSpacing.lg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        valueColor:
                            AlwaysStoppedAnimation<Color>(AppColors.cyan),
                      ),
                      SizedBox(height: AppSpacing.md),
                      Text(
                        'Đang xem ảnh của bạn...',
                        style: AppTextStyles.titleMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCameraFallbackScaffold({
    required IconData icon,
    required String title,
    required String message,
    required String primaryLabel,
    required VoidCallback onPrimary,
    required String secondaryLabel,
    required VoidCallback onSecondary,
  }) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppScreenHeader(
                title: 'Quét đồ uống',
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: AppSurface(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                color: AppColors.surfaceLight,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                icon,
                                color: AppColors.cyanLight,
                                size: 28,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            title,
                            style: AppTextStyles.headlineSmall,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            message,
                            style: AppTextStyles.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          AppButton.primary(
                            label: primaryLabel,
                            expand: true,
                            onPressed: onPrimary,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          AppButton.secondary(
                            label: secondaryLabel,
                            expand: true,
                            onPressed: onSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanFailurePanel extends StatelessWidget {
  final String message;
  final VoidCallback onRescan;
  final VoidCallback onManualLog;

  const _ScanFailurePanel({
    required this.message,
    required this.onRescan,
    required this.onManualLog,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.sheetTop,
        border: Border(
          top: BorderSide(color: AppColors.borderColor, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppColors.error,
                    size: 22,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      message,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: AppButton.secondary(
                      label: 'Nhập tay',
                      expand: true,
                      onPressed: onManualLog,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppButton.primary(
                      label: 'Chụp lại',
                      expand: true,
                      onPressed: onRescan,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

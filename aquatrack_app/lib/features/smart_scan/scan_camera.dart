import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

/// Camera initialization state for Smart Scan.
enum ScanCameraStatus {
  loading,
  ready,
  permissionDenied,
  unavailable,
  error,
}

/// Thrown when the OS camera permission has been refused or restricted.
class CameraPermissionDeniedException implements Exception {
  final String message;
  const CameraPermissionDeniedException([this.message = 'Permission denied']);

  @override
  String toString() => 'CameraPermissionDeniedException: $message';
}

/// Thrown when the device reports no usable camera.
class CameraUnavailableException implements Exception {
  const CameraUnavailableException();
}

/// Minimal abstraction over a live [CameraController] so Smart Scan lifecycle
/// transitions (inactive/resumed, double-init guard, capture failure) can be
/// unit- and widget-tested deterministically without platform channels.
abstract class ScanCameraSession {
  bool get isDisposed;
  Widget buildPreview();
  Future<String> takePicturePath();
  Future<void> dispose();
}

/// Factory opening a [ScanCameraSession].
abstract class ScanCameraClient {
  Future<ScanCameraSession> openSession();
}

class _RealScanCameraSession implements ScanCameraSession {
  final CameraController _controller;
  bool _disposed = false;

  _RealScanCameraSession(this._controller);

  @override
  bool get isDisposed => _disposed;

  @override
  Widget buildPreview() {
    if (_disposed || !_controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    return CameraPreview(_controller);
  }

  @override
  Future<String> takePicturePath() async {
    if (_disposed || !_controller.value.isInitialized) {
      throw StateError('Camera session is not ready');
    }
    final file = await _controller.takePicture();
    return file.path;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _controller.dispose();
  }
}

/// Default production camera client backed by `package:camera`.
class DefaultScanCameraClient implements ScanCameraClient {
  const DefaultScanCameraClient();

  static bool _isPermissionCode(String code) {
    final lower = code.toLowerCase();
    return lower.contains('accessdenied') ||
        lower.contains('permission') ||
        lower.contains('restricted');
  }

  @override
  Future<ScanCameraSession> openSession() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw const CameraUnavailableException();
      }

      final controller = CameraController(
        cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
      );

      try {
        await controller.initialize();
      } on CameraException catch (e) {
        await controller.dispose();
        if (_isPermissionCode(e.code)) {
          throw CameraPermissionDeniedException(e.description ?? e.code);
        }
        rethrow;
      } catch (_) {
        await controller.dispose();
        rethrow;
      }

      return _RealScanCameraSession(controller);
    } on CameraException catch (e) {
      if (_isPermissionCode(e.code)) {
        throw CameraPermissionDeniedException(e.description ?? e.code);
      }
      rethrow;
    }
  }
}

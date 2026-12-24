import 'package:aquatrack_app/features/smart_scan/scan_camera.dart';
import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';

CameraDescription _camera(String name, CameraLensDirection direction) =>
    CameraDescription(
      name: name,
      lensDirection: direction,
      sensorOrientation: 90,
    );

void main() {
  test('scanning uses the back camera, wherever it is in the list', () {
    final front = _camera('1', CameraLensDirection.front);
    final back = _camera('10', CameraLensDirection.back);

    expect(pickScanCamera([front, back]), back);
    expect(pickScanCamera([back, front]), back);
    expect(pickScanCamera([front]), front);
  });
}

import 'package:geolocator/geolocator.dart';
import 'package:aquatrack_app/core/services/weather_repository.dart';

/// Abstract location service interface
abstract class LocationService {
  /// Current location, or null when it is not allowed or not available.
  /// Never shows the permission dialog; see [requestPermission].
  Future<LocationData?> getCurrentLocation();

  /// Check if location permission is granted
  bool hasPermission();

  /// Request location permission from user
  Future<bool> requestPermission();

  /// Get fallback location when GPS fails
  LocationData? getFallbackLocation();
}

/// Geolocator implementation of location service
class GeolocatorLocationService implements LocationService {
  // City-level is all the weather lookup needs, and it is what the privacy
  // policy promises: the manifest only grants ACCESS_COARSE_LOCATION.
  static const LocationAccuracy _defaultAccuracy = LocationAccuracy.low;

  // No reverse geocoding: the user's own place is shown as a temperature only.
  static const String _ownPlaceName = '';

  static const Duration _fixTimeout = Duration(seconds: 10);

  // Test simulation flags
  final bool simulatePermissionDenied;
  final bool simulateServiceDisabled;
  final LocationData? fallbackLocation;

  // Permission cache for faster subsequent checks
  LocationPermission? _lastPermission;

  GeolocatorLocationService({
    this.simulatePermissionDenied = false,
    this.simulateServiceDisabled = false,
    this.fallbackLocation,
  });

  @override
  Future<LocationData?> getCurrentLocation() async {
    try {
      // TDD: Handle test simulation flags first
      if (simulatePermissionDenied) {
        return null;
      }

      if (simulateServiceDisabled) {
        return null;
      }

      // Check if location services are enabled
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return null;
      }

      // Check permissions
      final permission = await Geolocator.checkPermission();
      _lastPermission = permission;
      if (!_isPermissionGranted(permission)) return null;

      // A recent fix is plenty for the weather, and a phone indoors may never
      // get a new one.
      final position = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            desiredAccuracy: _defaultAccuracy,
            timeLimit: _fixTimeout,
          );

      // Convert to LocationData format
      return LocationData(
        latitude: position.latitude,
        longitude: position.longitude,
        city: _ownPlaceName,
      );
    } catch (e) {
      // Handle any errors gracefully
      return null;
    }
  }

  @override
  bool hasPermission() {
    // TDD: Simple permission check based on cached permission
    if (_lastPermission == null) {
      return false; // Unknown permission state
    }

    return _isPermissionGranted(_lastPermission!);
  }

  @override
  Future<bool> requestPermission() async {
    try {
      // TDD: Handle simulation flags
      if (simulatePermissionDenied) {
        return false;
      }

      // Check current permission status
      LocationPermission permission = await Geolocator.checkPermission();

      // If already granted, return true
      if (_isPermissionGranted(permission)) {
        _lastPermission = permission;
        return true;
      }

      // If denied forever, can't request again
      if (permission == LocationPermission.deniedForever) {
        _lastPermission = permission;
        return false;
      }

      // Request permission
      permission = await Geolocator.requestPermission();
      _lastPermission = permission;

      return _isPermissionGranted(permission);
    } catch (e) {
      return false;
    }
  }

  @override
  LocationData? getFallbackLocation() {
    // TDD: Return configured fallback location
    return fallbackLocation;
  }

  /// Check if permission is granted (helper method)
  bool _isPermissionGranted(LocationPermission permission) {
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }
}

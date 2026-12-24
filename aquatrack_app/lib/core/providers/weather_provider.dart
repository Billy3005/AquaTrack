import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/location_service.dart';
import '../services/weather_repository.dart';

/// Fallback location: Ho Chi Minh City center. Used when the user denies
/// location permission, location services are off, or GPS fails.
const LocationData kDefaultLocation = LocationData(
  latitude: 10.8231,
  longitude: 106.6297,
  city: 'TP.HCM',
);

final locationServiceProvider = Provider<LocationService>(
  (ref) => GeolocatorLocationService(fallbackLocation: kDefaultLocation),
);

/// Current weather for the home screen. Resolves the device location (GPS via
/// [GeolocatorLocationService], HCMC fallback) then queries Open-Meteo for the
/// real temperature. Never throws — returns an `unavailable` [WeatherState] on
/// failure so the UI can degrade gracefully.
///
/// Only uses the device location if the user already allowed it. The dialog is
/// shown when they tap the temperature on Home, never on its own.
final homeWeatherProvider = FutureProvider<WeatherState>((ref) async {
  final location =
      await ref.watch(locationServiceProvider).getCurrentLocation() ??
          kDefaultLocation;
  return OpenMeteoWeatherRepository().getCurrentWeather(location);
});

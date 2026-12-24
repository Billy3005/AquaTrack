import '../constants/app_constants.dart';

/// Shared drink volume limits matching the backend `IntakeLogCreate` schema.
const int kMinDrinkVolumeMl = 50;
const int kMaxDrinkVolumeMl = 5000;

/// Quick amount presets offered on the Log drink screen.
const List<int> kDrinkVolumePresets = <int>[150, 250, 350, 500];

/// Returns the effective hydration volume in ml for [volumeMl] of [liquidType].
///
/// Truncates (`int(volume * factor)`) to match `aquatrack_backend`
/// (`CRUDIntakeLog.create_idempotent`) so displayed totals never jump by 1 ml
/// between client preview/outbox and server confirmation.
int calculateEffectiveVolumeMl(int volumeMl, String liquidType) {
  final factor = AppConstants.hydrationCoeff[liquidType] ?? 1.0;
  return (volumeMl * factor).truncate();
}

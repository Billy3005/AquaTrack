import 'package:flutter/material.dart';

/// 4-point spacing scale used across Wafubi.
class AppSpacing {
  AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;

  /// Minimum accessible interactive target size (Material / Android 48 dp).
  static const double minTouchTarget = 48;

  /// Default horizontal screen padding.
  static const EdgeInsets screenPadding = EdgeInsets.symmetric(horizontal: lg);
}

/// Three semantic corner radii: sheets (24), content surfaces (16), pills (full).
class AppRadius {
  AppRadius._();

  /// Modal bottom sheets and top-level sheet containers.
  static const double sheet = 24;

  /// Content surfaces, list groups, cards, inputs, dialogs.
  static const double surface = 16;

  /// Pills, chips, primary/secondary buttons, progress tracks.
  static const double full = 999;

  static const BorderRadius sheetTop = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
  static const BorderRadius surfaceAll = BorderRadius.all(
    Radius.circular(surface),
  );
  static const BorderRadius pill = BorderRadius.all(
    Radius.circular(full),
  );
}

/// Motion durations and curves for Wafubi.
///
/// The one signature movement is the waterline rising (~650 ms).
/// All other motion responds directly to user touch (120–250 ms).
class AppMotion {
  AppMotion._();

  /// Quick tap press / selection response.
  static const Duration fast = Duration(milliseconds: 140);

  /// Standard touch-triggered state transition (toggle, sheet, pill switch).
  static const Duration standard = Duration(milliseconds: 220);

  /// Signature movement: water level rising after logging a drink (~700 ms).
  static const Duration waterRise = Duration(milliseconds: 700);

  /// Small ripple settling on the waterline after a drink is logged.
  static const Duration waterRipple = Duration(milliseconds: 700);

  /// Default curve for touch transitions.
  static const Curve standardCurve = Curves.easeOutCubic;

  /// Smooth deceleration for water rising to its new level.
  static const Curve waterCurve = Curves.easeOutCubic;

  /// Returns `true` when the user has requested reduced / disabled animations.
  static bool reduceMotion(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    return (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
  }

  /// Returns [Duration.zero] when reduced motion is active, otherwise [duration].
  static Duration resolve(BuildContext context, Duration duration) {
    return reduceMotion(context) ? Duration.zero : duration;
  }
}

import 'package:flutter/material.dart';

/// Wafubi Design System — unified color tokens.
///
/// Single source of truth for both `core/theme/app_colors.dart` and the
/// re-exported `core/constants/app_colors.dart`.
///
/// Color has meaning:
/// - Cyan (`#00B4D8` / `#90E0EF`) = water and primary actions
/// - Purple (`#7B5EA7` fill / `#B8A0D4` text) = XP and level
/// - Orange (`#FF6B35`) = streak and hot-weather signal
/// - Red (`#F87171` text / `#B91C1C` fill) = error
/// - `#4A6080` = disabled marks only (never readable text)
class AppColors {
  AppColors._();

  // ── Core Navy Surfaces ──────────────────────────────────────────────────────
  /// Main deep navy scaffold background (`#0D1B2A`).
  static const Color background = Color(0xFF0D1B2A);

  /// Primary quiet content surface (`#112236`).
  static const Color surface = Color(0xFF112236);

  /// Raised / interactive content surface (`#1A3050`).
  static const Color surfaceLight = Color(0xFF1A3050);

  // ── Water & Action (Cyan) ───────────────────────────────────────────────────
  /// Primary action & water color (`#00B4D8`). Use [onCyan] for text over it.
  static const Color cyan = Color(0xFF00B4D8);

  /// Waterline highlight & 100% calm crest (`#90E0EF`).
  static const Color cyanLight = Color(0xFF90E0EF);

  /// Deeper pressed/water shade (`#0077B6`).
  static const Color cyanDark = Color(0xFF0077B6);

  /// Dark navy foreground over [cyan] fills (7.06:1 contrast).
  static const Color onCyan = Color(0xFF0D1B2A);

  // ── Waterline Vessel Tones (all >= 9.5:1 for white text, >= 4.5:1 secondary)
  /// Deep water fill inside the Home vessel (normal state).
  static const Color waterBody = Color(0xFF0E3A54);

  /// Brighter calm water fill when daily goal is reached (100%+).
  static const Color waterGoalBody = Color(0xFF0F405B);

  /// Quieter low-hydration water fill (<31%).
  static const Color waterLowBody = Color(0xFF0E2842);

  /// Quieter night-time water fill (22:00–05:59).
  static const Color waterNightBody = Color(0xFF0A2940);

  // ── XP & Level (Purple) ─────────────────────────────────────────────────────
  /// XP bar fill and level accent fills (`#7B5EA7`).
  static const Color xpPurple = Color(0xFF7B5EA7);

  /// Accessible purple for XP and level text on navy surfaces (`#B8A0D4`).
  static const Color xpPurpleLight = Color(0xFFB8A0D4);

  // ── Streak & Heat (Orange) ──────────────────────────────────────────────────
  /// Streak badge and hot-weather signal (`#FF6B35`).
  static const Color streakOrange = Color(0xFFFF6B35);

  // ── Text ────────────────────────────────────────────────────────────────────
  /// Primary text (`#FFFFFF`, 17.4:1 on background, 16.1:1 on surface).
  static const Color textPrimary = Color(0xFFFFFFFF);

  /// Secondary text (`#8FA8C8`, 7.1:1 on background, 6.6:1 on surface, 5.4:1 on raised).
  static const Color textSecondary = Color(0xFF8FA8C8);

  /// Disabled marks and inactive icon strokes ONLY (`#4A6080`, never body text).
  static const Color disabled = Color(0xFF4A6080);

  // ── Semantic Status ─────────────────────────────────────────────────────────
  /// Accessible green for positive/completed indicators on dark surfaces.
  static const Color success = Color(0xFF4ADE80);

  /// Accessible amber for non-fatal warnings on dark surfaces.
  static const Color warning = Color(0xFFFBBF24);

  /// Accessible red for error text and icons on dark surfaces (5.8:1 on surface, 4.8:1 on raised).
  static const Color error = Color(0xFFF87171);

  /// Deep red fill for error banners/snackbars with white text (6.5:1 contrast).
  static const Color errorFill = Color(0xFFB91C1C);

  /// Subtle dark-tinted surface for inline error callouts.
  static const Color errorSurface = Color(0xFF2B1418);

  /// Informational status (maps to water cyan).
  static const Color info = cyan;

  // ── Borders & Overlays ──────────────────────────────────────────────────────
  /// Hairline structural divider on navy surfaces.
  static const Color dividerColor = Color(0xFF1F3552);

  /// Subtle container border on navy surfaces.
  static const Color borderColor = Color(0xFF243B5A);

  /// Translucent border matching the palette.
  static const Color border = Color(0xFF1E3654);

  /// Active/focused border highlight.
  static const Color borderActive = cyan;

  /// Modal barrier scrim.
  static const Color overlay = Color(0x99000000);

  // ── Body map ────────────────────────────────────────────────────────────────
  static const Color bodyTop = Color(0xFF21405E);
  static const Color bodyBottom = Color(0xFF16304A);
  static const Color bodyWaterTop = Color(0xFF0899BF);
  static const Color bodyWaterBottom = Color(0xFF0A4F74);
  static const Color organTop = Color(0xFFA9E4F0);
  static const Color organBottom = Color(0xFF5FB4CC);
  static const Color organDimTop = Color(0xFF4FA3BB);
  static const Color organDimBottom = Color(0xFF357F99);
  static const Color organActiveBottom = Color(0xFFA5EAF6);
  static const Color organEdge = Color(0xFF0B2E45);
  static const Color organDetail = Color(0xFF0E3A52);

  // ── Drop State Colors (HomeStateHelper) ─────────────────────────────────────
  static const Color dropDehydrated = Color(0xFF1A2A3A);
  static const Color dropLow = Color(0xFF1A4A7A);
  static const Color dropNormalCool = cyan;
  static const Color dropNormalHot = streakOrange;
  static const Color dropNearGoal = cyanLight;

  static const Color dropEmpty = dropLow;
  static const Color dropEmptySecondary = Color(0xFF285C8F);
  static const Color dropFilled = cyan;
  static const Color dropGradientStart = cyanLight;
  static const Color dropGradientEnd = cyan;

  // ── Liquid Type Colors ──────────────────────────────────────────────────────
  static const Color waterColor = cyan;
  static const Color teaColor = Color(0xFF90E0EF);
  static const Color coffeeColor = Color(0xFFB8A0D4);
  static const Color juiceColor = streakOrange;
  static const Color sportsColor = success;

  // ── Navigation ──────────────────────────────────────────────────────────────
  static const Color navBarBackground = surface;
  static const Color navIconActive = cyan;
  static const Color navIconInactive = textSecondary;

  // ── Legacy Compatibility Aliases (remapped to documented palette) ───────────
  static const Color primary = cyan;
  static const Color glow = cyan;
  static const Color deep = cyanDark;
  static const Color heroDeep = waterBody;
  static const Color heroDeeper = background;

  static const Color nightBase = background;
  static const Color nightSurface = surface;
  static const Color nightCard = surfaceLight;
  static const Color nightCardSoft = surface;

  static const Color primaryBackground = background;
  static const Color secondaryBackground = surface;
  static const Color surfaceColor = surface;
  static const Color surfaceColorSoft = surfaceLight;

  static const Color cyanAccent = cyan;
  static const Color cyanDeep = waterBody;
  static const Color cyanDeeper = background;

  static const Color purpleXP = xpPurpleLight;
  static const Color purpleDeep = xpPurple;
  static const Color purpleLight = xpPurpleLight;
  static const Color green = success;
  static const Color amber = warning;

  /// Remapped to [textSecondary] (`#8FA8C8`) so legacy screens using
  /// `textMuted`, `textTertiary`, or `textHint` for readable copy maintain
  /// >= 4.5:1 contrast. Use [disabled] / [textDisabled] for disabled marks.
  static const Color textMuted = textSecondary;
  static const Color textTertiary = textSecondary;
  static const Color textHint = textSecondary;
  static const Color textBright = cyanLight;
  static const Color textDisabled = disabled;

  // Legacy gradients retained for compatibility with unmigrated Phase 2 screens.
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [cyan, cyanDark],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient xpGradient = LinearGradient(
    colors: [xpPurple, xpPurpleLight],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient backgroundGradient = LinearGradient(
    colors: [background, surface],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  /// Material Color Swatch for ThemeData.
  static const MaterialColor primarySwatch = MaterialColor(
    0xFF00B4D8,
    <int, Color>{
      50: Color(0xFFE0F7FA),
      100: Color(0xFFB2EBF2),
      200: Color(0xFF90E0EF),
      300: Color(0xFF48CAE4),
      400: Color(0xFF00B4D8),
      500: Color(0xFF00B4D8),
      600: Color(0xFF0096C7),
      700: Color(0xFF0077B6),
      800: Color(0xFF023E8A),
      900: Color(0xFF0D1B2A),
    },
  );
}

import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Wafubi Design System — unified typography tokens.
///
/// Single source of truth for both `core/theme/app_text_styles.dart` and the
/// re-exported `core/constants/app_text_styles.dart`.
///
/// Families:
/// - **Be Vietnam Pro** (400, 500, 600, 700): all UI text, body, buttons, lists.
/// - **Bricolage Grotesque** (700, 800): large numbers and screen titles only.
///
/// Rules:
/// - Body text is at least 14 px; no text token is smaller than 12 px.
/// - Sentence case everywhere; no all-caps tracked eyebrow labels.
/// - Dynamic numeric readouts enable tabular figures (`tnum`, supported by
///   Bricolage Grotesque).
class AppTextStyles {
  AppTextStyles._();

  /// Bundled display family for large numbers and screen titles only.
  static const String fontDisplay = 'BricolageGrotesque';

  /// Bundled UI family for all body, headings, labels, and controls.
  static const String fontText = 'BeVietnamPro';

  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  // ── Display & Large Numbers (Bricolage Grotesque) ───────────────────────────
  /// Primary Home hero hydration readout (e.g. `1.250 / 2.350 ml`).
  static const TextStyle waterAmount = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 40,
    fontWeight: FontWeight.w800,
    height: 1.08,
    letterSpacing: -0.8,
    color: AppColors.textPrimary,
    fontFeatures: tabularFigures,
  );

  static const TextStyle displayLarge = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 36,
    fontWeight: FontWeight.w800,
    height: 1.12,
    letterSpacing: -0.6,
    color: AppColors.textPrimary,
    fontFeatures: tabularFigures,
  );

  static const TextStyle displayMedium = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    height: 1.18,
    letterSpacing: -0.4,
    color: AppColors.textPrimary,
    fontFeatures: tabularFigures,
  );

  static const TextStyle displaySmall = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.22,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
    fontFeatures: tabularFigures,
  );

  // ── Screen Titles (Bricolage Grotesque) & Section Headings (Be Vietnam Pro) ─
  static const TextStyle headlineLarge = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.25,
    letterSpacing: -0.2,
    color: AppColors.textPrimary,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontFamily: fontText,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.3,
    color: AppColors.textPrimary,
  );

  static const TextStyle headlineSmall = TextStyle(
    fontFamily: fontText,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: AppColors.textPrimary,
  );

  // Legacy aliases from `core/constants/app_text_styles.dart`
  static const TextStyle headingLarge = headlineLarge;
  static const TextStyle headingMedium = headlineSmall;

  // ── Titles (Be Vietnam Pro) ─────────────────────────────────────────────────
  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontText,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.4,
    color: AppColors.textPrimary,
  );

  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontText,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.4,
    color: AppColors.textPrimary,
  );

  static const TextStyle titleSmall = TextStyle(
    fontFamily: fontText,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: AppColors.textSecondary,
  );

  // ── Body (Be Vietnam Pro, >= 14 px) ─────────────────────────────────────────
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontText,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
    color: AppColors.textPrimary,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontText,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.5,
    color: AppColors.textSecondary,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontText,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.45,
    color: AppColors.textSecondary,
  );

  // ── Labels & Captions (Be Vietnam Pro, >= 12 px, sentence case) ─────────────
  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontText,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: AppColors.textPrimary,
  );

  static const TextStyle labelMedium = TextStyle(
    fontFamily: fontText,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 1.35,
    color: AppColors.textSecondary,
  );

  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontText,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.35,
    color: AppColors.textSecondary,
  );

  /// Alias from `core/constants/app_text_styles.dart` (sentence case, no wide tracking).
  static const TextStyle label = TextStyle(
    fontFamily: fontText,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: AppColors.textSecondary,
  );

  /// Alias from `core/constants/app_text_styles.dart` (>= 12 px).
  static const TextStyle caption = TextStyle(
    fontFamily: fontText,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.35,
    color: AppColors.textSecondary,
  );

  // ── Numeric & Gamification Styles ───────────────────────────────────────────
  static const TextStyle xpText = TextStyle(
    fontFamily: fontText,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.3,
    color: AppColors.xpPurpleLight,
    fontFeatures: tabularFigures,
  );

  static const TextStyle levelText = TextStyle(
    fontFamily: fontDisplay,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.2,
    color: AppColors.xpPurpleLight,
    fontFeatures: tabularFigures,
  );

  /// Bottom navigation label (>= 12 px).
  static const TextStyle navLabel = TextStyle(
    fontFamily: fontText,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.2,
  );

  // ── Controls & Inputs ───────────────────────────────────────────────────────
  static const TextStyle buttonTextLarge = TextStyle(
    fontFamily: fontText,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.25,
    color: AppColors.onCyan,
  );

  static const TextStyle buttonTextMedium = TextStyle(
    fontFamily: fontText,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.25,
    color: AppColors.onCyan,
  );

  static const TextStyle buttonTextSmall = TextStyle(
    fontFamily: fontText,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.25,
    color: AppColors.textPrimary,
  );

  static const TextStyle inputText = TextStyle(
    fontFamily: fontText,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: AppColors.textPrimary,
  );

  static const TextStyle inputHint = TextStyle(
    fontFamily: fontText,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: AppColors.textSecondary,
  );

  static const TextStyle inputLabel = TextStyle(
    fontFamily: fontText,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: AppColors.textSecondary,
  );

  static const TextStyle errorText = TextStyle(
    fontFamily: fontText,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: AppColors.error,
  );

  static const TextStyle helperText = TextStyle(
    fontFamily: fontText,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: AppColors.textSecondary,
  );

  // ── AI Coach Chat ───────────────────────────────────────────────────────────
  static const TextStyle chatMessage = TextStyle(
    fontFamily: fontText,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.45,
    color: AppColors.textPrimary,
  );

  static const TextStyle chatTime = TextStyle(
    fontFamily: fontText,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.3,
    color: AppColors.textSecondary,
    fontFeatures: tabularFigures,
  );
}

import 'dart:math' as math;

import 'package:aquatrack_app/core/constants/app_colors.dart' as const_colors;
import 'package:aquatrack_app/core/constants/app_text_styles.dart'
    as const_styles;
import 'package:aquatrack_app/core/theme/app_colors.dart';
import 'package:aquatrack_app/core/theme/app_text_styles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _channelLuminance(double channel) {
  return channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}

double _relativeLuminance(Color c) {
  final r = _channelLuminance(c.r);
  final g = _channelLuminance(c.g);
  final b = _channelLuminance(c.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color foreground, Color background) {
  final l1 = _relativeLuminance(foreground);
  final l2 = _relativeLuminance(background);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Token unification', () {
    test('constants/app_colors and theme/app_colors export identical tokens',
        () {
      expect(const_colors.AppColors.background, AppColors.background);
      expect(const_colors.AppColors.surface, AppColors.surface);
      expect(const_colors.AppColors.surfaceLight, AppColors.surfaceLight);
      expect(const_colors.AppColors.cyan, AppColors.cyan);
      expect(const_colors.AppColors.cyanLight, AppColors.cyanLight);
      expect(const_colors.AppColors.xpPurple, AppColors.xpPurple);
      expect(const_colors.AppColors.xpPurpleLight, AppColors.xpPurpleLight);
      expect(const_colors.AppColors.streakOrange, AppColors.streakOrange);
      expect(const_colors.AppColors.textPrimary, AppColors.textPrimary);
      expect(const_colors.AppColors.textSecondary, AppColors.textSecondary);
    });

    test(
        'constants/app_text_styles and theme/app_text_styles export identically',
        () {
      expect(
          const_styles.AppTextStyles.displayLarge, AppTextStyles.displayLarge);
      expect(
          const_styles.AppTextStyles.headingLarge, AppTextStyles.headlineLarge);
      expect(const_styles.AppTextStyles.bodyLarge, AppTextStyles.bodyLarge);
      expect(const_styles.AppTextStyles.caption, AppTextStyles.caption);
    });

    test('documented palette hex values match specification', () {
      expect(AppColors.background, const Color(0xFF0D1B2A));
      expect(AppColors.surface, const Color(0xFF112236));
      expect(AppColors.surfaceLight, const Color(0xFF1A3050));
      expect(AppColors.cyan, const Color(0xFF00B4D8));
      expect(AppColors.cyanLight, const Color(0xFF90E0EF));
      expect(AppColors.xpPurple, const Color(0xFF7B5EA7));
      expect(AppColors.xpPurpleLight, const Color(0xFFB8A0D4));
      expect(AppColors.streakOrange, const Color(0xFFFF6B35));
      expect(AppColors.textPrimary, const Color(0xFFFFFFFF));
      expect(AppColors.textSecondary, const Color(0xFF8FA8C8));
      expect(AppColors.disabled, const Color(0xFF4A6080));
    });
  });

  group('Typography scale floors', () {
    test('no text token is smaller than 12 px and body text is at least 14 px',
        () {
      const allStyles = <String, TextStyle>{
        'waterAmount': AppTextStyles.waterAmount,
        'displayLarge': AppTextStyles.displayLarge,
        'displayMedium': AppTextStyles.displayMedium,
        'displaySmall': AppTextStyles.displaySmall,
        'headlineLarge': AppTextStyles.headlineLarge,
        'headlineMedium': AppTextStyles.headlineMedium,
        'headlineSmall': AppTextStyles.headlineSmall,
        'titleLarge': AppTextStyles.titleLarge,
        'titleMedium': AppTextStyles.titleMedium,
        'titleSmall': AppTextStyles.titleSmall,
        'bodyLarge': AppTextStyles.bodyLarge,
        'bodyMedium': AppTextStyles.bodyMedium,
        'bodySmall': AppTextStyles.bodySmall,
        'labelLarge': AppTextStyles.labelLarge,
        'labelMedium': AppTextStyles.labelMedium,
        'labelSmall': AppTextStyles.labelSmall,
        'label': AppTextStyles.label,
        'caption': AppTextStyles.caption,
        'xpText': AppTextStyles.xpText,
        'levelText': AppTextStyles.levelText,
        'navLabel': AppTextStyles.navLabel,
        'buttonTextLarge': AppTextStyles.buttonTextLarge,
        'buttonTextMedium': AppTextStyles.buttonTextMedium,
        'buttonTextSmall': AppTextStyles.buttonTextSmall,
        'inputText': AppTextStyles.inputText,
        'inputHint': AppTextStyles.inputHint,
        'inputLabel': AppTextStyles.inputLabel,
        'errorText': AppTextStyles.errorText,
        'helperText': AppTextStyles.helperText,
        'chatMessage': AppTextStyles.chatMessage,
        'chatTime': AppTextStyles.chatTime,
      };

      for (final entry in allStyles.entries) {
        final size = entry.value.fontSize ?? 0;
        expect(
          size,
          greaterThanOrEqualTo(12),
          reason: '${entry.key} must be at least 12 px (was $size)',
        );
        expect(
          entry.value.color,
          isNot(AppColors.disabled),
          reason: '${entry.key} must never use #4A6080 disabled color for text',
        );
      }

      for (final bodyStyle in const <String, TextStyle>{
        'bodyLarge': AppTextStyles.bodyLarge,
        'bodyMedium': AppTextStyles.bodyMedium,
        'bodySmall': AppTextStyles.bodySmall,
      }.entries) {
        expect(
          bodyStyle.value.fontSize,
          greaterThanOrEqualTo(14),
          reason: '${bodyStyle.key} body text must be at least 14 px',
        );
      }
    });
  });

  group('WCAG contrast checks (>= 4.5:1 normal, >= 3.0:1 large >= 24 px)', () {
    const darkSurfaces = <String, Color>{
      'background (#0D1B2A)': AppColors.background,
      'surface (#112236)': AppColors.surface,
      'surfaceLight (#1A3050)': AppColors.surfaceLight,
    };

    const normalTextTokens = <String, Color>{
      'textPrimary (#FFFFFF)': AppColors.textPrimary,
      'textSecondary (#8FA8C8)': AppColors.textSecondary,
      'cyan (#00B4D8)': AppColors.cyan,
      'cyanLight (#90E0EF)': AppColors.cyanLight,
      'xpPurpleLight (#B8A0D4)': AppColors.xpPurpleLight,
      'streakOrange (#FF6B35)': AppColors.streakOrange,
      'error (#F87171)': AppColors.error,
      'success (#4ADE80)': AppColors.success,
      'warning (#FBBF24)': AppColors.warning,
    };

    test('every normal text token meets >= 4.5:1 on all three navy surfaces',
        () {
      for (final surface in darkSurfaces.entries) {
        for (final fg in normalTextTokens.entries) {
          final ratio = _contrastRatio(fg.value, surface.value);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '${fg.key} on ${surface.key} has contrast ${ratio.toStringAsFixed(2)}:1 (< 4.5:1)',
          );
        }
      }
    });

    test('primary button foreground on cyan meets >= 4.5:1', () {
      final ratio = _contrastRatio(AppColors.onCyan, AppColors.cyan);
      expect(
        ratio,
        greaterThanOrEqualTo(4.5),
        reason: 'onCyan on cyan is ${ratio.toStringAsFixed(2)}:1',
      );
    });

    test('error snackbar foreground on errorFill meets >= 4.5:1', () {
      final ratio = _contrastRatio(AppColors.textPrimary, AppColors.errorFill);
      expect(
        ratio,
        greaterThanOrEqualTo(4.5),
        reason: 'white on errorFill is ${ratio.toStringAsFixed(2)}:1',
      );
    });

    test(
        'hero readout and status text meet contrast on all vessel water bodies',
        () {
      const waterSurfaces = <String, Color>{
        'waterBody': AppColors.waterBody,
        'waterGoalBody': AppColors.waterGoalBody,
        'waterLowBody': AppColors.waterLowBody,
        'waterNightBody': AppColors.waterNightBody,
      };
      for (final surface in waterSurfaces.entries) {
        expect(
          _contrastRatio(AppColors.textPrimary, surface.value),
          greaterThanOrEqualTo(4.5),
          reason: 'textPrimary on ${surface.key}',
        );
        expect(
          _contrastRatio(AppColors.cyanLight, surface.value),
          greaterThanOrEqualTo(4.5),
          reason: 'cyanLight on ${surface.key}',
        );
        // Large (>= 24 px) threshold verification
        expect(
          _contrastRatio(AppColors.textSecondary, surface.value),
          greaterThanOrEqualTo(3.0),
          reason: 'large textSecondary on ${surface.key}',
        );
      }
    });
  });
}

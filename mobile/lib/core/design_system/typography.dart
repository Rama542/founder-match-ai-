import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// Plus Jakarta Sans type scale. Sizes are logical pixels and respect system text scaling.
abstract final class AppTypography {
  static TextStyle _base(
    double size,
    FontWeight w, {
    Color color = AppColors.textPrimary,
    double height = 1.3,
  }) => GoogleFonts.plusJakartaSans(
    fontSize: size,
    fontWeight: w,
    color: color,
    height: height,
  );

  static TextStyle get display =>
      _base(36, FontWeight.w700, height: 1.15).copyWith(letterSpacing: -0.8);
  static TextStyle get headingLarge =>
      _base(30, FontWeight.w700, height: 1.2).copyWith(letterSpacing: -0.6);
  static TextStyle get pageTitle =>
      _base(26, FontWeight.w600, height: 1.25).copyWith(letterSpacing: -0.4);
  static TextStyle get section => _base(20, FontWeight.w600);
  static TextStyle get cardTitle => _base(18, FontWeight.w600);
  static TextStyle get body => _base(15.5, FontWeight.w400, height: 1.5);
  static TextStyle get bodyStrong => _base(15.5, FontWeight.w600, height: 1.5);
  static TextStyle get secondary =>
      _base(14, FontWeight.w400, color: AppColors.textSecondary, height: 1.45);
  static TextStyle get caption =>
      _base(12, FontWeight.w500, color: AppColors.textSecondary);
  static TextStyle get button => _base(15.5, FontWeight.w600);

  static TextTheme textTheme() => TextTheme(
    displayLarge: display,
    headlineLarge: headingLarge,
    headlineMedium: pageTitle,
    titleLarge: section,
    titleMedium: cardTitle,
    bodyLarge: body,
    bodyMedium: secondary.copyWith(color: AppColors.textPrimary),
    bodySmall: caption,
    labelLarge: button,
  );
}

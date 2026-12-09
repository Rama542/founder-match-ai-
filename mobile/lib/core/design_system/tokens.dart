import 'package:flutter/material.dart';

/// FounderMatch "Premium Purple & White" palette (Design 1).
abstract final class AppColors {
  static const Color primary = Color(0xFF6955F5);
  static const Color primaryDark = Color(0xFF5038D8);
  static const Color secondary = Color(0xFFA78BFA);
  static const Color lavender = Color(0xFFF0EDFF);
  static const Color background = Color(0xFFF8F7FC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF172033);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color border = Color(0xFFE8E5F0);
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color premium = Color(0xFFFBBF24);

  // Derived tints used for soft status cards.
  static const Color successSoft = Color(0xFFE7F8F1);
  static const Color warningSoft = Color(0xFFFEF5E4);
  static const Color errorSoft = Color(0xFFFDECEC);
  static const Color incoming = Color(0xFFF1F2F6);
}

const LinearGradient primaryGradient = LinearGradient(
  colors: [Color(0xFF6955F5), Color(0xFF9277FF)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// 8-point spacing scale.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double screen = 20;
  static const double minTouch = 48;
}

abstract final class AppRadius {
  static const double card = 24;
  static const double profileCard = 32;
  static const double input = 16;
  static const double button = 16;
  static const double chip = 24;
  static const double sheet = 32;

  static BorderRadius get cardR => BorderRadius.circular(card);
  static BorderRadius get inputR => BorderRadius.circular(input);
}

abstract final class AppShadows {
  static List<BoxShadow> get soft => [
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.06),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];
  static List<BoxShadow> get card => [
    BoxShadow(
      color: const Color(0xFF172033).withValues(alpha: 0.06),
      blurRadius: 30,
      offset: const Offset(0, 12),
    ),
  ];
  static List<BoxShadow> get glow => [
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.35),
      blurRadius: 24,
      offset: const Offset(0, 10),
    ),
  ];
}

abstract final class AppDurations {
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 600);
}

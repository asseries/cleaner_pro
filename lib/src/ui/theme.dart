import 'package:flutter/material.dart';

/// Ilovaning rang tizimi — chuqur tungi fon + neon gradient urg'u.
class AppColors {
  AppColors._();

  static const bg = Color(0xFF08070E);
  static const bgAlt = Color(0xFF0D0B16);
  static const surface = Color(0x14FFFFFF);
  static const surfaceStrong = Color(0x1FFFFFFF);
  static const stroke = Color(0x1AFFFFFF);
  static const strokeStrong = Color(0x33FFFFFF);

  static const text = Color(0xFFF2F1F7);
  static const textDim = Color(0xB3F2F1F7);
  static const textFaint = Color(0x66F2F1F7);

  static const accent = Color(0xFF6C5CE7);
  static const accent2 = Color(0xFF00D2FF);
  static const success = Color(0xFF2DD4A7);
  static const warning = Color(0xFFFFB020);
  static const danger = Color(0xFFFF5C7A);

  static const accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent2, accent],
  );

  static const successGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2DD4A7), Color(0xFF00D2FF)],
  );

  /// Sahifa rangi — har biri o'z tusiga ega.
  static Color forSection(int index) => const [
    Color(0xFF00D2FF),
    Color(0xFF6C5CE7),
    Color(0xFFFF7AC6),
    Color(0xFF2DD4A7),
    Color(0xFFFFB020),
    Color(0xFF8B7CFF),
    Color(0xFFFF5C7A),
    Color(0xFF64E9A0),
    Color(0xFFFF9F43),
  ][index % 9];
}

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: base.colorScheme.copyWith(
      primary: AppColors.accent,
      secondary: AppColors.accent2,
      surface: AppColors.bgAlt,
      error: AppColors.danger,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
      fontFamily: '.AppleSystemUIFont',
    ),
    dividerColor: AppColors.stroke,
    splashFactory: NoSplash.splashFactory,
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(AppColors.strokeStrong),
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(
        color: Color(0xF2141222),
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      textStyle: TextStyle(color: AppColors.text, fontSize: 12),
    ),
  );
}

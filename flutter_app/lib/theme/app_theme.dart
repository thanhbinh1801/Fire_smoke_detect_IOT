import 'package:flutter/material.dart';

class AppColors {
  static const background = Color(0xFF0A0F18);
  static const surface = Color(0xFF121B28);
  static const surfaceElevated = Color(0xFF172233);
  static const border = Color(0xFF243144);
  static const textPrimary = Color(0xFFEDF2F8);
  static const textSoft = Color(0xFFC5D0DE);
  static const textMuted = Color(0xFF8C9AAD);
  static const accent = Color(0xFF5E9EFF);
  static const green = Color(0xFF3DDC97);
  static const amber = Color(0xFFFFB84D);
  static const red = Color(0xFFFF5C5C);
}

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.accent,
      secondary: AppColors.green,
      error: AppColors.red,
      surface: AppColors.surface,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.background,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.accent),
      ),
      labelStyle: const TextStyle(color: AppColors.textMuted, fontSize: 12),
    ),
    dividerColor: const Color(0x1AFFFFFF),
  );
}

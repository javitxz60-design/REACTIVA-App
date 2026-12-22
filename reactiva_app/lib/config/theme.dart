import 'package:flutter/material.dart';

class AppColors {
  static const blue = Color(0xFF1769E8);
  static const blueDark = Color(0xFF0755C9);
  static const purple = Color(0xFF9639CC);
  static const purpleDark = Color(0xFF792EB5);
  static const background = Color(0xFFF4F7FC);
  static const text = Color(0xFF172B4D);
  static const muted = Color(0xFF718096);
  static const border = Color(0xFFE5EAF2);
  static const positive = Color(0xFF16A36A);
  static const expense = Color(0xFFE05252);
  static const gradient = LinearGradient(
    colors: [blue, purple], begin: Alignment.topLeft, end: Alignment.bottomRight);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.blue).copyWith(
    primary: AppColors.blue, secondary: AppColors.purple, surface: Colors.white,
    onSurface: AppColors.text, error: AppColors.expense, outlineVariant: AppColors.border,
  );
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background, foregroundColor: AppColors.text,
      elevation: 0, scrolledUnderElevation: 0, centerTitle: false),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: Colors.white,
      border: border(AppColors.border), enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.blue, 1.6)),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white, indicatorColor: AppColors.blue.withValues(alpha: 0.14),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow),
    chipTheme: const ChipThemeData(
      backgroundColor: Colors.white, side: BorderSide(color: AppColors.border)),
  );
}

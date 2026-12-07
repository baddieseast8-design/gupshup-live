import 'package:flutter/material.dart';

class AppColors {
  static const bg = Color(0xFF120C2A);
  static const surface = Color(0xFF241A4D);
  static const surface2 = Color(0xFF1A1238);
  static const purple = Color(0xFFA855F7);
  static const violet = Color(0xFF7C3AED);
  static const gold = Color(0xFFFFC547);
  static const coral = Color(0xFFFF6B4A);
  static const teal = Color(0xFF3DD9C1);
  static const muted = Color(0xFFB9AEDD);
  static const danger = Color(0xFFEF4444);
  static const roomBg = Color(0xFF0D1030);
  static const meBg = Color(0xFF8E2A14);
  static const adminBg = Color(0xFF2E1660);
  static const adminCard = Color(0xFF24124E);
  static const adminBorder = Color(0xFFB08A4A);
}

/// Colors used for avatars without a photo.
const avatarColors = [
  Color(0xFFFFC547), Color(0xFF3DD9C1), Color(0xFFFF9DB5), Color(0xFFB79CFF),
  Color(0xFF7FB8FF), Color(0xFF86EFAC), Color(0xFFFF9D5C), Color(0xFFFDA4AF),
];

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: base.colorScheme.copyWith(primary: AppColors.purple, secondary: AppColors.gold, surface: AppColors.surface),
    appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF120C24), centerTitle: true, elevation: 0),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF2A2050),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.violet,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
    ),
  );
}

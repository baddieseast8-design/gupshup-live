import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// "Mehfil at night" palette: indigo night sky, zari gold, mehndi rose,
/// firozi tile turquoise and ivory paper.
class AppColors {
  // "Shahi sona": deep aubergine night with royal gold, after the big voice-room apps
  static const raat = Color(0xFF160A1E); // night background
  static const surface = Color(0xFF24122E);
  static const raised = Color(0xFF351A44);
  static const zari = Color(0xFFF5C451); // gold, the one accent that glows
  static const mehndi = Color(0xFFE5487D); // gifts, hearts, live actions
  static const firozi = Color(0xFF27C2B0); // speaking, online
  static const ivory = Color(0xFFF7EFE1);
  static const muted = Color(0xFFB9A3C9);
  static const danger = Color(0xFFEF4444);

  // kept names used across screens
  static const bg = raat;
  static const surface2 = Color(0xFF1C0E26);
  static const purple = Color(0xFF9B6BFF);
  static const violet = Color(0xFF6D3FE0);
  static const gold = zari;
  static const coral = mehndi;
  static const teal = firozi;
  static const roomBg = Color(0xFF12081A);
  static const meBg = Color(0xFF2A0F2B);
  static const adminBg = Color(0xFF2A1240);
  static const adminCard = Color(0xFF22102F);
  static const adminBorder = Color(0xFFB08A4A);
}

const avatarColors = [
  Color(0xFFF2B544), Color(0xFF27C2B0), Color(0xFFE5487D), Color(0xFF9B6BFF),
  Color(0xFF6FB6FF), Color(0xFF8FE39B), Color(0xFFFF9D5C), Color(0xFFF7A8C4),
];

/// Display face for names and headings; body face for everything else.
TextStyle display(double size, {Color color = AppColors.ivory, FontWeight weight = FontWeight.w800}) =>
    GoogleFonts.baloo2(fontSize: size, fontWeight: weight, color: color, height: 1.1);

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  final text = GoogleFonts.figtreeTextTheme(base.textTheme).apply(bodyColor: AppColors.ivory, displayColor: AppColors.ivory);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.raat,
    textTheme: text,
    colorScheme: base.colorScheme.copyWith(primary: AppColors.zari, onPrimary: const Color(0xFF2A1A00), secondary: AppColors.mehndi, surface: AppColors.surface),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.raat,
      centerTitle: true,
      elevation: 0,
      titleTextStyle: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.ivory),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
    }),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: AppColors.raised, contentTextStyle: TextStyle(color: AppColors.ivory)),
    chipTheme: base.chipTheme.copyWith(backgroundColor: AppColors.surface, selectedColor: AppColors.raised, side: const BorderSide(color: Color(0xFF3A2F70)), shape: const StadiumBorder()),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: AppColors.zari, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.zari,
        foregroundColor: const Color(0xFF2A1A00),
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        textStyle: GoogleFonts.figtree(fontWeight: FontWeight.w800, fontSize: 16),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: AppColors.surface, showDragHandle: true),
  );
}

import 'package:flutter/material.dart';

class AppColors {
  static const indigo = Color(0xFF4F46E5);
  static const indigoDark = Color(0xFF4338CA);
  static const teal = Color(0xFF0D9488);
  static const amber = Color(0xFFD97706);
  static const sky = Color(0xFF0284C7);
  static const rose = Color(0xFFE11D48);
  static const nav = Color(0xFF212529); // website dark navbar
  static const bg = Color(0xFFF4F6F9);
}

ThemeData buildTheme() => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.indigo),
      scaffoldBackgroundColor: AppColors.bg,
      appBarTheme: const AppBarTheme(backgroundColor: AppColors.nav, foregroundColor: Colors.white),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        isDense: true,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.indigo,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
        ),
      ),
    );

void toast(BuildContext c, String m, {bool error = false}) {
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(
    content: Text(m),
    backgroundColor: error ? AppColors.rose : AppColors.teal,
  ));
}

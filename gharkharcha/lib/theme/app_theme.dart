import 'package:flutter/material.dart';

class AppPalette {
  static const Color primary = Color(0xFF0F6B4A);
  static const Color surface = Colors.white;
  static const Color surfaceAlt = Color(0xFFF7FAF8);
  static const Color accent = Color(0xFFC89D3C);
  static const Color accentDark = Color(0xFF9A7524);
  static const Color error = Color(0xFFB3261E);
  static const Color textDark = Color(0xFF1B2B24);
  static const Color textMuted = Color(0xFF5F6F68);
}

class AppTheme {
  static ThemeData light() {
    final base = ThemeData.light(useMaterial3: true);

    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: Color(0xFFD6E2DC)),
    );
    final focusedOutline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: AppPalette.accent, width: 1.6),
    );

    return base.copyWith(
      scaffoldBackgroundColor: AppPalette.surfaceAlt,
      colorScheme: base.colorScheme.copyWith(
        primary: AppPalette.primary,
        secondary: AppPalette.accent,
        error: AppPalette.error,
        surface: AppPalette.surface,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppPalette.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.surface,
        border: outline,
        enabledBorder: outline,
        focusedBorder: focusedOutline,
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppPalette.error),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppPalette.accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppPalette.accent.withValues(alpha: 0.4),
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppPalette.primary),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}

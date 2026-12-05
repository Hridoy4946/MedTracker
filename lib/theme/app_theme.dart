import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  static const Color bgDark = Color(0xFF0B1412);
  static const Color cardDark = Color(0xFF13221F);
  static const Color cardElevated = Color(0xFF192D29);
  static const Color borderDark = Color(0xFF233D37);
  static const Color emerald = Color(0xFF2CE59B);
  static const Color emeraldMuted = Color(0xFF173D31);
  static const Color amber = Color(0xFFF59E0B);
  static const Color amberMuted = Color(0xFF3A2E16);
  static const Color textPrimary = Color(0xFFF1F5F4);
  static const Color textSecondary = Color(0xFF94A8A3);

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bgDark,
      colorScheme: const ColorScheme.dark(
        primary: emerald,
        secondary: emerald,
        surface: cardDark,
        onPrimary: Color(0xFF062117),
        onSurface: textPrimary,
      ),
      textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme).apply(
        bodyColor: textPrimary,
        displayColor: textPrimary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardDark,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: emerald, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bgDark,
        indicatorColor: emeraldMuted,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? emerald : textSecondary,
          );
        }),
      ),
    );
  }
}
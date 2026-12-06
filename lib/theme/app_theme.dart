import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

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

  static String normalizeTimeTo24Hour(String rawTime) {
    final trimmed = rawTime.trim();
    if (trimmed.isEmpty) return '20:00';

    String timePart = trimmed;
    if (trimmed.contains(' ')) {
      final spaceParts = trimmed.split(RegExp(r'\s+'));
      if (spaceParts.first.contains('-')) {
        timePart = spaceParts.sublist(1).join(' ');
      }
    }

    final match = RegExp(
      r'^(\d{1,2})\s*:\s*(\d{2})(?:\s*(AM|PM))?$',
      caseSensitive: false,
    ).firstMatch(timePart.trim());

    if (match != null) {
      var hour = int.tryParse(match.group(1)!) ?? 20;
      final minute = (int.tryParse(match.group(2)!) ?? 0).clamp(0, 59);
      final period = match.group(3)?.toUpperCase();

      if (period == 'PM' && hour < 12) {
        hour += 12;
      } else if (period == 'AM' && hour == 12) {
        hour = 0;
      }
      hour = hour.clamp(0, 23);
      return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
    }

    return '20:00';
  }

  static String formatTime12Hour(String rawTime) {
    try {
      final normalized = normalizeTimeTo24Hour(rawTime);
      final parts = normalized.split(':');
      if (parts.length == 2) {
        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);
        final dt = DateTime(2026, 1, 1, hour, minute);
        return DateFormat('h:mm a').format(dt);
      }
    } catch (_) {}
    return rawTime;
  }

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
      snackBarTheme: SnackBarThemeData(
        backgroundColor: cardElevated,
        contentTextStyle: const TextStyle(color: textPrimary, fontSize: 14),
        actionTextColor: emerald,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: borderDark),
        ),
      ),
    );
  }
}
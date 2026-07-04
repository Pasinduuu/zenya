import 'package:flutter/material.dart';

import 'zenya_colors.dart';

abstract final class ZenyaTheme {
  static ThemeData get dark {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: ZenyaColors.primary,
      brightness: Brightness.dark,
      primary: ZenyaColors.primary,
      secondary: ZenyaColors.secondary,
      surface: ZenyaColors.surface,
      error: ZenyaColors.error,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: ZenyaColors.background,

      fontFamily: 'SF Pro Display',

      appBarTheme: const AppBarTheme(
        backgroundColor: ZenyaColors.background,
        foregroundColor: ZenyaColors.textPrimary,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: ZenyaColors.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
      ),

      textTheme: const TextTheme(
        displayLarge: TextStyle(
          color: ZenyaColors.textPrimary,
          fontSize: 40,
          fontWeight: FontWeight.w800,
          height: 1.1,
        ),
        displayMedium: TextStyle(
          color: ZenyaColors.textPrimary,
          fontSize: 34,
          fontWeight: FontWeight.w800,
          height: 1.1,
        ),
        headlineLarge: TextStyle(
          color: ZenyaColors.textPrimary,
          fontSize: 28,
          fontWeight: FontWeight.w700,
        ),
        headlineMedium: TextStyle(
          color: ZenyaColors.textPrimary,
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: TextStyle(
          color: ZenyaColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: TextStyle(
          color: ZenyaColors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(
          color: ZenyaColors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w400,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          color: ZenyaColors.textSecondary,
          fontSize: 14,
          fontWeight: FontWeight.w400,
          height: 1.5,
        ),
        bodySmall: TextStyle(
          color: ZenyaColors.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w400,
        ),
        labelLarge: TextStyle(
          color: ZenyaColors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ZenyaColors.surface,
        hintStyle: const TextStyle(
          color: ZenyaColors.textMuted,
          fontSize: 15,
        ),
        labelStyle: const TextStyle(
          color: ZenyaColors.textSecondary,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: ZenyaColors.border,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: ZenyaColors.border,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: ZenyaColors.primary,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: ZenyaColors.error,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: ZenyaColors.error,
            width: 1.5,
          ),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ZenyaColors.primary,
          foregroundColor: ZenyaColors.textPrimary,
          minimumSize: const Size(double.infinity, 56),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ZenyaColors.textPrimary,
          minimumSize: const Size(double.infinity, 56),
          side: const BorderSide(
            color: ZenyaColors.borderStrong,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),

      dividerTheme: const DividerThemeData(
        color: ZenyaColors.border,
        thickness: 1,
        space: 1,
      ),

      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: ZenyaColors.surface,
        selectedItemColor: ZenyaColors.primary,
        unselectedItemColor: ZenyaColors.textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: ZenyaColors.surface,
        indicatorColor: ZenyaColors.primary.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
              (states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                color: ZenyaColors.primary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              );
            }

            return const TextStyle(
              color: ZenyaColors.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            );
          },
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: ZenyaColors.surfaceElevated,
        contentTextStyle: const TextStyle(
          color: ZenyaColors.textPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),

      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: ZenyaColors.primary,
      ),
    );
  }

  const ZenyaTheme._();
}
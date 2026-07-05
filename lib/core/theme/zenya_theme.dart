import 'package:flutter/material.dart';

class ZenyaColors {
  // Core background layers
  static const backgroundSoft = Color(0xFF0D0A0F);

  // Surface layers
  static const surfaceSoft = Color(0xFF1B151D);

  // Primary variants
  static const primaryDark = Color(0xFFD91F62);

  // Secondary variants
  static const secondaryDark = Color(0xFF20A97C);

  // Border variants
  static const borderStrong = Color(0xFF3A2E3D);

  // Semantic colours
  static const error = danger;
  static const warning = Color(0xFFFFB547);
  static const info = Color(0xFF5C9DFF);
  static const online = success;

  // Common utility colours
  static const overlayDark = Color(0xAA000000);
  static const overlayStrong = Color(0xCC000000);
  static const verified = Color(0xFF4C8DFF);

  static const background = Color(0xFF080609);
  static const surface = Color(0xFF15111D);
  static const surfaceElevated = Color(0xFF1B1522);
  static const card = Color(0xFF211923);
  static const cardStrong = Color(0xFF241A26);

  static const primary = Color(0xFFFF2D7A);
  static const primarySoft = Color(0x24FF2D7A);
  static const secondary = Color(0xFF4DE6A8);

  static const backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF160A14), Color(0xFF080609), Color(0xFF080609)],
  );

  static const primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF2D7A), Color(0xFFFF5CA8)],
  );

  static const text = Colors.white;
  static const textPrimary = Colors.white;
  static const textMuted = Color(0xFF8D8398);
  static const textSecondary = Color(0xFFB8AFC4);

  static const border = Color(0xFF30263D);
  static const danger = Color(0xFFFF5C5C);
  static const success = Color(0xFF22C55E);
}

class ZenyaRadius {
  static const small = 12.0;
  static const medium = 16.0;
  static const large = 22.0;
  static const xl = 28.0;
  static const full = 99.0;
}

class ZenyaSpacing {
  static const xs = 6.0;
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 18.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

class ZenyaText {
  static const title = TextStyle(
    color: ZenyaColors.text,
    fontSize: 26,
    fontWeight: FontWeight.w900,
  );

  static const pageTitle = TextStyle(
    color: ZenyaColors.text,
    fontSize: 30,
    fontWeight: FontWeight.w900,
  );

  static const subtitle = TextStyle(
    color: ZenyaColors.textMuted,
    fontSize: 13,
    fontWeight: FontWeight.w700,
  );

  static const body = TextStyle(
    color: ZenyaColors.text,
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w600,
  );

  static const muted = TextStyle(
    color: ZenyaColors.textMuted,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w600,
  );

  static const button = TextStyle(fontSize: 15, fontWeight: FontWeight.w900);
}

class ZenyaTheme {
  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: ZenyaColors.background,
    primaryColor: ZenyaColors.primary,
    fontFamily: 'Roboto',
    colorScheme: const ColorScheme.dark(
      primary: ZenyaColors.primary,
      secondary: ZenyaColors.secondary,
      surface: ZenyaColors.surface,
      error: ZenyaColors.danger,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: ZenyaColors.background,
      elevation: 0,
      centerTitle: true,
      iconTheme: IconThemeData(color: ZenyaColors.text),
      titleTextStyle: ZenyaText.title,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ZenyaColors.primary,
        foregroundColor: Colors.black,
        textStyle: ZenyaText.button,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ZenyaRadius.medium),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: ZenyaSpacing.lg,
          vertical: ZenyaSpacing.md,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ZenyaColors.text,
        side: const BorderSide(color: ZenyaColors.border),
        textStyle: ZenyaText.button,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ZenyaRadius.medium),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ZenyaColors.surface,
      hintStyle: ZenyaText.muted,
      labelStyle: ZenyaText.muted,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: ZenyaSpacing.md,
        vertical: ZenyaSpacing.md,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ZenyaRadius.medium),
        borderSide: const BorderSide(color: ZenyaColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ZenyaRadius.medium),
        borderSide: const BorderSide(color: ZenyaColors.primary),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ZenyaRadius.medium),
        borderSide: const BorderSide(color: ZenyaColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ZenyaRadius.medium),
        borderSide: const BorderSide(color: ZenyaColors.danger),
      ),
    ),
  );
}

class ZenyaBox {
  static BoxDecoration card = BoxDecoration(
    color: ZenyaColors.card,
    borderRadius: BorderRadius.circular(ZenyaRadius.large),
    border: Border.all(color: ZenyaColors.border),
  );

  static BoxDecoration surface = BoxDecoration(
    color: ZenyaColors.surface,
    borderRadius: BorderRadius.circular(ZenyaRadius.large),
    border: Border.all(color: ZenyaColors.border),
  );

  static BoxDecoration pinkSoft = BoxDecoration(
    color: ZenyaColors.primary.withValues(alpha: 0.14),
    borderRadius: BorderRadius.circular(ZenyaRadius.large),
    border: Border.all(color: ZenyaColors.primary),
  );
}

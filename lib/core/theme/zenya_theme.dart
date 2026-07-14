import 'package:flutter/material.dart';

class ZenyaColors {
  static const background = Color(0xFFFFFFFF);
  static const backgroundSoft = Color(0xFFFAF7FF);

  static const surface = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFF7F1FF);
  static const surfaceElevated = Color(0xFFFFFFFF);

  static const card = Color(0xFFFFFFFF);
  static const cardStrong = Color(0xFFF2E8FF);

  static const primary = Color(0xFF7C3AED);
  static const primaryDark = Color(0xFF4C1D95);
  static const primarySoft = Color(0x267C3AED);

  static const secondary = Color(0xFFA855F7);
  static const secondaryDark = Color(0xFF6D28D9);

  static const accent = Color(0xFFC084FC);

  static const success = Color(0xFF20B486);
  static const danger = Color(0xFFEF476F);
  static const error = danger;
  static const warning = Color(0xFFFFB547);
  static const info = Color(0xFF7C3AED);
  static const verified = Color(0xFF7C3AED);
  static const online = success;

  static const text = Color(0xFF21182A);
  static const textPrimary = Color(0xFF21182A);
  static const textSecondary = Color(0xFF6F627C);
  static const textMuted = Color(0xFF9A8BA8);

  static const border = Color(0xFFE6DDF2);
  static const borderStrong = Color(0xFFD5C4EA);

  static const overlayDark = Color(0x66000000);
  static const overlayStrong = Color(0x99000000);

  static const backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFFFFF), Color(0xFFFAF7FF), Color(0xFFF7F1FF)],
  );

  static const primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF4C1D95), Color(0xFF7C3AED), Color(0xFFC084FC)],
  );

  static const softGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFFFFF), Color(0xFFF7F1FF)],
  );
}

class ZenyaRadius {
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;

  // Legacy aliases used by existing Zenya screens.
  // Keep these here so radius architecture stays controlled
  // from the master theme.
  static const medium = md;
  static const lg = 22.0;
  static const large = 22.0;
  static const xl = 30.0;
  static const xxl = 36.0;
  static const card = 28.0;
  static const pill = 999.0;
}

class ZenyaSpacing {
  static const xs = 6.0;
  static const sm = 10.0;
  static const md = 16.0;
  static const lg = 22.0;
  static const xl = 30.0;
  static const xxl = 40.0;
}

class ZenyaShadows {
  static List<BoxShadow> get card => [
    BoxShadow(
      color: const Color(0xFFB5179E).withValues(alpha: 0.08),
      blurRadius: 28,
      offset: const Offset(0, 14),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 10,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> get soft => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.045),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ];

  static List<BoxShadow> get glow => [
    BoxShadow(
      color: ZenyaColors.primary.withValues(alpha: 0.22),
      blurRadius: 28,
      offset: const Offset(0, 10),
    ),
  ];
}

class ZenyaBox {
  static BoxDecoration get card => BoxDecoration(
    color: ZenyaColors.card,
    borderRadius: BorderRadius.circular(ZenyaRadius.card),
    border: Border.all(color: ZenyaColors.border),
    boxShadow: ZenyaShadows.card,
  );

  static BoxDecoration get softCard => BoxDecoration(
    color: ZenyaColors.surfaceElevated,
    borderRadius: BorderRadius.circular(ZenyaRadius.lg),
    border: Border.all(color: ZenyaColors.border),
  );

  static BoxDecoration get gradientCard => BoxDecoration(
    gradient: ZenyaColors.softGradient,
    borderRadius: BorderRadius.circular(ZenyaRadius.card),
    border: Border.all(color: ZenyaColors.border),
    boxShadow: ZenyaShadows.card,
  );

  static BoxDecoration get primaryPill => BoxDecoration(
    gradient: ZenyaColors.primaryGradient,
    borderRadius: BorderRadius.circular(ZenyaRadius.pill),
    boxShadow: ZenyaShadows.glow,
  );
}

class ZenyaText {
  static const pageTitle = TextStyle(
    color: ZenyaColors.text,
    fontSize: 30,
    fontWeight: FontWeight.w900,
    letterSpacing: -0.8,
  );

  static const sectionTitle = TextStyle(
    color: ZenyaColors.text,
    fontSize: 22,
    fontWeight: FontWeight.w900,
    letterSpacing: -0.3,
  );

  static const cardTitle = TextStyle(
    color: ZenyaColors.text,
    fontSize: 18,
    fontWeight: FontWeight.w900,
  );

  static const body = TextStyle(
    color: ZenyaColors.text,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.45,
  );

  static const muted = TextStyle(
    color: ZenyaColors.textMuted,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.45,
  );

  static const label = TextStyle(
    color: ZenyaColors.textSecondary,
    fontSize: 13,
    fontWeight: FontWeight.w800,
  );
}

class ZenyaTheme {
  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: ZenyaColors.primary,
      brightness: Brightness.light,
      primary: ZenyaColors.primary,
      secondary: ZenyaColors.secondary,
      surface: ZenyaColors.surface,
      error: ZenyaColors.danger,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: ZenyaColors.background,
      fontFamily: 'SF Pro Display',
      appBarTheme: const AppBarTheme(
        backgroundColor: ZenyaColors.background,
        foregroundColor: ZenyaColors.text,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: ZenyaColors.text,
          fontSize: 21,
          fontWeight: FontWeight.w900,
        ),
        iconTheme: IconThemeData(color: ZenyaColors.text),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ZenyaColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ZenyaRadius.md),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ZenyaColors.primary,
          side: const BorderSide(color: ZenyaColors.borderStrong),
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ZenyaRadius.md),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ZenyaColors.surface,
        hintStyle: const TextStyle(color: ZenyaColors.textMuted),
        labelStyle: const TextStyle(color: ZenyaColors.textSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ZenyaRadius.md),
          borderSide: const BorderSide(color: ZenyaColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ZenyaRadius.md),
          borderSide: const BorderSide(color: ZenyaColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ZenyaRadius.md),
          borderSide: const BorderSide(color: ZenyaColors.primary, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ZenyaColors.text,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ZenyaRadius.md),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: ZenyaColors.surface,
        selectedItemColor: ZenyaColors.primary,
        unselectedItemColor: ZenyaColors.textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: ZenyaColors.primary,
        inactiveTrackColor: ZenyaColors.border,
        thumbColor: ZenyaColors.primary,
        overlayColor: ZenyaColors.primary.withValues(alpha: 0.14),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return ZenyaColors.primary;
          }
          return ZenyaColors.textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return ZenyaColors.primary.withValues(alpha: 0.24);
          }
          return ZenyaColors.border;
        }),
      ),
    );
  }

  static ThemeData get darkTheme => lightTheme;
  static ThemeData get dark => lightTheme;
}

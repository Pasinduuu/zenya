import 'package:flutter/material.dart';

abstract final class ZenyaColors {
  static const Color background = Color(0xFF080609);
  static const Color backgroundSoft = Color(0xFF0D0A0F);

  static const Color surface = Color(0xFF141016);
  static const Color surfaceSoft = Color(0xFF1B151D);
  static const Color surfaceElevated = Color(0xFF211923);

  static const Color primary = Color(0xFFFF2D7A);
  static const Color primaryDark = Color(0xFFD91F62);
  static const Color primarySoft = Color(0xFFFF6B9F);

  static const Color secondary = Color(0xFF35D6A0);
  static const Color secondaryDark = Color(0xFF20A97C);

  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB8ADB9);
  static const Color textMuted = Color(0xFF786E7A);

  static const Color border = Color(0xFF2A222C);
  static const Color borderStrong = Color(0xFF3A2E3D);

  static const Color error = Color(0xFFFF5252);
  static const Color warning = Color(0xFFFFB547);
  static const Color success = Color(0xFF35D6A0);
  static const Color info = Color(0xFF5C9DFF);

  static const Color online = Color(0xFF35D6A0);

  static const Color transparent = Colors.transparent;

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFF2D7A),
      Color(0xFFD91F62),
    ],
  );

  static const LinearGradient premiumGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFFC857),
      Color(0xFFFF7A45),
    ],
  );

  static const LinearGradient backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFF100A11),
      Color(0xFF080609),
    ],
  );

  const ZenyaColors._();
}
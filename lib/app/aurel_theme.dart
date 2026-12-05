import 'package:flutter/material.dart';

abstract final class AurelColors {
  static const background = Color(0xFF090A0B);
  static const surface = Color(0xFF141619);
  static const surfaceRaised = Color(0xFF1B1E22);
  static const champagne = Color(0xFFD8BC86);
  static const champagneLight = Color(0xFFE9D5A9);
  static const textPrimary = Color(0xFFF3F0E9);
  static const textSecondary = Color(0xFF9B9A96);
  static const divider = Color(0xFF292B2D);
}

abstract final class AurelTheme {
  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: AurelColors.champagne,
      secondary: AurelColors.champagneLight,
      surface: AurelColors.surface,
      onPrimary: AurelColors.background,
      onSecondary: AurelColors.background,
      onSurface: AurelColors.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AurelColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: AurelColors.background,
        foregroundColor: AurelColors.textPrimary,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: AurelColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AurelColors.divider),
        ),
      ),
      dividerColor: AurelColors.divider,
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: AurelColors.textPrimary,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(
          color: AurelColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        bodyMedium: TextStyle(color: AurelColors.textPrimary),
        bodySmall: TextStyle(color: AurelColors.textSecondary),
      ),
    );
  }
}

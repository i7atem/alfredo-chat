import 'package:flutter/material.dart';

/// Alfredo's shared design tokens. Keep visual decisions here rather than
/// scattering colors, radii and motion values across screens.
abstract final class AlfredoTokens {
  static const Color background = Color(0xFF090316);
  static const Color surface = Color(0xFF170A2E);
  static const Color surfaceElevated = Color(0xFF220F45);
  static const Color primary = Color(0xFF9333EA);
  static const Color gold = Color(0xFFF59E0B);
  static const Color coral = Color(0xFFFF3C82);
  static const Color errorDark = Color(0xFFFF5577);
  static const Color errorLight = Color(0xFFB4233A);
  static const Color textPrimary = Color(0xFFF5F8F7);
  static const Color textSecondary = Color(0xFFC4BBD9);
  static const Color outline = Color(0x73C084FC);
  static const Color lightBackground = Color(0xFFF6F3FF);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightText = Color(0xFF172224);
  static const Color lightMuted = Color(0xFF716987);

  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;
  static const double space6 = 24;
  static const double radiusSmall = 12;
  static const double radiusCard = 18;
  static const double radiusLarge = 24;
  static const double radiusPill = 999;
  static const Duration motionFast = Duration(milliseconds: 200);
  static const Duration motionStandard = Duration(milliseconds: 320);
  static const Duration motionEmphasis = Duration(milliseconds: 500);
  static const Curve motionCurve = Curves.easeOutCubic;
}

final ValueNotifier<ThemeMode> appThemeMode =
    ValueNotifier<ThemeMode>(ThemeMode.dark);

abstract final class AppTheme {
  static ThemeData get dark => _buildDark();
  static ThemeData get light => _buildLight();

  static ThemeData _buildDark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AlfredoTokens.primary,
      onPrimary: Colors.white,
      secondary: AlfredoTokens.gold,
      onSecondary: Color(0xFF241707),
      error: AlfredoTokens.errorDark,
      onError: Color(0xFF2B0808),
      surface: AlfredoTokens.surface,
      onSurface: AlfredoTokens.textPrimary,
      surfaceContainerHighest: AlfredoTokens.surfaceElevated,
      outline: AlfredoTokens.outline,
    );

    return _base(
      scheme: scheme,
      background: AlfredoTokens.background,
      card: AlfredoTokens.surface,
      text: AlfredoTokens.textPrimary,
      muted: AlfredoTokens.textSecondary,
      isDark: true,
    );
  }

  static ThemeData _buildLight() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF7134C8),
      onPrimary: Colors.white,
      secondary: Color(0xFF9A7020),
      onSecondary: Colors.white,
      error: AlfredoTokens.errorLight,
      onError: Colors.white,
      surface: AlfredoTokens.lightSurface,
      onSurface: AlfredoTokens.lightText,
      surfaceContainerHighest: Color(0xFFECE5F5),
      outline: Color(0xFFC9B4E2),
    );

    return _base(
      scheme: scheme,
      background: AlfredoTokens.lightBackground,
      card: AlfredoTokens.lightSurface,
      text: AlfredoTokens.lightText,
      muted: AlfredoTokens.lightMuted,
      isDark: false,
    );
  }

  static ThemeData _base({
    required ColorScheme scheme,
    required Color background,
    required Color card,
    required Color text,
    required Color muted,
    required bool isDark,
  }) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AlfredoTokens.radiusCard),
    );
    final baseText = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: scheme.brightness,
      fontFamily: 'Poppins',
      fontFamilyFallback: const ['Cairo'],
    ).textTheme;

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      dividerColor: scheme.outline.withOpacity(.55),
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      textTheme: baseText.apply(
        bodyColor: text,
        displayColor: text,
      ).copyWith(
        bodyLarge: baseText.bodyLarge?.copyWith(height: 1.55, color: text),
        bodyMedium: baseText.bodyMedium?.copyWith(height: 1.4, color: text),
        bodySmall: baseText.bodySmall?.copyWith(height: 1.5, color: muted),
        titleLarge: baseText.titleLarge?.copyWith(
          height: 1.4,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        titleMedium: baseText.titleMedium?.copyWith(
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: text,
        ),
        labelLarge: baseText.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: shape,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? const Color(0xE6170A2E)
            : const Color(0xFFF0ECFA),
        hintStyle: TextStyle(color: muted),
        labelStyle: TextStyle(color: muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AlfredoTokens.space4,
          vertical: AlfredoTokens.space4,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AlfredoTokens.radiusCard),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AlfredoTokens.radiusCard),
          borderSide: BorderSide(color: scheme.outline.withOpacity(.95), width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AlfredoTokens.radiusCard),
          borderSide: BorderSide(color: const Color(0xFFC084FC), width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AlfredoTokens.radiusCard),
          borderSide: BorderSide(color: scheme.error),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: scheme.onPrimary,
          backgroundColor: scheme.primary,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: text,
          side: BorderSide(color: scheme.outline),
          shape: const StadiumBorder(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: scheme.primary,
          shape: const StadiumBorder(),
        ),
      ),
      iconTheme: IconThemeData(color: muted),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? AlfredoTokens.surfaceElevated
            : const Color(0xFF263638),
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AlfredoTokens.radiusSmall),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AlfredoTokens.radiusLarge),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: shape,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primary.withOpacity(.16),
      ),
    );
  }
}

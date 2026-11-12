import 'package:flutter/material.dart';

const navy = Color(0xFF1E3A5F);
const amber = Color(0xFFFF9800);
const canvas = Color(0xFFF5F6FA);

enum AppThemePalette {
  ocean('Ocean', Color(0xFF1E3A5F)),
  teal('Teal', Color(0xFF147D78)),
  forest('Forest', Color(0xFF47744F)),
  cobalt('Cobalt', Color(0xFF4A67A8)),
  plum('Plum', Color(0xFF79578F)),
  clay('Clay', Color(0xFFAA5D43));

  const AppThemePalette(this.label, this.color);

  final String label;
  final Color color;

  static AppThemePalette fromName(String? name) => values.firstWhere(
    (palette) => palette.name == name,
    orElse: () => AppThemePalette.ocean,
  );
}

ThemeData buildWorkspaceTheme({
  required AppThemePalette palette,
  required bool dark,
}) {
  final brightness = dark ? Brightness.dark : Brightness.light;
  final generated = ColorScheme.fromSeed(
    seedColor: palette.color,
    brightness: brightness,
  );
  final colors = generated.copyWith(
    primary: palette.color,
    onPrimary:
        ThemeData.estimateBrightnessForColor(palette.color) == Brightness.dark
        ? Colors.white
        : Colors.black,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    primaryColor: palette.color,
    scaffoldBackgroundColor: dark
        ? Color.lerp(const Color(0xFF101720), palette.color, .07)
        : Color.lerp(const Color(0xFFF6F8FB), palette.color, .035),
    fontFamily: 'Arial',
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      surfaceTintColor: colors.primary.withValues(alpha: .035),
      elevation: 0,
      scrolledUnderElevation: 1,
      centerTitle: false,
      titleTextStyle: const TextStyle(
        fontFamily: 'Arial',
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ).copyWith(color: colors.onSurface),
    ),
    cardTheme: CardThemeData(
      color: colors.surface,
      surfaceTintColor: colors.primary.withValues(alpha: .025),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .72)),
      ),
    ),
    iconTheme: IconThemeData(color: colors.onSurfaceVariant),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLow,
      hintStyle: TextStyle(
        color: colors.onSurfaceVariant.withValues(alpha: .8),
      ),
      prefixIconColor: colors.primary,
      suffixIconColor: colors.onSurfaceVariant,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.primary,
        side: BorderSide(color: colors.primary.withValues(alpha: .45)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surface,
      indicatorColor: colors.primary.withValues(alpha: .13),
      surfaceTintColor: colors.primary.withValues(alpha: .04),
      elevation: 4,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.selected)
              ? colors.primary
              : colors.onSurfaceVariant,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? colors.primary
              : colors.onSurfaceVariant,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant.withValues(alpha: .75),
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.inverseSurface,
      contentTextStyle: TextStyle(color: colors.onInverseSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.surfaceContainerLow,
      selectedColor: colors.primary.withValues(alpha: .12),
      side: BorderSide(color: colors.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

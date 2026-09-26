import 'package:flutter/material.dart';

import 'colors.dart';

// Text styles keep the Material names used by the Kotlin screens, with Splitwise-sized values.
const _font = 'Lato';

const _textTheme = TextTheme(
  headlineLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, height: 1.2),
  headlineMedium: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.3),
  titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w400, height: 1.3),
  titleMedium: TextStyle(fontSize: 20, fontWeight: FontWeight.w400, height: 1.3),
  titleSmall: TextStyle(fontSize: 18, fontWeight: FontWeight.w400, height: 1.3),
  bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, height: 1.4),
  bodyMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, height: 1.4),
  bodySmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, height: 1.35),
  labelLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.3),
  labelMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, height: 1.3),
  labelSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, height: 1.3),
);

ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.brand,
    onPrimary: AppColors.canvas,
    secondary: AppColors.owedText,
    onSecondary: AppColors.canvas,
    tertiary: AppColors.oweText,
    onTertiary: AppColors.canvas,
    error: AppColors.oweText,
    surface: AppColors.canvas,
    onSurface: AppColors.textPrimary,
    onSurfaceVariant: AppColors.textSecondary,
    surfaceContainerHighest: AppColors.surface,
    surfaceContainerHigh: AppColors.surface,
    surfaceContainer: AppColors.surface,
    outline: AppColors.border,
    outlineVariant: AppColors.border,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: _font,
    scaffoldBackgroundColor: AppColors.canvas,
    textTheme: _textTheme.apply(
      fontFamily: _font,
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    ),
  );

  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.canvas,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    // Chips (With-you-and people, payment method) and list rows get their
    // look here so screens don't restyle them one by one.
    chipTheme: const ChipThemeData(
      backgroundColor: AppColors.surfaceElevated,
      selectedColor: AppColors.brand,
      labelStyle: TextStyle(fontFamily: _font, color: AppColors.textPrimary, fontSize: 14),
      secondaryLabelStyle: TextStyle(fontFamily: _font, color: AppColors.canvas, fontSize: 14),
      deleteIconColor: AppColors.textSecondary,
      side: BorderSide.none,
      shape: StadiumBorder(),
    ),
    listTileTheme: const ListTileThemeData(
      textColor: AppColors.textPrimary,
      iconColor: AppColors.textSecondary,
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: AppColors.surface),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surfaceElevated,
      contentTextStyle: TextStyle(fontFamily: _font, color: AppColors.textPrimary, fontSize: 16),
      behavior: SnackBarBehavior.floating,
    ),
    inputDecorationTheme: InputDecorationTheme(
      labelStyle: const TextStyle(color: AppColors.textSecondary),
      hintStyle: const TextStyle(color: AppColors.textMuted),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.brand),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.brand,
        foregroundColor: AppColors.canvas,
        textStyle: const TextStyle(fontFamily: _font, fontSize: 16, fontWeight: FontWeight.w700),
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.brand,
        side: const BorderSide(color: AppColors.brand),
        textStyle: const TextStyle(fontFamily: _font, fontSize: 16, fontWeight: FontWeight.w700),
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.brand),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.fab,
      foregroundColor: AppColors.textPrimary,
      extendedTextStyle: TextStyle(fontFamily: _font, fontSize: 18, fontWeight: FontWeight.w400),
      shape: StadiumBorder(),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.canvas,
      indicatorColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 26,
          color: states.contains(WidgetState.selected) ? AppColors.brand : AppColors.textSecondary,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: _font,
          fontSize: 14,
          color: states.contains(WidgetState.selected) ? AppColors.brand : AppColors.textSecondary,
        ),
      ),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';

import 'tokens.dart';

export 'tokens.dart';

// Material ThemeData + forui FThemeData, both built from SplitTokens so the
// two component systems never drift. See BRAND_AND_UI_DIRECTION.md.

/// Bundled in assets/fonts (Regular 400, Medium 500, SemiBold 600, Bold 700).
const kFontFamily = 'Inter';

/// Tabular (fixed-width) digits so money columns line up.
const kTabularFigures = [FontFeature.tabularFigures()];

extension TabularTextStyle on TextStyle {
  /// `style.tabular` → same style with tabular figures, for amounts.
  TextStyle get tabular => copyWith(fontFeatures: kTabularFigures);
}

// Headline/title/label styles carry amounts, so they get tabular figures by
// default. Body text keeps proportional digits.
const _textTheme = TextTheme(
  displaySmall: TextStyle(fontSize: 36, fontWeight: FontWeight.w600, height: 1.15, letterSpacing: -0.5, fontFeatures: kTabularFigures),
  headlineLarge: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, height: 1.2, letterSpacing: -0.4, fontFeatures: kTabularFigures),
  headlineMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, height: 1.25, letterSpacing: -0.3, fontFeatures: kTabularFigures),
  headlineSmall: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, height: 1.3, letterSpacing: -0.2, fontFeatures: kTabularFigures),
  titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, height: 1.3, letterSpacing: -0.2, fontFeatures: kTabularFigures),
  titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, height: 1.35, fontFeatures: kTabularFigures),
  titleSmall: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.35, fontFeatures: kTabularFigures),
  bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, height: 1.45),
  bodyMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w400, height: 1.45),
  bodySmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w400, height: 1.4),
  labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.3, fontFeatures: kTabularFigures),
  labelMedium: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.3, fontFeatures: kTabularFigures),
  labelSmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.3, letterSpacing: 0.2, fontFeatures: kTabularFigures),
);

const _radius = 12.0;
const _buttonRadius = 12.0;
const _sheetRadius = 20.0;

final ThemeData lightTheme = _buildMaterialTheme(SplitTokens.light, Brightness.light);
final ThemeData darkTheme = _buildMaterialTheme(SplitTokens.dark, Brightness.dark);

final FThemeData lightFTheme = _buildFTheme(SplitTokens.light, Brightness.light);
final FThemeData darkFTheme = _buildFTheme(SplitTokens.dark, Brightness.dark);

/// Kept for older call sites; prefer [lightTheme] / [darkTheme].
ThemeData buildAppTheme([Brightness brightness = Brightness.light]) =>
    brightness == Brightness.dark ? darkTheme : lightTheme;

ThemeData _buildMaterialTheme(SplitTokens t, Brightness brightness) {
  final scheme = ColorScheme(
    brightness: brightness,
    primary: t.brand,
    onPrimary: t.onBrand,
    primaryContainer: t.brandLight,
    onPrimaryContainer: t.textPrimary,
    secondary: t.owedText,
    onSecondary: t.onBrand,
    secondaryContainer: t.brandLight,
    onSecondaryContainer: t.textPrimary,
    tertiary: t.oweText,
    onTertiary: t.onBrand,
    error: t.oweText,
    onError: t.onBrand,
    surface: t.surface,
    onSurface: t.textPrimary,
    onSurfaceVariant: t.textSecondary,
    surfaceDim: t.canvas,
    surfaceBright: t.surface,
    surfaceContainerLowest: t.surface,
    surfaceContainerLow: t.surface,
    surfaceContainer: t.surface,
    surfaceContainerHigh: t.surfaceElevated,
    surfaceContainerHighest: t.surfaceElevated,
    outline: t.border,
    outlineVariant: t.border,
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: t.textPrimary,
    onInverseSurface: t.canvas,
    inversePrimary: t.brandLight,
    surfaceTint: Colors.transparent,
  );

  final textTheme = _textTheme.apply(
    fontFamily: kFontFamily,
    bodyColor: t.textPrimary,
    displayColor: t.textPrimary,
  );

  final buttonText = const TextStyle(
    fontFamily: kFontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(_buttonRadius));
  const buttonSize = Size(64, 48);

  OutlineInputBorder inputBorder(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(_radius),
        borderSide: BorderSide(color: c, width: w),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: kFontFamily,
    textTheme: textTheme,
    scaffoldBackgroundColor: t.canvas,
    canvasColor: t.canvas,
    dividerColor: t.border,
    splashFactory: InkSparkle.splashFactory,
    extensions: [t],
    appBarTheme: AppBarTheme(
      backgroundColor: t.canvas,
      foregroundColor: t.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge,
      systemOverlayStyle: brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: t.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_radius),
        side: BorderSide(color: t.border),
      ),
    ),
    dividerTheme: DividerThemeData(color: t.border, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: t.textSecondary, size: 22),
    listTileTheme: ListTileThemeData(
      textColor: t.textPrimary,
      iconColor: t.textSecondary,
      tileColor: Colors.transparent,
      selectedColor: t.brand,
      selectedTileColor: t.brandLight,
      titleTextStyle: textTheme.bodyLarge,
      subtitleTextStyle: textTheme.bodySmall?.copyWith(color: t.textSecondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: t.surfaceElevated,
      selectedColor: t.brandLight,
      disabledColor: t.surfaceElevated,
      checkmarkColor: t.brand,
      labelStyle: TextStyle(fontFamily: kFontFamily, color: t.textPrimary, fontSize: 14),
      secondaryLabelStyle: TextStyle(fontFamily: kFontFamily, color: t.textPrimary, fontSize: 14),
      deleteIconColor: t.textSecondary,
      side: BorderSide(color: t.border),
      shape: const StadiumBorder(),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_sheetRadius)),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: t.textSecondary),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.surface,
      modalBackgroundColor: t.surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: t.border,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(_sheetRadius)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: t.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_radius),
        side: BorderSide(color: t.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: t.textPrimary,
      contentTextStyle: TextStyle(fontFamily: kFontFamily, color: t.canvas, fontSize: 15),
      actionTextColor: t.brandLight,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_radius)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.surface,
      labelStyle: TextStyle(color: t.textSecondary),
      floatingLabelStyle: TextStyle(color: t.brand),
      hintStyle: TextStyle(color: t.textMuted),
      prefixIconColor: t.textSecondary,
      suffixIconColor: t.textSecondary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: inputBorder(t.border),
      enabledBorder: inputBorder(t.border),
      focusedBorder: inputBorder(t.brand, 1.5),
      errorBorder: inputBorder(t.oweText),
      focusedErrorBorder: inputBorder(t.oweText, 1.5),
      errorStyle: TextStyle(color: t.oweText),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: t.brand,
      selectionColor: t.brand.withValues(alpha: 0.25),
      selectionHandleColor: t.brand,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.brand,
        foregroundColor: t.onBrand,
        disabledBackgroundColor: t.surfaceElevated,
        disabledForegroundColor: t.textMuted,
        textStyle: buttonText,
        minimumSize: buttonSize,
        elevation: 0,
        shape: buttonShape,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: t.brand,
        foregroundColor: t.onBrand,
        textStyle: buttonText,
        minimumSize: buttonSize,
        elevation: 0,
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.textPrimary,
        side: BorderSide(color: t.border),
        textStyle: buttonText,
        minimumSize: buttonSize,
        shape: buttonShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: t.brand,
        textStyle: buttonText,
        shape: buttonShape,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: t.textPrimary),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: t.brand,
      foregroundColor: t.onBrand,
      elevation: 1,
      focusElevation: 1,
      hoverElevation: 2,
      highlightElevation: 2,
      extendedTextStyle: buttonText,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: t.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: t.brandLight,
      elevation: 0,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? t.brand : t.textSecondary,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: kFontFamily,
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? t.brand : t.textSecondary,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: t.textPrimary,
      unselectedLabelColor: t.textSecondary,
      indicatorColor: t.brand,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: t.border,
      labelStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 15, fontWeight: FontWeight.w600),
      unselectedLabelStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 15, fontWeight: FontWeight.w500),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: t.surface,
        foregroundColor: t.textSecondary,
        selectedBackgroundColor: t.brandLight,
        selectedForegroundColor: t.textPrimary,
        side: BorderSide(color: t.border),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.onBrand : t.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.brand : t.surfaceElevated,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.brand : Colors.transparent,
      ),
      checkColor: WidgetStateProperty.all(t.onBrand),
      side: BorderSide(color: t.textMuted, width: 1.5),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.brand : t.textMuted,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: t.brand,
      linearTrackColor: t.surfaceElevated,
      circularTrackColor: t.surfaceElevated,
    ),
  );
}

FThemeData _buildFTheme(SplitTokens t, Brightness brightness) {
  final colors = FColors(
    brightness: brightness,
    systemOverlayStyle: brightness == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark,
    barrier: const Color(0x66000000),
    background: t.canvas,
    foreground: t.textPrimary,
    primary: t.brand,
    primaryForeground: t.onBrand,
    secondary: t.surfaceElevated,
    secondaryForeground: t.textPrimary,
    muted: t.surfaceElevated,
    mutedForeground: t.textSecondary,
    destructive: t.oweText,
    destructiveForeground: t.onBrand,
    error: t.oweText,
    errorForeground: t.onBrand,
    card: t.surface,
    border: t.border,
    extensions: [t],
  );
  final typeface = FTypeface.inherit(colors: colors, touch: true, fontFamily: kFontFamily);
  return FThemeData(
    colors: colors,
    touch: true,
    debugLabel: 'SplitMate ${brightness.name}',
    typography: FTypography(display: typeface, body: typeface),
    extensions: [t],
  );
}

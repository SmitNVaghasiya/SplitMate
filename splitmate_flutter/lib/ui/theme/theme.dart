import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

export 'tokens.dart';

// Material ThemeData built from SplitTokens (Emerald). See Docs/design/COLOR_THEME.md.

/// Bundled in assets/fonts (Regular 400, Medium 500, SemiBold 600, Bold 700).
const kFontFamily = 'Inter';

/// Tabular (fixed-width) digits so money columns line up.
const kTabularFigures = [FontFeature.tabularFigures()];

extension TabularTextStyle on TextStyle {
  /// `style.tabular` -> same style with tabular figures, for amounts.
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

final ThemeData lightTheme = _buildMaterialTheme(SplitTokens.light, Brightness.light);
final ThemeData darkTheme = _buildMaterialTheme(SplitTokens.dark, Brightness.dark);

ThemeData _buildMaterialTheme(SplitTokens t, Brightness brightness) {
  final scheme = ColorScheme(
    brightness: brightness,
    primary: t.brand,
    onPrimary: t.onBrand,
    primaryContainer: t.brandSoft,
    onPrimaryContainer: t.text,
    secondary: t.pos,
    onSecondary: t.onBrand,
    secondaryContainer: t.brandSoft,
    onSecondaryContainer: t.text,
    tertiary: t.neg,
    onTertiary: t.onBrand,
    tertiaryContainer: t.negSoft,
    onTertiaryContainer: t.text,
    error: t.danger,
    onError: t.onBrand,
    errorContainer: t.dangerSoft,
    onErrorContainer: t.danger,
    surface: t.surface,
    onSurface: t.text,
    onSurfaceVariant: t.text2,
    surfaceDim: t.bg,
    surfaceBright: t.surface,
    surfaceContainerLowest: t.surface,
    surfaceContainerLow: t.surface,
    surfaceContainer: t.surface,
    surfaceContainerHigh: t.surface2,
    surfaceContainerHighest: t.surface2,
    outline: t.border,
    outlineVariant: t.border,
    shadow: Colors.black,
    scrim: t.scrim,
    inverseSurface: t.text,
    onInverseSurface: t.bg,
    inversePrimary: t.brandSoft,
    surfaceTint: Colors.transparent,
  );

  final textTheme = _textTheme.apply(
    fontFamily: kFontFamily,
    bodyColor: t.text,
    displayColor: t.text,
  );

  const buttonText = TextStyle(
    fontFamily: kFontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(SplitRadius.button));
  const buttonSize = Size(64, 48);

  OutlineInputBorder inputBorder(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(SplitRadius.input),
        borderSide: BorderSide(color: c, width: w),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: kFontFamily,
    textTheme: textTheme,
    scaffoldBackgroundColor: t.bg,
    canvasColor: t.bg,
    dividerColor: t.border,
    splashFactory: InkSparkle.splashFactory,
    extensions: [t],
    appBarTheme: AppBarTheme(
      backgroundColor: t.bg,
      foregroundColor: t.text,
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
        borderRadius: BorderRadius.circular(SplitRadius.card),
        side: BorderSide(color: t.border),
      ),
    ),
    dividerTheme: DividerThemeData(color: t.border, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: t.icon, size: 22),
    listTileTheme: ListTileThemeData(
      textColor: t.text,
      iconColor: t.icon,
      tileColor: Colors.transparent,
      selectedColor: t.brand,
      selectedTileColor: t.brandSoft,
      titleTextStyle: textTheme.bodyLarge,
      subtitleTextStyle: textTheme.bodySmall?.copyWith(color: t.text2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: t.surface2,
      selectedColor: t.brandSoft,
      disabledColor: t.surface2,
      checkmarkColor: t.brand,
      labelStyle: TextStyle(fontFamily: kFontFamily, color: t.text, fontSize: 14),
      secondaryLabelStyle: TextStyle(fontFamily: kFontFamily, color: t.text, fontSize: 14),
      deleteIconColor: t.text2,
      side: BorderSide(color: t.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SplitRadius.chip)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SplitRadius.sheet)),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: t.text2),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.surface,
      modalBackgroundColor: t.surface,
      modalBarrierColor: t.scrim,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: t.border,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(SplitRadius.sheet)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: t.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SplitRadius.input),
        side: BorderSide(color: t.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: t.text,
      contentTextStyle: TextStyle(fontFamily: kFontFamily, color: t.bg, fontSize: 15),
      actionTextColor: t.brandSoft,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SplitRadius.input)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.surface,
      labelStyle: TextStyle(color: t.text2),
      floatingLabelStyle: TextStyle(color: t.brand),
      hintStyle: TextStyle(color: t.text3),
      prefixIconColor: t.icon,
      suffixIconColor: t.icon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: inputBorder(t.border),
      enabledBorder: inputBorder(t.border),
      disabledBorder: inputBorder(t.border),
      focusedBorder: inputBorder(t.brand, 1.5),
      errorBorder: inputBorder(t.danger),
      focusedErrorBorder: inputBorder(t.danger, 1.5),
      errorStyle: TextStyle(color: t.danger),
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
        disabledBackgroundColor: t.surface2,
        disabledForegroundColor: t.disabled,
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
        disabledBackgroundColor: t.surface2,
        disabledForegroundColor: t.disabled,
        textStyle: buttonText,
        minimumSize: buttonSize,
        elevation: 0,
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.text,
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
      style: IconButton.styleFrom(foregroundColor: t.text),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: t.brandBright,
      foregroundColor: t.onBrandBright,
      elevation: 1,
      focusElevation: 1,
      hoverElevation: 2,
      highlightElevation: 2,
      extendedTextStyle: buttonText,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(SplitRadius.card)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: t.nav,
      surfaceTintColor: Colors.transparent,
      indicatorColor: t.brandSoft,
      elevation: 0,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? t.brand : t.text3,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: kFontFamily,
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? t.brand : t.text3,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: t.text,
      unselectedLabelColor: t.text2,
      indicatorColor: t.brand,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: t.border,
      labelStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 15, fontWeight: FontWeight.w600),
      unselectedLabelStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 15, fontWeight: FontWeight.w500),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: t.surface,
        foregroundColor: t.text2,
        selectedBackgroundColor: t.brandSoft,
        selectedForegroundColor: t.text,
        side: BorderSide(color: t.border),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return t.disabled;
        return s.contains(WidgetState.selected) ? t.onBrand : t.text3;
      }),
      trackColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return t.surface2;
        return s.contains(WidgetState.selected) ? t.brand : t.surface2;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.transparent : t.border,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) {
          return s.contains(WidgetState.selected) ? t.disabled : Colors.transparent;
        }
        return s.contains(WidgetState.selected) ? t.brand : Colors.transparent;
      }),
      checkColor: WidgetStateProperty.all(t.onBrand),
      side: WidgetStateBorderSide.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return BorderSide(color: t.disabled, width: 1.5);
        return BorderSide(
          color: s.contains(WidgetState.selected) ? t.brand : t.text3,
          width: 1.5,
        );
      }),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return t.disabled;
        return s.contains(WidgetState.selected) ? t.brand : t.text3;
      }),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: t.brand,
      linearTrackColor: t.surface2,
      circularTrackColor: t.surface2,
    ),
  );
}

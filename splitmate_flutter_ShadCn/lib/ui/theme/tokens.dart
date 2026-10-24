import 'package:flutter/material.dart';

// Warm Minimal (light) + Dark Premium (dark). See BRAND_AND_UI_DIRECTION.md.
// Rule: sage (brand) only for primary CTA, selected state, positive amounts,
// logo. Everything else neutral.
@immutable
class SplitTokens extends ThemeExtension<SplitTokens> {
  const SplitTokens({
    required this.canvas,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.brand,
    required this.onBrand,
    required this.brandLight,
    required this.owedText,
    required this.oweText,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted; // decorative / disabled only, not body text
  final Color brand;
  final Color onBrand; // text/icons on a brand-filled button
  final Color brandLight; // selected-row / chip tint
  final Color owedText; // "owes you" / positive
  final Color oweText; // "you owe" / negative

  static const light = SplitTokens(
    canvas: Color(0xFFF7F6F2),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEFEEE9),
    border: Color(0xFFE4E2DC),
    textPrimary: Color(0xFF181817),
    textSecondary: Color(0xFF6B6964),
    textMuted: Color(0xFF8A8883),
    brand: Color(0xFF557568),
    onBrand: Color(0xFFFFFFFF),
    brandLight: Color(0xFFE6ECE8),
    owedText: Color(0xFF557568),
    oweText: Color(0xFF9A5A54),
  );

  static const dark = SplitTokens(
    canvas: Color(0xFF111214),
    surface: Color(0xFF191A1D),
    surfaceElevated: Color(0xFF202125),
    border: Color(0xFF2B2C30),
    textPrimary: Color(0xFFF2F1ED),
    textSecondary: Color(0xFF9B9C9F),
    textMuted: Color(0xFF7A7B7E),
    brand: Color(0xFF719487),
    onBrand: Color(0xFF111214),
    brandLight: Color(0xFF24352F),
    owedText: Color(0xFF719487),
    oweText: Color(0xFFB87972),
  );

  // Muted avatar / thumbnail / category hues; same in both modes.
  // Each keeps >=4.5:1 with white initials.
  static const avatarPalette = <Color>[
    Color(0xFF557568), // sage
    Color(0xFF5F7390), // slate
    Color(0xFF8F6B4C), // clay
    Color(0xFF7E6482), // mauve
    Color(0xFF4F7777), // teal-grey
    Color(0xFF8C6D3F), // ochre
    Color(0xFF7D6B5D), // taupe
    Color(0xFF9A5A54), // rust
  ];

  @override
  SplitTokens copyWith() => this; // ponytail: tokens are fixed per mode

  @override
  SplitTokens lerp(SplitTokens? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension SplitTokensX on BuildContext {
  SplitTokens get tokens =>
      Theme.of(this).extension<SplitTokens>() ?? SplitTokens.light;
}

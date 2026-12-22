import 'package:material_ui/material_ui.dart';

// Emerald color tokens. Source of truth: Docs/design/COLOR_THEME.md; change a
// color there first, then here.
//
// Rules: brand-bright is for fills only (never text). On-brand is dark green in
// dark mode, so never hardcode white on a brand fill. pos/neg are only for money
// direction; validation errors use danger.
@immutable
class SplitTokens extends ThemeExtension<SplitTokens> {
  const SplitTokens({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.nav,
    required this.border,
    required this.text,
    required this.text2,
    required this.text3,
    required this.disabled,
    required this.icon,
    required this.brand,
    required this.onBrand,
    required this.brandBright,
    required this.onBrandBright,
    required this.brandSoft,
    required this.pos,
    required this.neg,
    required this.negSoft,
    required this.danger,
    required this.dangerSolid,
    required this.dangerSoft,
    required this.scrim,
  });

  final Color bg; // screen background
  final Color surface; // cards, sheets, dialogs
  final Color surface2; // dividers, pressed rows, category icon tiles
  final Color nav; // bottom nav bar
  final Color border; // card and row borders
  final Color text; // main text, titles
  final Color text2; // secondary text, labels
  final Color text3; // hints, inactive tabs, settled-up groups
  final Color disabled; // disabled buttons and fields
  final Color icon; // default icon color
  final Color brand; // buttons, links, active tab, toggles
  final Color onBrand; // text and icons on brand fills
  final Color brandBright; // FAB, small accents only; never text
  final Color onBrandBright; // text and icons on the FAB
  final Color brandSoft; // selected rows, active chips, balance box
  final Color pos; // "owes you" / positive amounts
  final Color neg; // "you owe" / negative amounts
  final Color negSoft; // background behind "you owe" highlights
  final Color danger; // delete and reset text and icons
  final Color dangerSolid; // delete button fill (white text)
  final Color dangerSoft; // delete warning backgrounds
  final Color scrim; // behind dialogs and sheets

  static const light = SplitTokens(
    bg: Color(0xFFF8FAF9),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF1F5F3),
    nav: Color(0xFFFFFFFF),
    border: Color(0xFFE3E8E6),
    text: Color(0xFF0F1A15),
    text2: Color(0xFF5B6762),
    text3: Color(0xFF808A86),
    disabled: Color(0xFFB8C0BC),
    icon: Color(0xFF4A5550),
    brand: Color(0xFF0B8457),
    onBrand: Color(0xFFFFFFFF),
    brandBright: Color(0xFF22C55E),
    onBrandBright: Color(0xFF062B1C),
    brandSoft: Color(0xFFE3F6EC),
    pos: Color(0xFF0B8457),
    neg: Color(0xFFC2410C),
    negSoft: Color(0xFFFDEEE6),
    danger: Color(0xFFDC2626),
    dangerSolid: Color(0xFFDC2626),
    dangerSoft: Color(0xFFFDECEC),
    scrim: Color(0x660F1A15), // rgba(15,26,21,0.40)
  );

  static const dark = SplitTokens(
    bg: Color(0xFF14171A),
    surface: Color(0xFF1C2024),
    surface2: Color(0xFF252A2E),
    nav: Color(0xFF1C2024),
    border: Color(0xFF30363A),
    text: Color(0xFFF3F5F4),
    text2: Color(0xFFA3ACA9),
    text3: Color(0xFF7E8784),
    disabled: Color(0xFF4A5054),
    icon: Color(0xFFB9C0BD),
    brand: Color(0xFF34D399),
    onBrand: Color(0xFF062B1C),
    brandBright: Color(0xFF34D399),
    onBrandBright: Color(0xFF062B1C),
    brandSoft: Color(0xFF173327),
    pos: Color(0xFF4ADE80),
    neg: Color(0xFFFB923C),
    negSoft: Color(0xFF3A2416),
    danger: Color(0xFFF87171),
    dangerSolid: Color(0xFFB91C1C),
    dangerSoft: Color(0xFF3A1C1C),
    scrim: Color(0x99000000), // rgba(0,0,0,0.60)
  );

  // Avatar / group / thumbnail hues; same in both modes, white text on top.
  static const avGreen = Color(0xFF16A36A);
  static const avBlue = Color(0xFF3B82C4);
  static const avAmber = Color(0xFFD08A2E);
  static const avRose = Color(0xFFC2557A);
  static const avViolet = Color(0xFF7C5CC4);
  static const avTeal = Color(0xFF0E9AA7);
  static const avCoral = Color(0xFFD9603B);
  static const avSlate = Color(0xFF5B7083);

  static const avatarPalette = <Color>[
    avGreen,
    avBlue,
    avAmber,
    avRose,
    avViolet,
    avTeal,
    avCoral,
    avSlate,
  ];

  /// Text and icons on avatar-palette fills.
  static const onAvatar = Color(0xFFFFFFFF);

  /// Text on a [dangerSolid] fill.
  static const onDangerSolid = Color(0xFFFFFFFF);

  @override
  SplitTokens copyWith({
    Color? bg,
    Color? surface,
    Color? surface2,
    Color? nav,
    Color? border,
    Color? text,
    Color? text2,
    Color? text3,
    Color? disabled,
    Color? icon,
    Color? brand,
    Color? onBrand,
    Color? brandBright,
    Color? onBrandBright,
    Color? brandSoft,
    Color? pos,
    Color? neg,
    Color? negSoft,
    Color? danger,
    Color? dangerSolid,
    Color? dangerSoft,
    Color? scrim,
  }) =>
      SplitTokens(
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        surface2: surface2 ?? this.surface2,
        nav: nav ?? this.nav,
        border: border ?? this.border,
        text: text ?? this.text,
        text2: text2 ?? this.text2,
        text3: text3 ?? this.text3,
        disabled: disabled ?? this.disabled,
        icon: icon ?? this.icon,
        brand: brand ?? this.brand,
        onBrand: onBrand ?? this.onBrand,
        brandBright: brandBright ?? this.brandBright,
        onBrandBright: onBrandBright ?? this.onBrandBright,
        brandSoft: brandSoft ?? this.brandSoft,
        pos: pos ?? this.pos,
        neg: neg ?? this.neg,
        negSoft: negSoft ?? this.negSoft,
        danger: danger ?? this.danger,
        dangerSolid: dangerSolid ?? this.dangerSolid,
        dangerSoft: dangerSoft ?? this.dangerSoft,
        scrim: scrim ?? this.scrim,
      );

  @override
  SplitTokens lerp(SplitTokens? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SplitTokens(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surface2: l(surface2, other.surface2),
      nav: l(nav, other.nav),
      border: l(border, other.border),
      text: l(text, other.text),
      text2: l(text2, other.text2),
      text3: l(text3, other.text3),
      disabled: l(disabled, other.disabled),
      icon: l(icon, other.icon),
      brand: l(brand, other.brand),
      onBrand: l(onBrand, other.onBrand),
      brandBright: l(brandBright, other.brandBright),
      onBrandBright: l(onBrandBright, other.onBrandBright),
      brandSoft: l(brandSoft, other.brandSoft),
      pos: l(pos, other.pos),
      neg: l(neg, other.neg),
      negSoft: l(negSoft, other.negSoft),
      danger: l(danger, other.danger),
      dangerSolid: l(dangerSolid, other.dangerSolid),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      scrim: l(scrim, other.scrim),
    );
  }
}

/// Corner radii.
abstract final class SplitRadius {
  static const card = 16.0;
  static const input = 14.0;
  static const chip = 18.0;
  static const sheet = 24.0;
  static const button = 22.0; // pill button
}

extension SplitTokensX on BuildContext {
  SplitTokens get tokens =>
      Theme.of(this).extension<SplitTokens>() ?? SplitTokens.light;
}

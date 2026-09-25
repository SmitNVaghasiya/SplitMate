import 'package:flutter/material.dart';

// Palette sampled from the Splitwise dark theme reference screenshots.
abstract final class AppColors {
  static const canvas = Color(0xFF212224);
  static const surface = Color(0xFF2A2B2E);
  static const surfaceElevated = Color(0xFF323337);
  static const border = Color(0xFF3A3B3F);

  static const owedText = Color(0xFFACE4D4);
  static const brand = Color(0xFF1CC09C);
  static const fab = Color(0xFF18A582);

  static const oweText = Color(0xFFF89064);
  static const settleUp = Color(0xFFD44408);

  static const textPrimary = Color(0xFFFCFCFC);
  static const textSecondary = Color(0xFFB8C0C8);
  static const textMuted = Color(0xFF8C8C90);

  static const categoryBlue = Color(0xFF38BDF8);
  static const categoryPurple = Color(0xFFA855F7);
  static const categoryAmber = Color(0xFFFBBF24);
  static const categoryPink = Color(0xFFF43F5E);

  // Generated group thumbnail base colors (Groups tab, GroupThumbnail).
  // The same group id always maps to the same index, so its thumbnail is stable.
  static const thumbnailPalette = <Color>[
    Color(0xFFF97316), // orange
    Color(0xFF1E3A8A), // navy
    Color(0xFF0D9488), // teal
    Color(0xFF7C3AED), // purple
    Color(0xFFDB2777), // pink
    Color(0xFF2563EB), // blue
    Color(0xFFD97706), // amber
    Color(0xFF16A34A), // green
  ];

  // Fixed palette for the Non-group expenses row's thumbnail (teal/green base
  // with an orange/purple triangle mix).
  static const nonGroupThumbnailBase = Color(0xFF0D9488);
  static const nonGroupThumbnailAccentA = Color(0xFFF97316);
  static const nonGroupThumbnailAccentB = Color(0xFF7C3AED);
}

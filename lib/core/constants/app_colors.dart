import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Imperial Royal Maroon & Heritage Gold Palette
  static const Color primaryMaroon = Color(0xFF7A1414);
  static const Color primaryDarkMaroon = Color(0xFF470808);
  static const Color velvetBurgundy = Color(0xFF5D0D12);
  static const Color maroonBright = Color(0xFFA01E24);

  // Warm Silk Ivory & Cream Surfaces
  static const Color backgroundWarm = Color(0xFFFFF8EC);
  static const Color surfaceCream = Color(0xFFFFFBF2);
  static const Color creamCard = Color(0xFFFFFBF2);
  static const Color surfaceWhite = Color(0xFFFFFFFF);

  // Royal Gold & Heritage Borders
  static const Color accentGold = Color(0xFFC8963E);
  static const Color goldBorder = Color(0xFFE6C87A);
  static const Color goldLight = Color(0xFFFFF6D6);
  static const Color goldBright = Color(0xFFD4AF37);
  static const Color goldDeep = Color(0xFF9E7728);
  static const Color divyaTejHalo = Color(0xFFFFC15E);
  static const Color kesarGlow = Color(0xFFE68A00);
  static const Color bevelHighlight = Color(0xFFFFFFFF);
  static const Color bevelShadow = Color(0xFFE6C87A);

  // Colorful Royal Jewel Accents
  static const Color secondarySaffron = Color(0xFFD97724);
  static const Color forestGreen = Color(0xFF124534);
  static const Color royalEmerald = Color(0xFF1B6B4A);
  static const Color royalSapphire = Color(0xFF1E4D8C);
  static const Color peacockTeal = Color(0xFF0E6B6B);
  static const Color lotusPink = Color(0xFFB83258);

  static const List<Color> goldMetallicGradient = [
    Color(0xFFFFF6CC),
    Color(0xFFF5CC68),
    accentGold,
    goldDeep,
  ];

  static const List<Color> maroonRoyalGradient = [
    maroonBright,
    primaryMaroon,
    primaryDarkMaroon,
  ];

  static const List<Color> royalIvoryCardGradient = [
    Color(0xFFFFFFFF),
    Color(0xFFFFFFFF),
    Color(0xFFFAFAFC),
  ];

  static const List<Color> colorfulFestivalGradient = [
    Color(0xFFD97724),
    Color(0xFFF0C663),
    Color(0xFFB83258),
    Color(0xFF7A1414),
  ];

  // Text Crisp Apple Charcoal
  static const Color textPrimary = Color(0xFF1C1C1E);
  static const Color textSecondary = Color(0xFF6E6E73);
  static const Color borderSoft = Color(0xFFE5E5EA);

  // Semantic Status
  static const Color successGreen = Color(0xFF2E7D32);
  static const Color errorRed = Color(0xFFC62828);
  static const Color warningOrange = Color(0xFFE65100);

  // Sample E Midnight Obsidian Dark Luxury Palette
  static const Color darkCanvas = Color(0xFF0B0F19);
  static const Color darkCard = Color(0xFF151C2F);
  static const Color darkBorder = Color(0xFF25314D);
  static const Color darkTextPrimary = Color(0xFFF3F6FC);
  static const Color darkTextSecondary = Color(0xFF9AA5BD);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
  static Color canvasBg(BuildContext context) =>
      isDark(context) ? darkCanvas : backgroundWarm;
  static Color cardBg(BuildContext context) =>
      isDark(context) ? darkCard : surfaceWhite;
  static Color cardBorder(BuildContext context) =>
      isDark(context) ? darkBorder : const Color(0xFFEAEAEF);
  static Color textMain(BuildContext context) =>
      isDark(context) ? darkTextPrimary : textPrimary;
  static Color textMuted(BuildContext context) =>
      isDark(context) ? darkTextSecondary : textSecondary;
}

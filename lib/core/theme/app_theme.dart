import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/app_colors.dart';

class RoyalFonts {
  RoyalFonts._();

  /// Sculpted, high-legibility Royal Gujarati Display font (Baloo Bhai 2)
  /// with calligraphic curves and bold heritage presence.
  static TextStyle display({
    double fontSize = 18,
    FontWeight fontWeight = FontWeight.bold,
    Color? color,
    double letterSpacing = 0.25,
    double height = 1.25,
    List<Shadow>? shadows,
  }) {
    return GoogleFonts.balooBhai2(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      shadows: shadows,
    );
  }

  /// Crisp, large-x-height Gujarati body font (Noto Sans Gujarati).
  static TextStyle body({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double height = 1.35,
  }) {
    return GoogleFonts.notoSansGujarati(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primaryMaroon,
      primary: AppColors.primaryMaroon,
      secondary: AppColors.accentGold,
      tertiary: AppColors.royalEmerald,
      surface: AppColors.surfaceWhite,
      error: AppColors.errorRed,
    );

    final baseTheme = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
    );

    final baseTextTheme = GoogleFonts.notoSansGujaratiTextTheme(
      baseTheme.textTheme,
    ).copyWith(
      displayLarge: RoyalFonts.display(fontSize: 28, fontWeight: FontWeight.w800),
      displayMedium: RoyalFonts.display(fontSize: 24, fontWeight: FontWeight.w800),
      headlineMedium: RoyalFonts.display(fontSize: 21, fontWeight: FontWeight.w700),
      headlineSmall: RoyalFonts.display(fontSize: 19, fontWeight: FontWeight.w700),
      titleLarge: RoyalFonts.display(fontSize: 19, fontWeight: FontWeight.w700),
      titleMedium: RoyalFonts.display(fontSize: 16.5, fontWeight: FontWeight.w700),
      titleSmall: RoyalFonts.display(fontSize: 15, fontWeight: FontWeight.w700),
      bodyLarge: RoyalFonts.body(fontSize: 16, fontWeight: FontWeight.w500),
      bodyMedium: RoyalFonts.body(fontSize: 14.5, fontWeight: FontWeight.w500),
      bodySmall: RoyalFonts.body(fontSize: 13, fontWeight: FontWeight.w500),
      labelLarge: RoyalFonts.display(fontSize: 15, fontWeight: FontWeight.w700),
    ).apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.primaryDarkMaroon,
    );

    return baseTheme.copyWith(
      textTheme: baseTextTheme,
      primaryTextTheme: GoogleFonts.balooBhai2TextTheme(
        baseTheme.primaryTextTheme,
      ).apply(
        bodyColor: AppColors.goldLight,
        displayColor: AppColors.goldLight,
      ),
      scaffoldBackgroundColor: AppColors.backgroundWarm,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.primaryMaroon,
        foregroundColor: AppColors.goldLight,
        elevation: 8,
        shadowColor: AppColors.primaryDarkMaroon,
        scrolledUnderElevation: 6,
        centerTitle: true,
        titleTextStyle: RoyalFonts.display(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: AppColors.goldLight,
          letterSpacing: 0.4,
          shadows: const [
            Shadow(
              color: Color(0xCC2A0404),
              offset: Offset(0, 2),
              blurRadius: 4,
            ),
          ],
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surfaceCream,
        elevation: 4,
        shadowColor: AppColors.goldDeep.withValues(alpha: 0.22),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(
            color: AppColors.goldBorder,
            width: 1.3,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceCream,
        elevation: 12,
        shadowColor: AppColors.primaryDarkMaroon.withValues(alpha: 0.28),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.goldBright, width: 1.5),
        ),
        titleTextStyle: RoyalFonts.display(
          fontSize: 19,
          fontWeight: FontWeight.bold,
          color: AppColors.primaryMaroon,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surfaceCream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          side: BorderSide(color: AppColors.goldBright, width: 1.3),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primaryMaroon,
        foregroundColor: AppColors.goldLight,
        elevation: 8,
        extendedTextStyle: RoyalFonts.display(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: AppColors.goldLight,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.goldBright, width: 1.6),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _Royal3DPageTransitionsBuilder(),
          TargetPlatform.iOS: _Royal3DPageTransitionsBuilder(),
        },
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.primaryMaroon.withValues(alpha: 0.12),
        elevation: 0,
        shadowColor: Colors.transparent,
        labelStyle: RoyalFonts.body(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: const BorderSide(color: AppColors.goldBorder, width: 1.0),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryMaroon,
          foregroundColor: Colors.white,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: RoyalFonts.display(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primaryMaroon,
          elevation: 0,
          shadowColor: Colors.transparent,
          side: const BorderSide(color: Color(0xFFDCDCE0), width: 1.1),
          minimumSize: const Size(double.infinity, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: RoyalFonts.display(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        labelStyle: RoyalFonts.body(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppColors.textSecondary,
        ),
        hintStyle: RoyalFonts.body(
          fontSize: 14,
          color: AppColors.textSecondary,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE5E5EA), width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE5E5EA), width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primaryMaroon, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.errorRed, width: 1.2),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.primaryDarkMaroon,
        elevation: 12,
        shadowColor: AppColors.primaryDarkMaroon.withValues(alpha: 0.6),
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.goldBright.withValues(alpha: 0.28),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.goldBright, width: 1.5),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return RoyalFonts.display(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: AppColors.goldLight,
            );
          }
          return RoyalFonts.body(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.goldLight.withValues(alpha: 0.74),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: AppColors.goldLight, size: 25);
          }
          return IconThemeData(
            color: AppColors.goldLight.withValues(alpha: 0.74),
            size: 22,
          );
        }),
      ),
    );
  }

  static ThemeData get darkTheme {
    final baseTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryMaroon,
        brightness: Brightness.dark,
        primary: AppColors.goldBright,
        secondary: AppColors.secondarySaffron,
        surface: AppColors.darkCard,
      ),
    );

    final baseTextTheme = GoogleFonts.notoSansGujaratiTextTheme(
      baseTheme.textTheme,
    ).copyWith(
      displayLarge: RoyalFonts.display(fontSize: 28, fontWeight: FontWeight.w800),
      displayMedium: RoyalFonts.display(fontSize: 24, fontWeight: FontWeight.w800),
      headlineMedium: RoyalFonts.display(fontSize: 21, fontWeight: FontWeight.w700),
      headlineSmall: RoyalFonts.display(fontSize: 19, fontWeight: FontWeight.w700),
      titleLarge: RoyalFonts.display(fontSize: 19, fontWeight: FontWeight.w700),
      titleMedium: RoyalFonts.display(fontSize: 16.5, fontWeight: FontWeight.w700),
      titleSmall: RoyalFonts.display(fontSize: 15, fontWeight: FontWeight.w700),
      bodyLarge: RoyalFonts.body(fontSize: 16, fontWeight: FontWeight.w500),
      bodyMedium: RoyalFonts.body(fontSize: 14.5, fontWeight: FontWeight.w500),
      bodySmall: RoyalFonts.body(fontSize: 13, fontWeight: FontWeight.w500),
      labelLarge: RoyalFonts.display(fontSize: 15, fontWeight: FontWeight.w700),
    ).apply(
      bodyColor: AppColors.darkTextPrimary,
      displayColor: AppColors.darkTextPrimary,
    );

    return baseTheme.copyWith(
      textTheme: baseTextTheme,
      scaffoldBackgroundColor: AppColors.darkCanvas,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.darkCard,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: RoyalFonts.display(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkCard,
        elevation: 14,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppColors.darkBorder, width: 1.2),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _Royal3DPageTransitionsBuilder(),
          TargetPlatform.iOS: _Royal3DPageTransitionsBuilder(),
        },
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.goldBright, width: 1.6),
        ),
      ),
    );
  }
}

class _Royal3DPageTransitionsBuilder extends PageTransitionsBuilder {
  const _Royal3DPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final slideIn = Tween<Offset>(
      begin: const Offset(0.14, 0.02),
      end: Offset.zero,
    ).animate(curved);
    final scaleIn = Tween<double>(begin: 0.95, end: 1.0).animate(curved);
    final scaleOut = Tween<double>(begin: 1.0, end: 0.97).animate(
      CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOut),
    );

    return ScaleTransition(
      scale: scaleOut,
      child: FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: slideIn,
          child: ScaleTransition(
            scale: scaleIn,
            child: child,
          ),
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    final baseTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryMaroon,
        brightness: Brightness.dark,
        primary: AppColors.goldBright,
        secondary: AppColors.secondarySaffron,
        surface: AppColors.darkCard,
      ),
    );

    final baseTextTheme = GoogleFonts.notoSansGujaratiTextTheme(
      baseTheme.textTheme,
    ).copyWith(
      displayLarge: RoyalFonts.display(fontSize: 28, fontWeight: FontWeight.w800),
      displayMedium: RoyalFonts.display(fontSize: 24, fontWeight: FontWeight.w800),
      headlineMedium: RoyalFonts.display(fontSize: 21, fontWeight: FontWeight.w700),
      headlineSmall: RoyalFonts.display(fontSize: 19, fontWeight: FontWeight.w700),
      titleLarge: RoyalFonts.display(fontSize: 19, fontWeight: FontWeight.w700),
      titleMedium: RoyalFonts.display(fontSize: 16.5, fontWeight: FontWeight.w700),
      titleSmall: RoyalFonts.display(fontSize: 15, fontWeight: FontWeight.w700),
      bodyLarge: RoyalFonts.body(fontSize: 16, fontWeight: FontWeight.w500),
      bodyMedium: RoyalFonts.body(fontSize: 14.5, fontWeight: FontWeight.w500),
      bodySmall: RoyalFonts.body(fontSize: 13, fontWeight: FontWeight.w500),
      labelLarge: RoyalFonts.display(fontSize: 15, fontWeight: FontWeight.w700),
    ).apply(
      bodyColor: AppColors.darkTextPrimary,
      displayColor: AppColors.darkTextPrimary,
    );

    return baseTheme.copyWith(
      textTheme: baseTextTheme,
      scaffoldBackgroundColor: AppColors.darkCanvas,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.darkCard,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: RoyalFonts.display(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkCard,
        elevation: 14,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppColors.darkBorder, width: 1.2),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _Royal3DPageTransitionsBuilder(),
          TargetPlatform.iOS: _Royal3DPageTransitionsBuilder(),
        },
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.goldBright, width: 1.6),
        ),
      ),
    );
  }
}

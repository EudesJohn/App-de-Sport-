/// Palette NutriSnap prélevée sur le logo : vert, blanc et orange.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CouleursNutriSnap {
  const CouleursNutriSnap._();

  static const Color vertLogo = Color(0xFF227E4A);
  static const Color vertSombre = Color(0xFF185A36);
  static const Color vertVif = Color(0xFF36A45F);
  static const Color orangeLogo = Color(0xFFFE9802);
  static const Color orangeSombre = Color(0xFF80510A);
  static const Color fond = Color(0xFFF6FAF7);
  static const Color blanc = Color(0xFFFFFFFF);
  static const Color vertPale = Color(0xFFE8F3EB);
  static const Color orangePale = Color(0xFFFFF1D9);
  static const Color texte = Color(0xFF183326);
  static const Color texteSecondaire = Color(0xFF596B60);
  static const Color bordure = Color(0xFFDCE9DF);
  static const Color erreur = Color(0xFFB3261E);
}

class AppTheme {
  const AppTheme._();

  static ThemeData clair() {
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: CouleursNutriSnap.fond,
      visualDensity: VisualDensity.standard,
    );
    final schema = base.colorScheme.copyWith(
      primary: CouleursNutriSnap.vertLogo,
      onPrimary: Colors.white,
      primaryContainer: CouleursNutriSnap.vertPale,
      onPrimaryContainer: CouleursNutriSnap.vertSombre,
      secondary: CouleursNutriSnap.vertSombre,
      onSecondary: Colors.white,
      secondaryContainer: CouleursNutriSnap.vertPale,
      onSecondaryContainer: CouleursNutriSnap.vertSombre,
      tertiary: CouleursNutriSnap.orangeSombre,
      onTertiary: Colors.white,
      tertiaryContainer: CouleursNutriSnap.orangePale,
      onTertiaryContainer: CouleursNutriSnap.texte,
      error: CouleursNutriSnap.erreur,
      onError: Colors.white,
      errorContainer: const Color(0xFFF9DEDC),
      onErrorContainer: const Color(0xFF410E0B),
      surface: CouleursNutriSnap.blanc,
      onSurface: CouleursNutriSnap.texte,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: CouleursNutriSnap.blanc,
      surfaceContainer: CouleursNutriSnap.fond,
      surfaceContainerHigh: CouleursNutriSnap.vertPale,
      surfaceContainerHighest: const Color(0xFFD7E9DC),
      onSurfaceVariant: CouleursNutriSnap.texteSecondaire,
      outline: const Color(0xFFB9CCBE),
      outlineVariant: CouleursNutriSnap.bordure,
      inverseSurface: CouleursNutriSnap.vertSombre,
      onInverseSurface: Colors.white,
      inversePrimary: const Color(0xFF9BD1AA),
      shadow: const Color(0x1A183326),
      scrim: Colors.black54,
    );

    return base.copyWith(
      colorScheme: schema,
      textTheme: _texte(base.textTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: CouleursNutriSnap.texte,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: CouleursNutriSnap.fond,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: CouleursNutriSnap.texte,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: CouleursNutriSnap.blanc,
        shadowColor: CouleursNutriSnap.vertSombre.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: CouleursNutriSnap.vertSombre,
        contentTextStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: CouleursNutriSnap.vertLogo,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 52),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: CouleursNutriSnap.vertSombre,
          minimumSize: const Size(0, 52),
          shape: const StadiumBorder(),
          side: const BorderSide(color: CouleursNutriSnap.bordure),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: CouleursNutriSnap.vertSombre,
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: CouleursNutriSnap.blanc,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        hintStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: CouleursNutriSnap.texteSecondaire,
        ),
        prefixIconColor: CouleursNutriSnap.texteSecondaire,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: CouleursNutriSnap.bordure),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: CouleursNutriSnap.bordure),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: CouleursNutriSnap.vertLogo,
            width: 1.6,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(),
        side: const BorderSide(color: CouleursNutriSnap.bordure),
        backgroundColor: CouleursNutriSnap.blanc,
        selectedColor: CouleursNutriSnap.vertLogo,
        labelStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontWeight: FontWeight.w600,
          color: CouleursNutriSnap.texte,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: 'Roboto',
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: CouleursNutriSnap.blanc,
        surfaceTintColor: Colors.transparent,
        indicatorColor: CouleursNutriSnap.vertPale,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (etats) => TextStyle(
            fontFamily: 'Roboto',
            fontSize: 12,
            fontWeight: etats.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: etats.contains(WidgetState.selected)
                ? CouleursNutriSnap.vertSombre
                : CouleursNutriSnap.texteSecondaire,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (etats) => IconThemeData(
            color: etats.contains(WidgetState.selected)
                ? CouleursNutriSnap.vertLogo
                : CouleursNutriSnap.texteSecondaire,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: CouleursNutriSnap.blanc,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        extendedTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        backgroundColor: CouleursNutriSnap.vertLogo,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: StadiumBorder(),
      ),
      dividerTheme: const DividerThemeData(
        color: CouleursNutriSnap.bordure,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: CouleursNutriSnap.texteSecondaire,
        contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: CouleursNutriSnap.vertLogo,
        linearTrackColor: CouleursNutriSnap.vertPale,
        linearMinHeight: 10,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (etats) => etats.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (etats) => etats.contains(WidgetState.selected)
              ? CouleursNutriSnap.vertLogo
              : null,
        ),
      ),
    );
  }

  static TextTheme _texte(TextTheme base) => base.copyWith(
    displaySmall: base.displaySmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -1,
    ),
    headlineMedium: base.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.8,
    ),
    headlineSmall: base.headlineSmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
    ),
    titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    bodyLarge: base.bodyLarge?.copyWith(height: 1.4),
    bodyMedium: base.bodyMedium?.copyWith(height: 1.4),
  );
}

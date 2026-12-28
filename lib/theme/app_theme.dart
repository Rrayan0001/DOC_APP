import 'package:flutter/material.dart';

/// Core **Riptide** color palette (from Image 1) adapted into a crisp
/// pixel-art UI system (inspired by Image 2).
///
/// Anchors:
///   - [ice]   `#D8F5F3` — luminous ice-cyan highlight
///   - [sky]   `#3EA3E1` — bright sky-cerulean primary accent
///   - [ocean] `#2475C4` — rich ocean cobalt
///   - [royal] `#1A5CAC` — deep royal blue
///   - [abyss] `#080D14` — midnight navy-black base
class RiptideColors {
  RiptideColors._();

  // Exact Riptide palette anchors
  static const ice = Color(0xFFD8F5F3);
  static const sky = Color(0xFF3EA3E1);
  static const ocean = Color(0xFF2475C4);
  static const royal = Color(0xFF1A5CAC);
  static const abyss = Color(0xFF080D14);

  // Derived dark surfaces (blended strictly from abyss -> royal)
  static const darkCanvas = abyss; // #080D14
  static const darkSurface = Color(0xFF0D1622);
  static const darkSurfaceAlt = Color(0xFF132235);
  static const darkBorder = Color(0xFF2B6EA8);
  static const darkHairline = Color(0xFF1B334D);
  static const darkText = ice; // #D8F5F3
  static const darkMuted = Color(0xFF7CB6D9);
  static const darkFaint = Color(0xFF4C7A9A);

  // Derived light surfaces (crisp icy paper from ice -> abyss)
  static const lightCanvas = Color(0xFFECF7F7);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceAlt = ice;
  static const lightBorder = abyss;
  static const lightHairline = Color(0xFFB7DCE6);
  static const lightText = abyss;
  static const lightMuted = royal;
  static const lightFaint = Color(0xFF4A7396);

  // Status accents harmonized with Riptide
  static const mint = Color(0xFF5CE1B8); // scanned / success
  static const coral = Color(0xFFFF5E6C); // destructive / error / alert

  // Category colors (all within the Riptide family)
  static const categoryColors = <String, Color>{
    'Cards': sky,
    'ID': ice,
    'Tax': ocean,
    'Education': royal,
    'Vehicle': Color(0xFF66C5E8),
    'Other': Color(0xFF335B7D),
  };

  /// Foreground text/icon color with strong contrast on a given category chip.
  static Color onCategory(String category) {
    switch (category) {
      case 'Tax':
      case 'Education':
      case 'Other':
        return ice;
      default:
        return abyss;
    }
  }
}

/// Backward-compatible alias so legacy references pick up the Riptide palette.
class BrutalColors {
  static const background = RiptideColors.lightCanvas;
  static const darkBackground = RiptideColors.darkCanvas;
  static const darkSurface = RiptideColors.darkSurface;
  static const darkSurfaceAlt = RiptideColors.darkSurfaceAlt;
  static const darkBorder = RiptideColors.darkBorder;
  static const darkText = RiptideColors.darkText;
  static const darkMuted = RiptideColors.darkMuted;

  // Remapped legacy accent names -> Riptide equivalents
  static const yellow = RiptideColors.sky;
  static const black = RiptideColors.abyss;
  static const white = RiptideColors.lightSurface;
  static const coral = RiptideColors.coral;
  static const lime = RiptideColors.ice;
  static const blue = RiptideColors.ocean;
  static const orange = RiptideColors.ocean;
  static const purple = RiptideColors.royal;
  static const grey = RiptideColors.lightHairline;

  static const categoryColors = RiptideColors.categoryColors;
}

/// Semantic pixel-art palette extension read via `context.palette`.
@immutable
class BrutalPalette extends ThemeExtension<BrutalPalette> {
  const BrutalPalette({
    required this.ink,
    required this.surface,
    required this.surfaceAlt,
    required this.canvas,
    required this.muted,
    required this.faint,
    required this.hairline,
    required this.shadow,
    required this.accent,
    required this.accentDeep,
    required this.highlight,
    required this.onAccent,
    required this.onHighlight,
    required this.border,
    required this.success,
    required this.danger,
  });

  /// Primary readable text & strong structural accents.
  final Color ink;

  /// Elevated card / panel background.
  final Color surface;

  /// Nested input / chip surface.
  final Color surfaceAlt;

  /// Page background behind cards.
  final Color canvas;

  /// Secondary text.
  final Color muted;

  /// Tertiary text, placeholders, disabled labels.
  final Color faint;

  /// Inactive fills and subtle pixel separators.
  final Color hairline;

  /// Hard pixel-stepped drop shadow.
  final Color shadow;

  /// Primary Riptide accent (`#3EA3E1` sky blue).
  final Color accent;

  /// Deep Riptide structural blue (`#1A5CAC` royal / `#2475C4` ocean).
  final Color accentDeep;

  /// Luminous ice-cyan highlight (`#D8F5F3`).
  final Color highlight;

  /// High-contrast foreground drawn on top of [accent].
  final Color onAccent;

  /// High-contrast foreground drawn on top of [highlight].
  final Color onHighlight;

  /// Crisp pixel frame border color.
  final Color border;

  /// Success / verified status color.
  final Color success;

  /// Destructive / error status color.
  final Color danger;

  static const light = BrutalPalette(
    ink: RiptideColors.lightText,
    surface: RiptideColors.lightSurface,
    surfaceAlt: RiptideColors.lightSurfaceAlt,
    canvas: RiptideColors.lightCanvas,
    muted: RiptideColors.lightMuted,
    faint: RiptideColors.lightFaint,
    hairline: RiptideColors.lightHairline,
    shadow: RiptideColors.royal,
    accent: RiptideColors.sky,
    accentDeep: RiptideColors.royal,
    highlight: RiptideColors.ice,
    onAccent: RiptideColors.abyss,
    onHighlight: RiptideColors.abyss,
    border: RiptideColors.lightBorder,
    success: Color(0xFF0E8F6E),
    danger: Color(0xFFD63042),
  );

  static const dark = BrutalPalette(
    ink: RiptideColors.darkText,
    surface: RiptideColors.darkSurface,
    surfaceAlt: RiptideColors.darkSurfaceAlt,
    canvas: RiptideColors.darkCanvas,
    muted: RiptideColors.darkMuted,
    faint: RiptideColors.darkFaint,
    hairline: RiptideColors.darkHairline,
    shadow: Color(0xFF020408),
    accent: RiptideColors.sky,
    accentDeep: RiptideColors.royal,
    highlight: RiptideColors.ice,
    onAccent: RiptideColors.abyss,
    onHighlight: RiptideColors.abyss,
    border: RiptideColors.darkBorder,
    success: RiptideColors.mint,
    danger: RiptideColors.coral,
  );

  @override
  BrutalPalette copyWith({
    Color? ink,
    Color? surface,
    Color? surfaceAlt,
    Color? canvas,
    Color? muted,
    Color? faint,
    Color? hairline,
    Color? shadow,
    Color? accent,
    Color? accentDeep,
    Color? highlight,
    Color? onAccent,
    Color? onHighlight,
    Color? border,
    Color? success,
    Color? danger,
  }) {
    return BrutalPalette(
      ink: ink ?? this.ink,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      canvas: canvas ?? this.canvas,
      muted: muted ?? this.muted,
      faint: faint ?? this.faint,
      hairline: hairline ?? this.hairline,
      shadow: shadow ?? this.shadow,
      accent: accent ?? this.accent,
      accentDeep: accentDeep ?? this.accentDeep,
      highlight: highlight ?? this.highlight,
      onAccent: onAccent ?? this.onAccent,
      onHighlight: onHighlight ?? this.onHighlight,
      border: border ?? this.border,
      success: success ?? this.success,
      danger: danger ?? this.danger,
    );
  }

  @override
  BrutalPalette lerp(BrutalPalette? other, double t) {
    if (other == null) return this;
    return BrutalPalette(
      ink: Color.lerp(ink, other.ink, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      faint: Color.lerp(faint, other.faint, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentDeep: Color.lerp(accentDeep, other.accentDeep, t)!,
      highlight: Color.lerp(highlight, other.highlight, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      onHighlight: Color.lerp(onHighlight, other.onHighlight, t)!,
      border: Color.lerp(border, other.border, t)!,
      success: Color.lerp(success, other.success, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

extension BrutalPaletteContext on BuildContext {
  /// Semantic Riptide pixel palette for the current brightness.
  BrutalPalette get palette =>
      Theme.of(this).extension<BrutalPalette>() ?? BrutalPalette.dark;
}

class BrutalTheme {
  static const _pixelRadius = 4.0;

  static ThemeData light() {
    final p = BrutalPalette.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: RiptideColors.sky,
      primary: RiptideColors.royal,
      secondary: RiptideColors.sky,
      tertiary: RiptideColors.ice,
      surface: p.surface,
      error: p.danger,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: const [BrutalPalette.light],
      scaffoldBackgroundColor: p.canvas,
      fontFamily: 'Inter',
      textTheme: _textTheme(p),
      appBarTheme: AppBarTheme(
        backgroundColor: p.surface,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: p.ink,
          letterSpacing: 1.5,
        ),
        shape: Border(bottom: BorderSide(color: p.border, width: 2)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        indicatorColor: RiptideColors.sky,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: BorderSide(color: p.border, width: 2),
        ),
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.all(
          TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: p.ink,
            letterSpacing: 0.6,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (_) => IconThemeData(color: p.ink),
        ),
        elevation: 0,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.all(RiptideColors.sky),
          foregroundColor: WidgetStateProperty.all(RiptideColors.abyss),
          elevation: WidgetStateProperty.all(0),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_pixelRadius),
              side: BorderSide(color: p.border, width: 2),
            ),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.all(Colors.transparent),
          foregroundColor: WidgetStateProperty.all(RiptideColors.royal),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          borderSide: BorderSide(color: p.border, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          borderSide: BorderSide(color: p.border, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          borderSide: const BorderSide(color: RiptideColors.ocean, width: 2.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          borderSide: BorderSide(color: p.danger, width: 2),
        ),
        labelStyle: TextStyle(fontFamily: 'Inter', color: p.muted),
        hintStyle: TextStyle(fontFamily: 'Inter', color: p.faint),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: BorderSide(color: p.border, width: 2),
        ),
        margin: EdgeInsets.zero,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: RiptideColors.abyss,
        contentTextStyle: const TextStyle(
          fontFamily: 'Inter',
          color: RiptideColors.ice,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: RiptideColors.sky,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: const BorderSide(color: RiptideColors.sky, width: 1.5),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: RiptideColors.sky,
        foregroundColor: RiptideColors.abyss,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: BorderSide(color: p.border, width: 2),
        ),
      ),
      dividerTheme: DividerThemeData(color: p.hairline, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: BorderSide(color: p.border, width: 2),
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        contentTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          color: p.ink,
        ),
      ),
    );
  }

  static ThemeData dark() {
    final p = BrutalPalette.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: RiptideColors.sky,
      primary: RiptideColors.sky,
      secondary: RiptideColors.ocean,
      tertiary: RiptideColors.ice,
      surface: p.surface,
      error: p.danger,
      brightness: Brightness.dark,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: const [BrutalPalette.dark],
      scaffoldBackgroundColor: p.canvas,
      fontFamily: 'Inter',
      textTheme: _textTheme(p),
      appBarTheme: AppBarTheme(
        backgroundColor: p.surface,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: p.ink,
          letterSpacing: 1.5,
        ),
        shape: Border(bottom: BorderSide(color: p.border, width: 2)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        indicatorColor: RiptideColors.ocean,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: const BorderSide(color: RiptideColors.ice, width: 1.5),
        ),
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.all(
          TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: p.ink,
            letterSpacing: 0.6,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? RiptideColors.ice
                : p.muted,
          ),
        ),
        elevation: 0,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.all(RiptideColors.sky),
          foregroundColor: WidgetStateProperty.all(RiptideColors.abyss),
          elevation: WidgetStateProperty.all(0),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_pixelRadius),
              side: const BorderSide(color: RiptideColors.ice, width: 2),
            ),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.all(Colors.transparent),
          foregroundColor: WidgetStateProperty.all(RiptideColors.sky),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceAlt,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          borderSide: BorderSide(color: p.border, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          borderSide: BorderSide(color: p.border, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          borderSide: const BorderSide(color: RiptideColors.ice, width: 2),
        ),
        labelStyle: TextStyle(fontFamily: 'Inter', color: p.muted),
        hintStyle: TextStyle(fontFamily: 'Inter', color: p.faint),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: BorderSide(color: p.border, width: 2),
        ),
        margin: EdgeInsets.zero,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: RiptideColors.ocean,
        contentTextStyle: const TextStyle(
          fontFamily: 'Inter',
          color: RiptideColors.ice,
          fontWeight: FontWeight.w700,
        ),
        actionTextColor: RiptideColors.ice,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: const BorderSide(color: RiptideColors.ice, width: 1.5),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: RiptideColors.sky,
        foregroundColor: RiptideColors.abyss,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: const BorderSide(color: RiptideColors.ice, width: 2),
        ),
      ),
      dividerTheme: DividerThemeData(color: p.hairline, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_pixelRadius),
          side: BorderSide(color: p.border, width: 2),
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'Poppins',
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        contentTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          color: p.ink,
        ),
      ),
    );
  }

  static TextTheme _textTheme(BrutalPalette p) {
    return TextTheme(
      displaySmall: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: p.ink,
        letterSpacing: 1.2,
      ),
      headlineMedium: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: p.ink,
      ),
      titleLarge: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: p.ink,
      ),
      titleMedium: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: p.ink,
      ),
      titleSmall: TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: p.ink,
      ),
      bodyLarge: TextStyle(fontFamily: 'Inter', fontSize: 16, color: p.ink),
      bodyMedium: TextStyle(fontFamily: 'Inter', fontSize: 14, color: p.ink),
      bodySmall: TextStyle(fontFamily: 'Inter', fontSize: 12, color: p.muted),
      labelMedium: TextStyle(
        fontFamily: 'Inter',
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
        color: p.muted,
      ),
    );
  }
}

class GovColors extends BrutalColors {
  static const navy = RiptideColors.royal;
  static const navyDeep = RiptideColors.abyss;
  static const navyLight = RiptideColors.ocean;
  static const cyan = RiptideColors.sky;
  static const cyanLight = RiptideColors.ice;
  static const surface = RiptideColors.lightCanvas;
  static const success = RiptideColors.mint;
  static const danger = RiptideColors.coral;
}

class GovTheme {
  static ThemeData light() => BrutalTheme.light();
  static ThemeData dark() => BrutalTheme.dark();
}

/// Global theme-mode notifier. Defaults to dark so the signature Riptide
/// midnight pixel theme is active on first launch.
final ValueNotifier<ThemeMode> themeModeNotifier = ValueNotifier(
  ThemeMode.dark,
);

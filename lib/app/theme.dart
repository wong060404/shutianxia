import 'package:material_ui/material_ui.dart';

import '../domain/models/annotation.dart';
import '../domain/models/app_settings.dart';
import 'design_tokens.dart';

@immutable
class ReaderPalette {
  const ReaderPalette({
    required this.background,
    required this.surface,
    required this.border,
    required this.text,
    required this.secondaryText,
    required this.accent,
  });

  final Color background;
  final Color surface;
  final Color border;
  final Color text;
  final Color secondaryText;
  final Color accent;
}

ThemeData buildAppTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;

  final canvas = isDark ? DesignTokens.nightCanvas : DesignTokens.paperCanvas;
  final surface = isDark
      ? DesignTokens.nightSurface
      : DesignTokens.paperSurface;
  final surfaceMuted = isDark
      ? DesignTokens.nightSurfaceMuted
      : DesignTokens.paperSurfaceMuted;
  final border = isDark ? DesignTokens.nightBorder : DesignTokens.paperBorder;
  final ink = isDark ? DesignTokens.nightInkPrimary : DesignTokens.inkPrimary;
  final secondaryInk = isDark
      ? DesignTokens.nightInkSecondary
      : DesignTokens.inkSecondary;
  final primary = isDark
      ? DesignTokens.nightVermilion
      : DesignTokens.vermilionSeal;
  final secondary = isDark
      ? DesignTokens.nightBronze
      : DesignTokens.antiqueBronze;
  final tertiary = isDark ? DesignTokens.nightCeladon : DesignTokens.celadonInk;

  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: primary,
    onPrimary: isDark ? const Color(0xFF1E100E) : const Color(0xFFFCFBF7),
    primaryContainer: isDark
        ? const Color(0xFF47211C)
        : const Color(0xFFF6E2DD),
    onPrimaryContainer: isDark
        ? const Color(0xFFFADAD4)
        : const Color(0xFF6B2219),
    secondary: secondary,
    onSecondary: isDark ? const Color(0xFF1F1810) : const Color(0xFFFCFBF7),
    secondaryContainer: isDark
        ? const Color(0xFF342B20)
        : const Color(0xFFF1E6D6),
    onSecondaryContainer: isDark
        ? const Color(0xFFEAD9C3)
        : const Color(0xFF533C23),
    tertiary: tertiary,
    onTertiary: isDark ? const Color(0xFF10201C) : const Color(0xFFFCFBF7),
    tertiaryContainer: isDark
        ? const Color(0xFF1F332E)
        : const Color(0xFFE0ECE8),
    onTertiaryContainer: isDark
        ? const Color(0xFFCFE4DD)
        : const Color(0xFF28463E),
    error: isDark ? const Color(0xFFEF8B7D) : const Color(0xFFB3261E),
    onError: isDark ? const Color(0xFF2B0A07) : const Color(0xFFFFFFFF),
    errorContainer: isDark ? const Color(0xFF4A1B16) : const Color(0xFFFCE8E6),
    onErrorContainer: isDark
        ? const Color(0xFFFCDAD6)
        : const Color(0xFF7B1913),
    surface: surface,
    onSurface: ink,
    surfaceContainerHighest: surfaceMuted,
    onSurfaceVariant: secondaryInk,
    outline: border,
    outlineVariant: border.withValues(alpha: 0.65),
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: ink,
    onInverseSurface: canvas,
    inversePrimary: primary,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: canvas,
    dividerColor: border,
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: ink,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
      ),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusCard),
        side: BorderSide(color: border, width: 1),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: colorScheme.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? primary : secondaryInk,
          letterSpacing: 0.3,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? primary : secondaryInk,
        );
      }),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: primary,
      unselectedLabelColor: secondaryInk,
      indicatorColor: primary,
      dividerColor: border,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        side: BorderSide(color: border, width: 1.1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: border)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
          ),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DesignTokens.radiusSheet),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: border),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surfaceMuted,
      selectedColor: colorScheme.primaryContainer,
      side: BorderSide(color: border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
      ),
    ),
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    textTheme: TextTheme(
      headlineSmall: TextStyle(
        color: ink,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        height: 1.35,
      ),
      titleLarge: TextStyle(
        color: ink,
        fontSize: 19,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
      ),
      titleMedium: TextStyle(
        color: ink,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
      ),
      titleSmall: TextStyle(
        color: secondaryInk,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
      ),
      bodyLarge: TextStyle(color: ink, fontSize: 15, height: 1.6),
      bodyMedium: TextStyle(color: ink, fontSize: 14, height: 1.55),
      bodySmall: TextStyle(color: secondaryInk, fontSize: 12, height: 1.45),
    ),
  );
}

ThemeMode themeModeFor(AppThemeMode mode) {
  return switch (mode) {
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.system => ThemeMode.system,
  };
}

/// High-contrast WCAG AAA (>= 7:1) reader palettes matching the Xuan-paper /
/// antique-parchment / bamboo-celadon / pine-ink design language.
ReaderPalette readerPaletteFor(ReaderTheme theme) {
  return switch (theme) {
    ReaderTheme.paper => const ReaderPalette(
      background: Color(0xFFF8F4EC),
      surface: Color(0xFFFCFBF7),
      border: Color(0xFFE6DFD3),
      text: Color(0xFF1F1C18),
      secondaryText: Color(0xFF6A6258),
      accent: DesignTokens.vermilionSeal,
    ),
    ReaderTheme.sepia => const ReaderPalette(
      background: Color(0xFFEFE3C8),
      surface: Color(0xFFF5EBD5),
      border: Color(0xFFDCCBA8),
      text: Color(0xFF2E2316),
      secondaryText: Color(0xFF6A563F),
      accent: Color(0xFF8F4A24),
    ),
    ReaderTheme.sage => const ReaderPalette(
      background: Color(0xFFE3ECE2),
      surface: Color(0xFFEDF3EC),
      border: Color(0xFFC8D7C8),
      text: Color(0xFF1A261E),
      secondaryText: Color(0xFF4B5E52),
      accent: DesignTokens.celadonInk,
    ),
    ReaderTheme.night => const ReaderPalette(
      background: Color(0xFF131416),
      surface: Color(0xFF1C1E21),
      border: Color(0xFF2C2F34),
      text: Color(0xFFDCD6CC),
      secondaryText: Color(0xFF98948D),
      accent: DesignTokens.nightVermilion,
    ),
  };
}

/// Translucent Eastern ink-wash background tint for inline book highlights.
Color highlightTintFor(HighlightColor color, ReaderTheme readerTheme) {
  final isNight = readerTheme == ReaderTheme.night;
  final base = highlightAccentFor(color, isNight: isNight);
  return base.withValues(alpha: isNight ? 0.30 : 0.20);
}

/// Solid ink accent color for highlight swatches and note indicators.
Color highlightAccentFor(HighlightColor color, {required bool isNight}) {
  return switch (color) {
    HighlightColor.vermilion =>
      isNight ? DesignTokens.nightVermilion : DesignTokens.vermilionSeal,
    HighlightColor.celadon =>
      isNight ? DesignTokens.nightCeladon : DesignTokens.celadonInk,
    HighlightColor.amber =>
      isNight ? DesignTokens.nightBronze : DesignTokens.antiqueBronze,
  };
}

/// Resolves real CJK font families, fallbacks, and weights for each built-in
/// [ReaderFont] preset (or a dynamically registered [customFontFamily]).
///
/// Explicitly prioritizes pre-installed iOS/macOS CJK families (`Songti TC`,
/// `Hiragino Mincho ProN`, `PingFang TC`, `Kaiti TC`, `Hiragino Maru Gothic ProN`,
/// `STFangsong`, `Heiti TC`) so every option renders visibly distinct Chinese
/// typography on iPhone without bloating the app bundle.
TextStyle readerFontPreviewStyleFor(
  ReaderFont font, {
  String? customFontFamily,
  double? fontSize,
  Color? color,
}) {
  if (customFontFamily != null && customFontFamily.trim().isNotEmpty) {
    return TextStyle(
      fontFamily: customFontFamily.trim(),
      fontFamilyFallback: const [
        'PingFang TC',
        'PingFang SC',
        'Noto Sans CJK TC',
        'sans-serif',
      ],
      fontSize: fontSize,
      color: color,
    );
  }

  return switch (font) {
    ReaderFont.serif => TextStyle(
      fontFamily: 'Songti TC',
      fontFamilyFallback: const [
        'Songti SC',
        'Hiragino Mincho ProN',
        'STSong',
        'Noto Serif CJK TC',
        'Noto Serif CJK SC',
        'Source Han Serif',
        'serif',
      ],
      fontSize: fontSize,
      color: color,
    ),
    ReaderFont.sans => TextStyle(
      fontFamily: 'PingFang TC',
      fontFamilyFallback: const [
        'PingFang SC',
        'Noto Sans CJK TC',
        'Noto Sans CJK SC',
        'sans-serif',
      ],
      fontSize: fontSize,
      color: color,
    ),
    ReaderFont.kai => TextStyle(
      fontFamily: 'Kaiti TC',
      fontFamilyFallback: const [
        'Kaiti SC',
        'STKaiti',
        'BiauKai',
        'DFKai-SB',
        'KaiTi',
        'Hiragino Mincho ProN',
        'serif',
      ],
      fontSize: fontSize,
      color: color,
    ),
    ReaderFont.rounded => TextStyle(
      fontFamily: 'Hiragino Maru Gothic ProN',
      fontFamilyFallback: const [
        'Yuanti TC',
        'Yuanti SC',
        'STYuanti',
        'PingFang TC',
        'PingFang SC',
        'sans-serif',
      ],
      fontSize: fontSize,
      color: color,
    ),
    ReaderFont.fangsong => TextStyle(
      fontFamily: 'STFangsong',
      fontFamilyFallback: const [
        'FangSong',
        'Songti TC',
        'Songti SC',
        'Hiragino Mincho ProN',
        'serif',
      ],
      fontWeight: FontWeight.w300,
      fontSize: fontSize,
      color: color,
    ),
    ReaderFont.heiti => TextStyle(
      fontFamily: 'Heiti TC',
      fontFamilyFallback: const [
        'Heiti SC',
        'Hiragino Sans',
        'PingFang TC',
        'PingFang SC',
        'sans-serif',
      ],
      fontWeight: FontWeight.w500,
      fontSize: fontSize,
      color: color,
    ),
    ReaderFont.system => TextStyle(fontSize: fontSize, color: color),
  };
}

TextStyle readerTextStyleFor(AppSettings settings, ReaderPalette palette) {
  final base = readerFontPreviewStyleFor(
    settings.readerFont,
    customFontFamily: settings.customFontFamily,
  );
  return base.copyWith(
    fontSize: settings.readerFontSize,
    height: settings.readerLineHeight,
    color: palette.text,
    letterSpacing: settings.readerLetterSpacing,
  );
}

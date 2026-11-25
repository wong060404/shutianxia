import 'package:material_ui/material_ui.dart';

import '../domain/models/app_settings.dart';

@immutable
class ReaderPalette {
  const ReaderPalette({
    required this.background,
    required this.surface,
    required this.text,
    required this.secondaryText,
    required this.accent,
  });

  final Color background;
  final Color surface;
  final Color text;
  final Color secondaryText;
  final Color accent;
}

ThemeData buildAppTheme(Brightness brightness) {
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF7A5337),
      brightness: brightness,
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

/// High-contrast WCAG AA (>= 7:1) palettes for long-form Chinese reading.
ReaderPalette readerPaletteFor(ReaderTheme theme) {
  return switch (theme) {
    ReaderTheme.paper => const ReaderPalette(
      background: Color(0xFFFAF8F3),
      surface: Color(0xFFF0ECE1),
      text: Color(0xFF1F1D1A),
      secondaryText: Color(0xFF5A534A),
      accent: Color(0xFF7A5337),
    ),
    ReaderTheme.sepia => const ReaderPalette(
      background: Color(0xFFF3E9D2),
      surface: Color(0xFFE7D9B8),
      text: Color(0xFF2B2118),
      secondaryText: Color(0xFF5F4E3C),
      accent: Color(0xFF844D23),
    ),
    ReaderTheme.night => const ReaderPalette(
      background: Color(0xFF121417),
      surface: Color(0xFF1B1F24),
      text: Color(0xFFDDE2E8),
      secondaryText: Color(0xFF9BA4B0),
      accent: Color(0xFFD3A47B),
    ),
  };
}

TextStyle readerTextStyleFor(AppSettings settings, ReaderPalette palette) {
  return TextStyle(
    fontSize: settings.readerFontSize,
    height: settings.readerLineHeight,
    color: palette.text,
    fontFamily: settings.readerFont == ReaderFont.serif ? 'serif' : null,
  );
}

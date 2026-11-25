import 'package:material_ui/material_ui.dart';

/// Single source of truth for ShuTianXia's "Contemporary Eastern Literary Studio"
/// (宣紙墨韻 · 現代東方書房) visual language.
abstract final class DesignTokens {
  // Light Mode — Xuan Paper (宣紙)
  static const Color paperCanvas = Color(0xFFF6F2EA);
  static const Color paperSurface = Color(0xFFFCFBF7);
  static const Color paperSurfaceMuted = Color(0xFFEDE7DC);
  static const Color paperBorder = Color(0xFFE4DCCF);
  static const Color inkPrimary = Color(0xFF1D1B18);
  static const Color inkSecondary = Color(0xFF6A6258);

  // Brand Accents
  static const Color vermilionSeal = Color(0xFFA63D2F);
  static const Color antiqueBronze = Color(0xFF8C6B48);
  static const Color celadonInk = Color(0xFF4A6B62);

  // Dark Mode — Pine Ink (松煙)
  static const Color nightCanvas = Color(0xFF141311);
  static const Color nightSurface = Color(0xFF1E1C19);
  static const Color nightSurfaceMuted = Color(0xFF292622);
  static const Color nightBorder = Color(0xFF34302A);
  static const Color nightInkPrimary = Color(0xFFEAE3D7);
  static const Color nightInkSecondary = Color(0xFFA39B8F);
  static const Color nightVermilion = Color(0xFFD46F5E);
  static const Color nightBronze = Color(0xFFC4A076);
  static const Color nightCeladon = Color(0xFF7CA89C);

  // Radii
  static const double radiusBookCover = 10;
  static const double radiusButton = 12;
  static const double radiusCard = 16;
  static const double radiusPill = 20;
  static const double radiusSheet = 24;

  // Motion
  static const Duration motionFast = Duration(milliseconds: 120);
  static const Duration motionStandard = Duration(milliseconds: 260);
  static const Duration motionTheme = Duration(milliseconds: 280);
  static const Curve motionCurve = Curves.easeOutCubic;

  /// Curated low-saturation Eastern cloth-bound book cover palettes.
  static const List<BookClothPalette> clothPalettes = [
    // 黛青 (Slate Indigo)
    BookClothPalette(
      cover: Color(0xFF324354),
      spine: Color(0xFF243240),
      trim: Color(0xFFD8C6A8),
    ),
    // 松綠 (Deep Pine)
    BookClothPalette(
      cover: Color(0xFF3A524B),
      spine: Color(0xFF2B3E38),
      trim: Color(0xFFDCD0B8),
    ),
    // 赭石 (Antique Ochre)
    BookClothPalette(
      cover: Color(0xFF6E5038),
      spine: Color(0xFF563D29),
      trim: Color(0xFFE8D9BF),
    ),
    // 玄墨 (Charcoal Ink)
    BookClothPalette(
      cover: Color(0xFF33302D),
      spine: Color(0xFF23211F),
      trim: Color(0xFFD6C3A5),
    ),
    // 絳褐 (Claret Umber)
    BookClothPalette(
      cover: Color(0xFF6B3632),
      spine: Color(0xFF522724),
      trim: Color(0xFFE8D5C4),
    ),
    // 靛青 (Muted Teal)
    BookClothPalette(
      cover: Color(0xFF3E5661),
      spine: Color(0xFF2E424B),
      trim: Color(0xFFD9CDB8),
    ),
  ];

  static BookClothPalette clothPaletteForKey(String key) {
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7FFFFFFF;
    }
    return clothPalettes[hash % clothPalettes.length];
  }
}

@immutable
class BookClothPalette {
  const BookClothPalette({
    required this.cover,
    required this.spine,
    required this.trim,
  });

  final Color cover;
  final Color spine;
  final Color trim;
}

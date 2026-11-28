import 'package:material_ui/material_ui.dart';

import '../art_assets.dart';
import '../design_tokens.dart';

/// Tactile Eastern cloth-bound hardcover book cover (`線裝／精裝題簽風`) with
/// deterministic woven cloth texture, binding spine groove, ivory title
/// plaque, vermilion micro-seal, and optional `Hero` transition tag.
class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.bookKey,
    required this.title,
    this.author = '',
    this.width = 68,
    this.height = 96,
    this.heroTag,
  });

  final String bookKey;
  final String title;
  final String author;
  final double width;
  final double height;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final palette = DesignTokens.clothPaletteForKey(bookKey);
    final coverAsset = ArtAssets.clothCoverForKey(bookKey);
    final isLarge = width >= 92;

    final cover = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: palette.cover,
        borderRadius: BorderRadius.circular(DesignTokens.radiusBookCover),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: isLarge ? 14 : 8,
            offset: Offset(0, isLarge ? 6 : 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Woven Eastern linen/silk bookbinding cover artwork
          Image.asset(
            coverAsset,
            fit: BoxFit.cover,
            cacheWidth: 320,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
          // Subtle diagonal cloth sheen gradient
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.08),
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.14),
                ],
              ),
            ),
          ),
          // Left cloth binding spine & stitched crease
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: width * 0.14,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.spine,
                border: Border(
                  right: BorderSide(
                    color: Colors.white.withValues(alpha: 0.16),
                    width: 0.8,
                  ),
                ),
              ),
            ),
          ),
          // Fine classical inner frame hairline
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                width * 0.19,
                height * 0.08,
                width * 0.09,
                height * 0.08,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: palette.trim.withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
              ),
            ),
          ),
          // Traditional Xuan-paper title plaque (題簽條)
          Positioned(
            left: width * 0.25,
            right: width * 0.15,
            top: height * 0.16,
            bottom: isLarge ? height * 0.24 : height * 0.20,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: isLarge ? 8 : 5,
                vertical: isLarge ? 8 : 5,
              ),
              decoration: BoxDecoration(
                color: DesignTokens.paperSurface,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(
                  color: palette.trim.withValues(alpha: 0.9),
                  width: 0.9,
                ),
              ),
              child: Center(
                child: Text(
                  title,
                  maxLines: isLarge ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: DesignTokens.inkPrimary,
                    fontSize: isLarge ? 13 : 10,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ),
          ),
          // Author subtitle + vermilion micro-seal dot at bottom
          Positioned(
            left: width * 0.22,
            right: width * 0.14,
            bottom: height * 0.09,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (author.trim().isNotEmpty && isLarge) ...[
                  Flexible(
                    child: Text(
                      author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.trim,
                        fontSize: 9.5,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Container(
                  width: isLarge ? 7 : 5,
                  height: isLarge ? 7 : 5,
                  decoration: BoxDecoration(
                    color: DesignTokens.vermilionSeal,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final semanticCover = ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.0,
        child: cover,
      ),
    );

    if (heroTag == null) {
      return semanticCover;
    }
    return Hero(
      tag: heroTag!,
      child: Material(type: MaterialType.transparency, child: semanticCover),
    );
  }
}

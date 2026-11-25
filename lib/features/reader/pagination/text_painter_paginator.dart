import 'package:material_ui/material_ui.dart';

import '../../../domain/models/paginated_page.dart';
import '../../../domain/services/pagination_planner.dart';

/// Flutter presentation adapter implementing pure Dart [TextMeasurer] via
/// [TextPainter], keeping `lib/domain/` 100% Flutter-free.
class TextPainterMeasurer implements TextMeasurer {
  TextPainterMeasurer({
    required this.maxWidth,
    required this.maxHeight,
    required this.style,
    this.textDirection = TextDirection.ltr,
  });

  final double maxWidth;
  final double maxHeight;
  final TextStyle style;
  final TextDirection textDirection;

  @override
  bool fits(String candidate) {
    if (maxWidth <= 0 || maxHeight <= 0) {
      return false;
    }
    final painter = TextPainter(
      text: TextSpan(text: candidate, style: style),
      textDirection: textDirection,
      textScaler: TextScaler.noScaling,
    )..layout(maxWidth: maxWidth);
    final result = painter.height <= maxHeight;
    painter.dispose();
    return result;
  }
}

/// Paginates [text] for a viewport of [width] × [height] using [style].
List<PaginatedPage> paginateChapterWithTextPainter({
  required String text,
  required double width,
  required double height,
  required TextStyle style,
}) {
  if (text.isEmpty || width <= 0 || height <= 0) {
    return const [];
  }
  final measurer = TextPainterMeasurer(
    maxWidth: width,
    maxHeight: height,
    style: style,
  );
  return PaginationPlanner.paginate(text, measurer: measurer);
}

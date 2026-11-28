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
  }) : _painter = TextPainter(
         textDirection: textDirection,
         textScaler: TextScaler.noScaling,
       );

  final double maxWidth;
  final double maxHeight;
  final TextStyle style;
  final TextDirection textDirection;
  final TextPainter _painter;

  @override
  bool fits(String candidate) {
    if (maxWidth <= 0 || maxHeight <= 0) {
      return false;
    }
    _painter.text = TextSpan(text: candidate, style: style);
    _painter.layout(maxWidth: maxWidth);
    return _painter.height <= maxHeight;
  }

  void dispose() {
    _painter.dispose();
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
  try {
    return PaginationPlanner.paginate(text, measurer: measurer);
  } finally {
    measurer.dispose();
  }
}

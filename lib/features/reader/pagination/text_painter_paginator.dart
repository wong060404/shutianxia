import 'package:material_ui/material_ui.dart';

import '../../../domain/models/paginated_page.dart';
import '../../../domain/services/pagination_planner.dart';

/// Splits a paginated page's [text] into newline-delimited paragraphs while
/// preserving each paragraph's exact UTF-16 `localOffset` within [text] so
/// inline highlight spans stay 100% offset-accurate.
List<({String text, int localOffset})> splitPageParagraphs(String text) {
  final items = <({String text, int localOffset})>[];
  var cursor = 0;
  final len = text.length;
  while (cursor < len) {
    while (cursor < len && text.codeUnitAt(cursor) == 0x0A) {
      cursor++;
    }
    if (cursor >= len) {
      break;
    }
    final nextBreak = text.indexOf('\n', cursor);
    final end = nextBreak == -1 ? len : nextBreak;
    final segment = text.substring(cursor, end);
    if (segment.trim().isNotEmpty) {
      items.add((text: segment, localOffset: cursor));
    }
    cursor = end + 1;
  }
  if (items.isEmpty && text.isNotEmpty) {
    items.add((text: text, localOffset: 0));
  }
  return items;
}

/// Flutter presentation adapter implementing pure Dart [TextMeasurer] via
/// [TextPainter], keeping `lib/domain/` 100% Flutter-free.
class TextPainterMeasurer implements TextMeasurer {
  TextPainterMeasurer({
    required this.maxWidth,
    required this.maxHeight,
    required this.style,
    this.textDirection = TextDirection.ltr,
    this.textAlign = TextAlign.start,
    this.paragraphSpacing = 0.0,
  }) : _painter = TextPainter(
         textDirection: textDirection,
         textAlign: textAlign,
         textScaler: TextScaler.noScaling,
       );

  final double maxWidth;
  final double maxHeight;
  final TextStyle style;
  final TextDirection textDirection;
  final TextAlign textAlign;
  final double paragraphSpacing;
  final TextPainter _painter;

  @override
  bool fits(String candidate) {
    if (maxWidth <= 0 || maxHeight <= 0) {
      return false;
    }
    if (paragraphSpacing <= 0 || !candidate.contains('\n')) {
      _painter.text = TextSpan(text: candidate, style: style);
      _painter.layout(maxWidth: maxWidth);
      return _painter.height <= maxHeight;
    }

    final paragraphs = splitPageParagraphs(candidate);
    var totalHeight = 0.0;
    for (var i = 0; i < paragraphs.length; i++) {
      if (i > 0) {
        totalHeight += paragraphSpacing;
      }
      _painter.text = TextSpan(text: paragraphs[i].text, style: style);
      _painter.layout(maxWidth: maxWidth);
      totalHeight += _painter.height;
      if (totalHeight > maxHeight) {
        return false;
      }
    }
    return true;
  }

  void dispose() {
    _painter.dispose();
  }
}

/// Paginates [text] for a viewport of [width] × [height] using [style],
/// [textAlign], and optional vertical [paragraphSpacing] between paragraphs.
List<PaginatedPage> paginateChapterWithTextPainter({
  required String text,
  required double width,
  required double height,
  required TextStyle style,
  TextAlign textAlign = TextAlign.start,
  double paragraphSpacing = 0.0,
}) {
  if (text.isEmpty || width <= 0 || height <= 0) {
    return const [];
  }
  final measurer = TextPainterMeasurer(
    maxWidth: width,
    maxHeight: height,
    style: style,
    textAlign: textAlign,
    paragraphSpacing: paragraphSpacing,
  );
  try {
    return PaginationPlanner.paginate(text, measurer: measurer);
  } finally {
    measurer.dispose();
  }
}

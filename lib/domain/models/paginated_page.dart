import 'package:meta/meta.dart';

/// Pure Dart representation of one laid-out page slice within a chapter.
@immutable
class PaginatedPage {
  const PaginatedPage({
    required this.text,
    required this.startCharOffset,
    required this.endCharOffset,
  });

  final String text;
  final int startCharOffset;
  final int endCharOffset;

  int get length => endCharOffset - startCharOffset;

  bool containsOffset(int charOffset) {
    return charOffset >= startCharOffset && charOffset < endCharOffset;
  }

  @override
  bool operator ==(Object other) {
    return other is PaginatedPage &&
        other.text == text &&
        other.startCharOffset == startCharOffset &&
        other.endCharOffset == endCharOffset;
  }

  @override
  int get hashCode => Object.hash(text, startCharOffset, endCharOffset);
}

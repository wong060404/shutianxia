import 'package:meta/meta.dart';

import 'book.dart';

/// Unified intermediate output from any parser (EPUB, TXT, BookPack) prior to
/// LicenseGate and BookFactory validation.
@immutable
class ParsedBook {
  ParsedBook({
    required this.title,
    required this.author,
    this.language = 'zh',
    this.description = '',
    required List<Chapter> chapters,
    this.licenseNotice,
  }) : chapters = List<Chapter>.unmodifiable(chapters);

  final String title;
  final String author;
  final String language;
  final String description;
  final List<Chapter> chapters;

  /// Preserved license text extracted from boilerplate (e.g. Project Gutenberg).
  final String? licenseNotice;
}

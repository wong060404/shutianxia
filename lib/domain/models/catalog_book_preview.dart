import 'package:meta/meta.dart';

/// A single chapter entry shown on the pre-import book detail preview screen
/// so readers can inspect every chapter title before downloading the full book.
@immutable
class PreviewChapterItem {
  const PreviewChapterItem({required this.title, this.url});

  final String title;
  final String? url;
}

/// Rich pre-import book metadata and chapter directory fetched for a search
/// result candidate (built-in book source, Wikisource, public web page, or
/// public-domain catalog).
@immutable
class CatalogBookPreview {
  CatalogBookPreview({
    required this.title,
    required this.author,
    required this.sourceName,
    required this.sourceUrl,
    this.description = '',
    this.kind = '',
    this.lastChapter = '',
    this.wordCount = '',
    List<String> languages = const [],
    List<PreviewChapterItem> chapters = const [],
    this.formatsSummary = '',
    this.note,
  }) : languages = List<String>.unmodifiable(languages),
       chapters = List<PreviewChapterItem>.unmodifiable(chapters);

  final String title;
  final String author;
  final String sourceName;
  final String sourceUrl;
  final String description;
  final String kind;
  final String lastChapter;
  final String wordCount;
  final List<String> languages;
  final List<PreviewChapterItem> chapters;
  final String formatsSummary;
  final String? note;

  bool get hasChapters => chapters.isNotEmpty;
}

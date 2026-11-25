import 'package:meta/meta.dart';

/// Unified public-domain catalog entry returned by any [CatalogClient]
/// implementation (default: Project Gutenberg via Gutendex; extensible to
/// future legal Chinese public-domain catalogs).
@immutable
class CatalogBook {
  const CatalogBook({
    required this.catalogId,
    required this.externalId,
    required this.title,
    required this.authors,
    required this.languages,
    required this.copyright,
    this.epubUrl,
    this.textUrl,
    required this.sourceUrl,
    required this.sourceName,
  });

  /// Stable catalog identifier (e.g. 'gutenberg').
  final String catalogId;
  final String externalId;
  final String title;
  final List<String> authors;
  final List<String> languages;

  /// Explicit copyright status reported by the catalog API.
  /// LicenseGate ONLY admits full-text import when `copyright == false`.
  final bool? copyright;
  final String? epubUrl;
  final String? textUrl;
  final String sourceUrl;
  final String sourceName;

  /// Canonical deduplication key across library imports.
  String get sourceKey => '$catalogId:$externalId';

  String get displayAuthor => authors.isEmpty ? '佚名' : authors.join('、');

  bool get hasDownloadableFormat => epubUrl != null || textUrl != null;
}

/// Paginated response from [CatalogClient.search].
@immutable
class CatalogSearchResult {
  CatalogSearchResult({
    required List<CatalogBook> items,
    required this.hasMore,
    this.nextCursor,
  }) : items = List<CatalogBook>.unmodifiable(items);

  final List<CatalogBook> items;
  final bool hasMore;
  final String? nextCursor;
}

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
    this.webUrl,
    this.description = '',
    this.discoveredByAi = false,
    required this.sourceUrl,
    required this.sourceName,
  });

  /// Stable catalog identifier (e.g. 'wikisource', 'internet_archive',
  /// 'gutenberg', or 'web_discovery').
  final String catalogId;
  final String externalId;
  final String title;
  final List<String> authors;
  final List<String> languages;

  /// Explicit copyright status reported by the catalog API.
  /// LicenseGate ONLY admits Class A full-text import when `copyright == false`.
  final bool? copyright;
  final String? epubUrl;
  final String? textUrl;

  /// Public web page / API page URL for HTML or multi-chapter text extraction.
  final String? webUrl;
  final String description;

  /// Whether this candidate was recommended or enriched by AI discovery.
  final bool discoveredByAi;
  final String sourceUrl;
  final String sourceName;

  /// Canonical deduplication key across library imports.
  String get sourceKey => '$catalogId:$externalId';

  String get displayAuthor => authors.isEmpty ? '佚名' : authors.join('、');

  bool get hasDownloadableFormat =>
      epubUrl != null || textUrl != null || webUrl != null;

  bool get isWebDiscovery => catalogId == 'web_discovery';
  bool get isBookSource => catalogId == 'book_source';

  CatalogBook copyWith({
    String? title,
    List<String>? authors,
    String? description,
    bool? discoveredByAi,
    String? epubUrl,
    String? textUrl,
    String? webUrl,
  }) {
    return CatalogBook(
      catalogId: catalogId,
      externalId: externalId,
      title: title ?? this.title,
      authors: authors ?? this.authors,
      languages: languages,
      copyright: copyright,
      epubUrl: epubUrl ?? this.epubUrl,
      textUrl: textUrl ?? this.textUrl,
      webUrl: webUrl ?? this.webUrl,
      description: description ?? this.description,
      discoveredByAi: discoveredByAi ?? this.discoveredByAi,
      sourceUrl: sourceUrl,
      sourceName: sourceName,
    );
  }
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

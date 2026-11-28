import 'dart:typed_data';

import '../models/catalog_book.dart';

/// Extensible pure Dart contract for legal public-domain book catalogs.
///
/// Default v1 implementation is Project Gutenberg (Gutendex). Additional legal
/// Chinese public-domain catalogs can be plugged in without modifying Domain
/// or UI logic.
abstract interface class CatalogClient {
  /// Stable identifier matching [LicenseGate.allowedPublicDomainCatalogs].
  String get catalogId;

  /// Human-readable catalog name displayed in the Discover tab.
  String get displayName;

  /// Searches the catalog with an optional pagination cursor and language hint.
  Future<CatalogSearchResult> search({
    required String query,
    String? languageCode,
    String? cursor,
  });

  /// Downloads book bytes from [url] while enforcing [maxBytes] to protect
  /// device memory.
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 200 * 1024 * 1024,
  });

  void close();
}

/// Thrown when a catalog query or download fails.
class CatalogException implements Exception {
  const CatalogException(this.message, {this.statusCode, this.cause});

  final String message;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() => statusCode == null
      ? 'CatalogException: $message'
      : 'CatalogException($statusCode): $message';
}

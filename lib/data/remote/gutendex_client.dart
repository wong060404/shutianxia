import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/models/catalog_book.dart';
import '../../domain/services/catalog_client.dart';

/// Default [CatalogClient] implementation backed by the public Gutendex API
/// for Project Gutenberg public-domain works.
class GutendexClient implements CatalogClient {
  GutendexClient({
    http.Client? client,
    this.baseUrl = 'https://gutendex.com',
    this.userAgent = 'ShuTianXia/0.1.0 (Flutter; local-first reader)',
    this.searchTimeout = const Duration(seconds: 20),
    this.downloadTimeout = const Duration(seconds: 60),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final String baseUrl;
  final String userAgent;
  final Duration searchTimeout;
  final Duration downloadTimeout;

  @override
  String get catalogId => 'gutenberg';

  @override
  String get displayName => 'Project Gutenberg 公版書庫';

  /// Maps ShuTianXia locale/filter preferences to Gutendex's 2-letter ISO code.
  static String? gutendexLanguageFor(String? code) {
    if (code == null || code.trim().isEmpty) {
      return null;
    }
    final lower = code.toLowerCase();
    if (lower.startsWith('zh')) {
      return 'zh';
    }
    if (lower.startsWith('en')) {
      return 'en';
    }
    return null;
  }

  @override
  Future<CatalogSearchResult> search({
    required String query,
    String? languageCode = 'zh',
    String? cursor,
  }) async {
    final trimmed = query.trim();
    final Uri uri;
    if (cursor != null && cursor.isNotEmpty) {
      uri = _ensureSafeCatalogUri(Uri.parse(cursor));
    } else {
      final params = <String, String>{};
      if (trimmed.isNotEmpty) {
        params['search'] = trimmed;
      }
      final lang = gutendexLanguageFor(languageCode);
      if (lang != null) {
        params['languages'] = lang;
      }
      uri = Uri.parse('$baseUrl/books')
          .replace(queryParameters: params.isEmpty ? null : params);
    }

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
          )
          .timeout(searchTimeout);
    } on TimeoutException catch (error) {
      throw CatalogException('公版書目錄查詢逾時，請稍後再試。', cause: error);
    } catch (error) {
      throw CatalogException('無法連線至公版書目錄：$error', cause: error);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CatalogException(
        '公版書目錄回應錯誤（HTTP ${response.statusCode}）',
        statusCode: response.statusCode,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (error) {
      throw CatalogException('公版書目錄回傳格式異常。', cause: error);
    }

    if (decoded is! Map<String, dynamic>) {
      throw const CatalogException('公版書目錄回傳結構無效。');
    }

    final nextRaw = decoded['next'] as String?;
    final results = (decoded['results'] as List<dynamic>?) ?? const [];
    final items = <CatalogBook>[];
    for (final raw in results) {
      if (raw is Map<String, dynamic>) {
        final parsed = parseBookJson(raw);
        if (parsed != null) {
          items.add(parsed);
        }
      }
    }

    return CatalogSearchResult(
      items: items,
      hasMore: nextRaw != null && nextRaw.isNotEmpty,
      nextCursor: nextRaw,
    );
  }

  /// Parses a single Gutendex book entry while faithfully preserving the
  /// nullable [CatalogBook.copyright] flag for [LicenseGate].
  static CatalogBook? parseBookJson(Map<String, dynamic> json) {
    final idRaw = json['id'];
    final title = (json['title'] as String?)?.trim() ?? '';
    if (idRaw == null || title.isEmpty) {
      return null;
    }
    final externalId = idRaw.toString();

    final authorsRaw = (json['authors'] as List<dynamic>?) ?? const [];
    final authors = <String>[];
    for (final entry in authorsRaw) {
      if (entry is Map<String, dynamic>) {
        final name = (entry['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty) {
          authors.add(name);
        }
      }
    }

    final languages = ((json['languages'] as List<dynamic>?) ?? const [])
        .whereType<String>()
        .toList();

    // Preserve exact tri-state bool? (false / true / null). NEVER coerce null to false.
    final Object? rawCopyright = json['copyright'];
    final bool? copyright = rawCopyright is bool ? rawCopyright : null;

    final formats = (json['formats'] as Map<String, dynamic>?) ?? const {};
    final epubUrl = _pickFormatUrl(formats, const ['application/epub+zip']);
    final textUrl = _pickFormatUrl(formats, const [
      'text/plain; charset=utf-8',
      'text/plain; charset=us-ascii',
      'text/plain',
    ]);

    return CatalogBook(
      catalogId: 'gutenberg',
      externalId: externalId,
      title: title,
      authors: authors,
      languages: languages,
      copyright: copyright,
      epubUrl: epubUrl,
      textUrl: textUrl,
      sourceUrl: 'https://www.gutenberg.org/ebooks/$externalId',
      sourceName: 'Project Gutenberg',
    );
  }

  static String? _pickFormatUrl(
    Map<String, dynamic> formats,
    List<String> preferredMimePrefixes,
  ) {
    for (final prefix in preferredMimePrefixes) {
      for (final entry in formats.entries) {
        final key = entry.key.toLowerCase();
        final value = entry.value;
        if (key == prefix || key.startsWith(prefix)) {
          if (value is String && value.trim().isNotEmpty) {
            final normalized = _upgradeGutenbergHttps(value.trim());
            // Skip zipped .txt.zip archives when looking for plain text.
            if (prefix.startsWith('text/plain') &&
                normalized.toLowerCase().endsWith('.zip')) {
              continue;
            }
            return normalized;
          }
        }
      }
    }
    return null;
  }

  static String _upgradeGutenbergHttps(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) {
      return rawUrl;
    }
    if (uri.scheme == 'http' &&
        (uri.host == 'www.gutenberg.org' ||
            uri.host == 'gutenberg.org' ||
            uri.host == 'gutendex.com')) {
      return uri.replace(scheme: 'https').toString();
    }
    return rawUrl;
  }

  Uri _ensureSafeCatalogUri(Uri uri) {
    if (uri.scheme != 'https') {
      final upgraded = _upgradeGutenbergHttps(uri.toString());
      final reparsed = Uri.parse(upgraded);
      if (reparsed.scheme != 'https') {
        throw const CatalogException('基於安全規範，目錄請求僅允許 HTTPS 連線。');
      }
      return reparsed;
    }
    return uri;
  }

  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 50 * 1024 * 1024,
  }) async {
    final uri = _ensureSafeCatalogUri(Uri.parse(url));
    final request = http.Request('GET', uri)..headers['User-Agent'] = userAgent;

    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(downloadTimeout);
    } on TimeoutException catch (error) {
      throw CatalogException('下載書籍逾時，請稍後再試。', cause: error);
    } catch (error) {
      throw CatalogException('下載書籍失敗：$error', cause: error);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CatalogException(
        '下載書籍失敗（HTTP ${response.statusCode}）',
        statusCode: response.statusCode,
      );
    }

    final contentLength = response.contentLength;
    if (contentLength != null && contentLength > maxBytes) {
      throw CatalogException('遠端書籍大小超過安全上限（$maxBytes bytes）。');
    }

    final builder = BytesBuilder(copy: false);
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(downloadTimeout)) {
        received += chunk.length;
        if (received > maxBytes) {
          throw CatalogException('下載串流大小超過安全上限（$maxBytes bytes）。');
        }
        builder.add(chunk);
      }
    } on TimeoutException catch (error) {
      throw CatalogException('下載書籍串流逾時。', cause: error);
    }

    return builder.takeBytes();
  }

  @override
  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

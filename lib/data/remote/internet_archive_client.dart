import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/models/catalog_book.dart';
import '../../domain/services/catalog_client.dart';
import 'ai_client.dart';

/// Resolved direct download links for an Internet Archive text item.
class InternetArchiveDownloadLinks {
  const InternetArchiveDownloadLinks({this.epubUrl, this.textUrl});

  final String? epubUrl;
  final String? textUrl;

  bool get hasAny => epubUrl != null || textUrl != null;
}

/// Legal public-domain [CatalogClient] backed by Internet Archive's open
/// Advanced Search and Metadata APIs (`archive.org`).
///
/// Rights compliance: ONLY marks `copyright = false` when item metadata
/// explicitly proves public-domain status (publicdomain/CC0 license URL,
/// explicit public-domain rights statement, or publication year <= 1928).
class InternetArchiveCatalogClient implements CatalogClient {
  InternetArchiveCatalogClient({
    http.Client? client,
    this.baseUrl = 'https://archive.org',
    this.userAgent = 'ShuTianXia/0.1.0 (https://github.com/wong060404/shutianxia; local-first reader)',
    this.searchTimeout = const Duration(seconds: 9),
    this.downloadTimeout = const Duration(seconds: 60),
    this.retryDelay = const Duration(milliseconds: 600),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  static const int _pageSize = 20;
  static const Set<int> _transientHttpCodes = {429, 500, 502, 503, 504};

  final http.Client _client;
  final bool _ownsClient;
  final String baseUrl;
  final String userAgent;
  final Duration searchTimeout;
  final Duration downloadTimeout;
  final Duration retryDelay;

  @override
  String get catalogId => 'internet_archive';

  @override
  String get displayName => 'Internet Archive 公版典藏';

  @override
  Future<CatalogSearchResult> search({
    required String query,
    String? languageCode = 'zh',
    String? cursor,
  }) async {
    final page = int.tryParse(cursor ?? '') ?? 1;
    final trimmed = query.trim();
    final luceneQuery = _buildLuceneQuery(
      query: trimmed,
      languageCode: languageCode,
    );

    final baseUri = Uri.parse('$baseUrl/advancedsearch.php');
    final queryParts = <String>[
      'q=${Uri.encodeQueryComponent(luceneQuery)}',
      'fl[]=identifier',
      'fl[]=title',
      'fl[]=creator',
      'fl[]=language',
      'fl[]=licenseurl',
      'fl[]=rights',
      'fl[]=year',
      'fl[]=description',
      'sort[]=downloads+desc',
      'rows=$_pageSize',
      'page=$page',
      'output=json',
    ];
    final uri = Uri.parse('${baseUri.toString()}?${queryParts.join('&')}');

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
          )
          .timeout(searchTimeout);
    } on TimeoutException catch (error) {
      throw CatalogException('Internet Archive 查詢逾時，請稍後再試。', cause: error);
    } catch (error) {
      throw CatalogException('無法連線至 Internet Archive：$error', cause: error);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CatalogException(
        'Internet Archive 回應錯誤（HTTP ${response.statusCode}）',
        statusCode: response.statusCode,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (error) {
      throw CatalogException('Internet Archive 回傳格式異常。', cause: error);
    }

    if (decoded is! Map<String, dynamic>) {
      throw const CatalogException('Internet Archive 回傳結構無效。');
    }

    final responseObj = decoded['response'];
    if (responseObj is! Map<String, dynamic>) {
      return CatalogSearchResult(items: const [], hasMore: false);
    }

    final numFound = (responseObj['numFound'] as num?)?.toInt() ?? 0;
    final docs = (responseObj['docs'] as List<dynamic>?) ?? const [];
    final items = <CatalogBook>[];
    for (final raw in docs) {
      if (raw is Map<String, dynamic>) {
        final parsed = parseDocJson(raw, baseUrl: baseUrl);
        if (parsed != null) {
          items.add(parsed);
        }
      }
    }

    final hasMore = page * _pageSize < numFound && items.isNotEmpty;
    return CatalogSearchResult(
      items: items,
      hasMore: hasMore,
      nextCursor: hasMore ? '${page + 1}' : null,
    );
  }

  /// Resolves direct HTTPS `.epub` and `.txt` file URLs for an Internet Archive
  /// item identifier via `https://archive.org/metadata/<id>/files`.
  Future<InternetArchiveDownloadLinks> resolveDownloadUrls(
    String identifier,
  ) async {
    final cleanId = identifier.trim();
    if (cleanId.isEmpty) {
      return const InternetArchiveDownloadLinks();
    }
    final uri = Uri.parse(
      '$baseUrl/metadata/${Uri.encodeComponent(cleanId)}/files',
    );

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
          )
          .timeout(searchTimeout);
    } on TimeoutException catch (error) {
      throw CatalogException('查詢 Internet Archive 檔案清單逾時。', cause: error);
    } catch (error) {
      throw CatalogException('無法取得 Internet Archive 檔案清單：$error', cause: error);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CatalogException(
        '查詢 Internet Archive 檔案清單失敗（HTTP ${response.statusCode}）',
        statusCode: response.statusCode,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      return const InternetArchiveDownloadLinks();
    }

    final filesList = decoded is Map<String, dynamic>
        ? decoded['result'] as List<dynamic>?
        : null;
    if (filesList == null) {
      return const InternetArchiveDownloadLinks();
    }

    String? epubName;
    String? txtName;

    for (final raw in filesList) {
      if (raw is! Map<String, dynamic>) {
        continue;
      }
      final name = (raw['name'] as String?)?.trim() ?? '';
      final lower = name.toLowerCase();
      final format = (raw['format'] as String?)?.toLowerCase() ?? '';
      if (name.isEmpty) {
        continue;
      }

      // Skip encrypted/lending-only files; never touch DRM assets.
      if (lower.contains('encrypted') ||
          lower.contains('lcp') ||
          format.contains('encrypted')) {
        continue;
      }

      if (epubName == null && lower.endsWith('.epub')) {
        epubName = name;
      } else if (lower.endsWith('_djvu.txt') ||
          (txtName == null &&
              lower.endsWith('.txt') &&
              !lower.contains('meta'))) {
        txtName = name;
      }
    }

    String? buildFileUrl(String? fileName) {
      if (fileName == null) {
        return null;
      }
      final encodedPath = fileName
          .split('/')
          .map(Uri.encodeComponent)
          .join('/');
      return '$baseUrl/download/${Uri.encodeComponent(cleanId)}/$encodedPath';
    }

    return InternetArchiveDownloadLinks(
      epubUrl: buildFileUrl(epubName),
      textUrl: buildFileUrl(txtName),
    );
  }

  static String _buildLuceneQuery({
    required String query,
    required String? languageCode,
  }) {
    final parts = <String>[
      'mediatype:texts',
      '(format:"EPUB" OR format:"DjVuTXT" OR format:"Text")',
      '(licenseurl:*publicdomain* OR rights:"public domain" OR year:[1000 TO 1928])',
    ];

    final lowerLang = (languageCode ?? '').toLowerCase();
    if (lowerLang.startsWith('zh')) {
      parts.add('(language:chi OR language:zho OR language:Chinese)');
    } else if (lowerLang.startsWith('en')) {
      parts.add('(language:eng OR language:English)');
    }

    if (query.isNotEmpty) {
      final sanitized = query.replaceAll('"', '').trim();
      if (sanitized.isNotEmpty) {
        parts.add(
          '(title:"$sanitized" OR creator:"$sanitized" OR "$sanitized")',
        );
      }
    }

    return parts.join(' AND ');
  }

  /// Parses an Internet Archive search doc into a [CatalogBook] while strictly
  /// preserving tri-state [CatalogBook.copyright].
  static CatalogBook? parseDocJson(
    Map<String, dynamic> doc, {
    String baseUrl = 'https://archive.org',
  }) {
    final identifier = (doc['identifier'] as String?)?.trim() ?? '';
    final title = _firstString(doc['title'])?.trim() ?? '';
    if (identifier.isEmpty || title.isEmpty) {
      return null;
    }

    final authors = _toStringList(doc['creator']);
    final languages = _toStringList(doc['language']);
    final description = _firstString(doc['description'])?.trim() ?? '';
    final copyright = _inferCopyrightStatus(doc);
    final detailsUrl = '$baseUrl/details/${Uri.encodeComponent(identifier)}';

    return CatalogBook(
      catalogId: 'internet_archive',
      externalId: identifier,
      title: title,
      authors: authors,
      languages: languages.isEmpty ? const ['zh'] : languages,
      copyright: copyright,
      webUrl: detailsUrl,
      description: description,
      sourceUrl: detailsUrl,
      sourceName: 'Internet Archive',
    );
  }

  static bool? _inferCopyrightStatus(Map<String, dynamic> doc) {
    final licenseUrl = (_firstString(doc['licenseurl']) ?? '').toLowerCase();
    if (licenseUrl.contains('publicdomain') ||
        licenseUrl.contains('creativecommons.org/publicdomain') ||
        licenseUrl.contains('/zero/')) {
      return false;
    }

    final rights = _toStringList(doc['rights']).join(' ').toLowerCase();
    if (rights.contains('public domain') ||
        rights.contains('no known copyright') ||
        rights.contains('公有領域') ||
        rights.contains('公有领域')) {
      return false;
    }

    final yearRaw = _firstString(doc['year']) ?? '';
    final yearMatch = RegExp(r'\b(\d{4})\b').firstMatch(yearRaw);
    if (yearMatch != null) {
      final year = int.tryParse(yearMatch.group(1)!);
      if (year != null && year > 0 && year <= 1928) {
        return false;
      }
    }

    return null;
  }

  static String? _firstString(Object? value) {
    if (value is String) {
      return value;
    }
    if (value is num) {
      return value.toString();
    }
    if (value is List && value.isNotEmpty) {
      return _firstString(value.first);
    }
    return null;
  }

  static List<String> _toStringList(Object? value) {
    if (value is String && value.trim().isNotEmpty) {
      return [value.trim()];
    }
    if (value is List) {
      return value
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const [];
  }

  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 200 * 1024 * 1024,
  }) async {
    final Uri uri;
    try {
      uri = validateRemotePublicHttpsUri(url, label: 'Internet Archive 下載網址');
    } on AiException catch (error) {
      throw CatalogException(error.message);
    }

    CatalogException? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      final request = http.Request('GET', uri)
        ..headers['User-Agent'] = userAgent
        ..headers['Accept'] =
            'application/epub+zip, text/plain;q=0.9, application/octet-stream;q=0.8, */*;q=0.5';
      final http.StreamedResponse response;
      try {
        response = await _client.send(request).timeout(downloadTimeout);
      } on TimeoutException catch (error) {
        lastError = CatalogException('下載書籍逾時，請稍後再試。', cause: error);
        if (attempt == 0) {
          if (retryDelay > Duration.zero) {
            await Future<void>.delayed(retryDelay);
          }
          continue;
        }
        throw lastError;
      } catch (error) {
        throw CatalogException('下載書籍失敗：$error', cause: error);
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final status = response.statusCode;
        await response.stream.drain<void>();
        lastError = CatalogException(
          '下載書籍失敗（HTTP $status）',
          statusCode: status,
        );
        if (_transientHttpCodes.contains(status) && attempt == 0) {
          if (retryDelay > Duration.zero) {
            await Future<void>.delayed(retryDelay);
          }
          continue;
        }
        throw lastError;
      }

      final contentLength = response.contentLength;
      if (contentLength != null && contentLength > maxBytes) {
        await response.stream.drain<void>();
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

    throw lastError ?? const CatalogException('下載書籍失敗，請稍後再試。');
  }

  @override
  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

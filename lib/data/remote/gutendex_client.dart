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
    this.searchTimeout = const Duration(seconds: 9),
    this.downloadTimeout = const Duration(seconds: 60),
    this.mirrorAttemptTimeout = const Duration(seconds: 22),
    this.retryDelay = const Duration(milliseconds: 600),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  static const Set<int> _transientHttpCodes = {429, 500, 502, 503, 504};

  static const Set<String> _officialGutenbergHosts = {
    'www.gutenberg.org',
    'gutenberg.org',
    'gutendex.com',
    'gutenberg.pglaf.org',
    'aleph.gutenberg.org',
    'dev.gutenberg.org',
    'm.gutenberg.org',
  };

  final http.Client _client;
  final bool _ownsClient;
  final String baseUrl;
  final String userAgent;
  final Duration searchTimeout;
  final Duration downloadTimeout;
  final Duration mirrorAttemptTimeout;
  final Duration retryDelay;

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

  /// Builds the ordered HTTPS EPUB download candidates for a Project Gutenberg
  /// [book]: primary Gutendex URL first, followed by direct static `/cache/epub`
  /// URLs and official Project Gutenberg / PGLAF HTTPS mirrors.
  static List<String> candidateEpubUrlsFor(CatalogBook book) {
    final urls = <String>[];
    void addUnique(String? raw) {
      if (raw == null) return;
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      final upgraded = _upgradeGutenbergHttps(trimmed);
      if (!urls.contains(upgraded)) {
        urls.add(upgraded);
      }
    }

    addUnique(book.epubUrl);

    final id = _numericGutenbergId(book);
    final hasExplicitEpub = (book.epubUrl ?? '').trim().isNotEmpty;
    final hasExplicitText = (book.textUrl ?? '').trim().isNotEmpty;
    if (id != null && (hasExplicitEpub || !hasExplicitText)) {
      // Static cache URLs on www.gutenberg.org often succeed even when dynamic
      // /ebooks/<id>.epub3.images endpoints return HTTP 503/504 under load.
      addUnique('https://www.gutenberg.org/cache/epub/$id/pg$id-images-3.epub');
      addUnique('https://www.gutenberg.org/cache/epub/$id/pg$id.epub');
      // Official Project Gutenberg Literary Archive Foundation (PGLAF) mirror.
      addUnique(
        'https://gutenberg.pglaf.org/cache/epub/$id/pg$id-images-3.epub',
      );
      addUnique('https://gutenberg.pglaf.org/cache/epub/$id/pg$id.epub');
      // Official Project Gutenberg archive / alternate HTTPS mirrors.
      addUnique('https://aleph.gutenberg.org/cache/epub/$id/pg$id.epub');
      addUnique('https://dev.gutenberg.org/ebooks/$id.epub3.images');
      addUnique('https://m.gutenberg.org/cache/epub/$id/pg$id-images.epub');
    }
    return List<String>.unmodifiable(urls);
  }

  /// Builds the ordered HTTPS plain-text download candidates for a Project
  /// Gutenberg [book], including direct static cache and PGLAF sharded paths.
  static List<String> candidateTextUrlsFor(CatalogBook book) {
    final urls = <String>[];
    void addUnique(String? raw) {
      if (raw == null) return;
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      final upgraded = _upgradeGutenbergHttps(trimmed);
      if (!urls.contains(upgraded)) {
        urls.add(upgraded);
      }
    }

    addUnique(book.textUrl);

    final id = _numericGutenbergId(book);
    if (id != null) {
      final shard = _gutenbergShardPath(id);
      addUnique('https://www.gutenberg.org/cache/epub/$id/pg$id.txt');
      addUnique('https://gutenberg.pglaf.org/cache/epub/$id/pg$id.txt');
      addUnique('https://gutenberg.pglaf.org/$shard/$id/$id-0.txt');
      addUnique('https://aleph.gutenberg.org/cache/epub/$id/pg$id.txt');
      addUnique('https://dev.gutenberg.org/ebooks/$id.txt.utf-8');
    }
    return List<String>.unmodifiable(urls);
  }

  static String? _numericGutenbergId(CatalogBook book) {
    if (book.catalogId != 'gutenberg') {
      return null;
    }
    final clean = book.externalId.trim();
    if (!RegExp(r'^\d{1,8}$').hasMatch(clean)) {
      return null;
    }
    return clean;
  }

  /// Computes Project Gutenberg's canonical digit-sharded directory path
  /// (e.g. `23962` -> `2/3/9/6`, single-digit `5` -> `0`).
  static String _gutenbergShardPath(String numericId) {
    if (numericId.length <= 1) {
      return '0';
    }
    return numericId.substring(0, numericId.length - 1).split('').join('/');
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

    late http.Response response;
    for (var attempt = 0; attempt < 2; attempt++) {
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

      if ((response.statusCode == 502 ||
              response.statusCode == 503 ||
              response.statusCode == 504) &&
          attempt == 0) {
        if (retryDelay > Duration.zero) {
          await Future<void>.delayed(retryDelay);
        }
        continue;
      }
      break;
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
        _officialGutenbergHosts.contains(uri.host.toLowerCase())) {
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

  /// Tries [candidateUrls] in priority order with host-level failover:
  /// - Retries the primary URL once on transient 502/503/504/429 errors.
  /// - If a host fails due to timeout/network error or repeated 5xx/429
  ///   responses, adds that host to [failedHosts] so remaining URLs on the
  ///   same overloaded host are skipped immediately in favor of official
  ///   alternate mirrors.
  /// - A 404 for a specific filename advances to the next filename without
  ///   penalizing the host.
  Future<({Uint8List bytes, String url})> downloadFirstAvailable(
    List<String> candidateUrls, {
    int maxBytes = 200 * 1024 * 1024,
    Set<String>? failedHosts,
    void Function(int attemptIndex, int totalCandidates, Uri uri)? onAttempt,
  }) async {
    if (candidateUrls.isEmpty) {
      throw const CatalogException('此書籍目前沒有可供下載的檔案連結。');
    }

    final blockedHosts = failedHosts ?? <String>{};
    final hostTransientCount = <String, int>{};
    CatalogException? bestError;

    for (var i = 0; i < candidateUrls.length; i++) {
      final rawUrl = candidateUrls[i];
      final Uri uri;
      try {
        uri = _ensureSafeCatalogUri(Uri.parse(rawUrl));
      } on CatalogException catch (error) {
        bestError ??= error;
        continue;
      }

      final host = uri.host.toLowerCase();
      if (blockedHosts.contains(host)) {
        continue;
      }

      onAttempt?.call(i, candidateUrls.length, uri);

      try {
        // Give the primary Gutendex URL 1 polite retry in case of a brief
        // Fastly/origin blip; secondary/mirror probes run single-shot so
        // failover stays snappy.
        final bytes = await _downloadWithRetry(
          uri,
          maxBytes: maxBytes,
          maxAttempts: i == 0 ? 2 : 1,
          requestTimeout: i == 0 ? downloadTimeout : mirrorAttemptTimeout,
        );
        return (bytes: bytes, url: uri.toString());
      } on CatalogException catch (error) {
        bestError = _preferMoreInformativeError(bestError, error);

        final status = error.statusCode;
        if (status == null) {
          // Timeout, socket/TLS failure, or non-book HTML error page on host.
          if (error.cause is TimeoutException ||
              error.message.contains('無法連線') ||
              error.message.contains('逾時') ||
              error.message.contains('下載書籍失敗：')) {
            blockedHosts.add(host);
          }
        } else if (_transientHttpCodes.contains(status)) {
          // Allow trying a static /cache/epub/ URL on the same host once if
          // the first hit was the dynamic /ebooks/ endpoint, then circuit-break
          // the host so we fail over immediately to official mirrors.
          final count = (hostTransientCount[host] ?? 0) + 1;
          hostTransientCount[host] = count;
          final isDynamicEbookPath = uri.path.startsWith('/ebooks/');
          if (count >= 2 || !isDynamicEbookPath) {
            blockedHosts.add(host);
          }
        }
        // 404 / 410 only means this specific filename isn't on this mirror;
        // try the next filename without blocking the host.
      }
    }

    throw bestError ?? const CatalogException('下載書籍失敗，請稍後再試。');
  }

  static CatalogException _preferMoreInformativeError(
    CatalogException? current,
    CatalogException candidate,
  ) {
    if (current == null) {
      return candidate;
    }
    // Preserve upstream 503/502/504/429 over a secondary mirror 404.
    if (current.statusCode != null &&
        _transientHttpCodes.contains(current.statusCode) &&
        candidate.statusCode == 404) {
      return current;
    }
    if (candidate.statusCode != null &&
        _transientHttpCodes.contains(candidate.statusCode)) {
      return candidate;
    }
    return current;
  }

  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 200 * 1024 * 1024,
  }) async {
    final uri = _ensureSafeCatalogUri(Uri.parse(url));
    return _downloadWithRetry(
      uri,
      maxBytes: maxBytes,
      maxAttempts: 2,
      requestTimeout: downloadTimeout,
    );
  }

  Future<Uint8List> _downloadWithRetry(
    Uri uri, {
    required int maxBytes,
    required int maxAttempts,
    required Duration requestTimeout,
  }) async {
    CatalogException? lastError;

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final request = http.Request('GET', uri)
        ..headers['User-Agent'] = userAgent
        ..headers['Accept'] =
            'application/epub+zip, text/plain;q=0.9, application/octet-stream;q=0.8, */*;q=0.5';

      final http.StreamedResponse response;
      try {
        response = await _client.send(request).timeout(requestTimeout);
      } on TimeoutException catch (error) {
        lastError = CatalogException('下載書籍逾時，請稍後再試。', cause: error);
        if (attempt + 1 < maxAttempts) {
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
        final retryAfterRaw = response.headers['retry-after'];
        await response.stream.drain<void>();
        lastError = CatalogException(
          '下載書籍失敗（HTTP $status）',
          statusCode: status,
        );
        if (_transientHttpCodes.contains(status) && attempt + 1 < maxAttempts) {
          final wait = _computeRetryWait(retryAfterRaw);
          if (wait > Duration.zero) {
            await Future<void>.delayed(wait);
          }
          continue;
        }
        throw lastError;
      }

      final contentType = (response.headers['content-type'] ?? '')
          .toLowerCase();
      final lowerPath = uri.path.toLowerCase();
      final expectsBinaryOrTextBook =
          lowerPath.contains('.epub') ||
          lowerPath.endsWith('.txt') ||
          lowerPath.endsWith('.txt.utf-8');
      if (expectsBinaryOrTextBook && contentType.contains('text/html')) {
        await response.stream.drain<void>();
        throw const CatalogException('公版書伺服器暫時回傳維護網頁而非書籍檔案。', statusCode: 503);
      }

      final contentLength = response.contentLength;
      if (contentLength != null && contentLength > maxBytes) {
        await response.stream.drain<void>();
        throw CatalogException('遠端書籍大小超過安全上限（$maxBytes bytes）。');
      }

      final builder = BytesBuilder(copy: false);
      var received = 0;
      try {
        await for (final chunk in response.stream.timeout(requestTimeout)) {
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

  Duration _computeRetryWait(String? retryAfterHeader) {
    if (retryDelay <= Duration.zero) {
      return Duration.zero;
    }
    if (retryAfterHeader != null) {
      final seconds = int.tryParse(retryAfterHeader.trim());
      if (seconds != null && seconds >= 0 && seconds <= 3) {
        return Duration(seconds: seconds);
      }
    }
    return retryDelay;
  }

  @override
  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

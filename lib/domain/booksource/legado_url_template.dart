import 'dart:convert';

import 'package:meta/meta.dart';

/// Parsed HTTP request specification generated from a Legado URL template
/// (e.g. `searchUrl` or a chapter URL with `,{"method":"POST",...}`).
@immutable
class LegadoHttpRequestSpec {
  const LegadoHttpRequestSpec({
    required this.uri,
    this.method = 'GET',
    this.body,
    this.charset = 'UTF-8',
    this.headers = const <String, String>{},
  });

  final Uri uri;
  final String method;
  final String? body;
  final String charset;
  final Map<String, String> headers;
}

/// Pure-Dart parser & resolver for Legado URL templates such as:
/// - `/search?q={{key}}`
/// - `https://example.com/search.php,{"method":"POST","body":"searchkey={{key}}","charset":"GBK"}`
/// - `https://example.com/list/{{key}}_{{page}}.html`
/// - `https://example.com/s?q={{key}}<,&p={{page}}>`
class LegadoUrlTemplate {
  const LegadoUrlTemplate._();

  /// Encodes a query parameter value according to [charset]. Callers in the
  /// data layer may provide a GBK encoder callback so `lib/domain/` remains
  /// dependency-free.
  static String defaultEncodeQuery(String value, String charset) {
    return Uri.encodeQueryComponent(value);
  }

  /// Resolves a Legado URL template against [baseUrl], substituting [key] and
  /// [page], and extracting any trailing `,{"method":...}` option block.
  static LegadoHttpRequestSpec? resolve({
    required String template,
    required String baseUrl,
    String key = '',
    int page = 1,
    Map<String, String> defaultHeaders = const <String, String>{},
    String Function(String value, String charset)? encodeQuery,
  }) {
    final trimmed = template.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    final split = _splitUrlAndOptions(trimmed);
    var urlPart = split.urlPart.trim();
    final options = split.options;

    final method = ((options['method'] as String?) ?? 'GET')
        .trim()
        .toUpperCase();
    final charset = ((options['charset'] as String?) ?? 'UTF-8')
        .trim()
        .toUpperCase();
    final encoder = encodeQuery ?? defaultEncodeQuery;

    // Handle Legado page-conditional `<firstPage,otherPage>` blocks.
    urlPart = _resolvePageBranch(urlPart, page: page);

    final encodedKey = encoder(key, charset);
    urlPart = _substituteTokens(urlPart, encodedKey: encodedKey, page: page);

    String? body;
    final rawBody = options['body'];
    if (rawBody != null) {
      final rawBodyStr = rawBody is String ? rawBody : jsonEncode(rawBody);
      body = _substituteTokens(
        _resolvePageBranch(rawBodyStr, page: page),
        encodedKey: encodedKey,
        page: page,
      );
    }

    final mergedHeaders = <String, String>{...defaultHeaders};
    final rawHeaders = options['headers'];
    if (rawHeaders is Map) {
      for (final entry in rawHeaders.entries) {
        final k = entry.key.toString().trim();
        final v = entry.value?.toString().trim() ?? '';
        if (k.isNotEmpty && v.isNotEmpty) {
          mergedHeaders[k] = v;
        }
      }
    } else if (rawHeaders is String && rawHeaders.trim().startsWith('{')) {
      final parsedHeaders = _tryParseLenientJsonMap(rawHeaders.trim());
      if (parsedHeaders != null) {
        for (final entry in parsedHeaders.entries) {
          final k = entry.key.trim();
          final v = entry.value?.toString().trim() ?? '';
          if (k.isNotEmpty && v.isNotEmpty) {
            mergedHeaders[k] = v;
          }
        }
      }
    }

    final resolvedUri = resolveAbsoluteUri(urlPart, baseUrl: baseUrl);
    if (resolvedUri == null) {
      return null;
    }

    return LegadoHttpRequestSpec(
      uri: resolvedUri,
      method: method == 'POST' ? 'POST' : 'GET',
      body: body,
      charset: charset,
      headers: Map<String, String>.unmodifiable(mergedHeaders),
    );
  }

  /// Resolves a relative or protocol-relative URL against [baseUrl], stripping
  /// any trailing Legado `,{"webView":true}` option block first.
  static Uri? resolveAbsoluteUri(String rawUrl, {required String baseUrl}) {
    final cleaned = _splitUrlAndOptions(rawUrl.trim()).urlPart.trim();
    if (cleaned.isEmpty ||
        cleaned.startsWith('javascript:') ||
        cleaned.startsWith('mailto:') ||
        cleaned.startsWith('#')) {
      return null;
    }

    final cleanBase = _stripHashComment(baseUrl.trim());
    final baseUri = Uri.tryParse(cleanBase);

    Uri? parsed;
    if (cleaned.startsWith('//') && baseUri != null) {
      parsed = Uri.tryParse('${baseUri.scheme}:$cleaned');
    } else {
      parsed = Uri.tryParse(cleaned);
    }
    if (parsed == null) {
      return null;
    }
    if (!parsed.hasScheme) {
      if (baseUri == null || !baseUri.hasScheme) {
        return null;
      }
      parsed = baseUri.resolveUri(parsed);
    }

    final scheme = parsed.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return null;
    }
    if (parsed.host.trim().isEmpty) {
      return null;
    }
    return parsed;
  }

  static String _stripHashComment(String raw) {
    final idx = raw.indexOf('#');
    return idx >= 0 ? raw.substring(0, idx) : raw;
  }

  static String _resolvePageBranch(String input, {required int page}) {
    return input.replaceAllMapped(RegExp(r'<([^<>]*),([^<>]*)>'), (match) {
      return page <= 1 ? (match.group(1) ?? '') : (match.group(2) ?? '');
    });
  }

  static String _substituteTokens(
    String input, {
    required String encodedKey,
    required int page,
  }) {
    return input
        .replaceAll('{{key}}', encodedKey)
        .replaceAll('{{searchKey}}', encodedKey)
        .replaceAll('{{page}}', '$page')
        .replaceAll('{{searchPage}}', '$page');
  }

  static ({String urlPart, Map<String, dynamic> options}) _splitUrlAndOptions(
    String raw,
  ) {
    final commaBrace = RegExp(r',\s*\{').firstMatch(raw);
    if (commaBrace == null) {
      return (urlPart: raw, options: const <String, dynamic>{});
    }
    final braceStart = raw.indexOf('{', commaBrace.start);
    final jsonCandidate = raw.substring(braceStart).trim();
    final parsed = _tryParseLenientJsonMap(jsonCandidate);
    if (parsed == null) {
      return (urlPart: raw, options: const <String, dynamic>{});
    }
    return (urlPart: raw.substring(0, commaBrace.start), options: parsed);
  }

  static Map<String, dynamic>? _tryParseLenientJsonMap(String candidate) {
    if (!candidate.startsWith('{') || !candidate.endsWith('}')) {
      return null;
    }
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Retry with single quotes normalized to double quotes for Legado rules
      // like `,{'webView': true}`.
      try {
        final normalized = candidate.replaceAll("'", '"');
        final decoded = jsonDecode(normalized);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}

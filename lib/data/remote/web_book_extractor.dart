import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/encoding.dart';
import '../../core/html_text.dart';
import '../../domain/models/book.dart';
import '../../domain/models/catalog_book_preview.dart';
import '../../domain/models/parsed_book.dart';
import '../../domain/services/chapterizer.dart';
import '../../domain/services/web_book_cleaning.dart';
import '../parsers/epub_parser.dart';
import '../parsers/text_file_parser.dart';
import 'ai_client.dart';

/// Thrown when a website explicitly restricts automated reading access via
/// HTTP 401/403/429/503, CAPTCHA, Cloudflare Turnstile, or a login/paywall.
///
/// Compliance invariant: ShuTianXia NEVER bypasses anti-bot challenges,
/// CAPTCHAs, or access controls; it reports this restriction honestly and lets
/// the reader choose another open source.
class WebAccessRestrictedException implements Exception {
  const WebAccessRestrictedException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode == null
      ? 'WebAccessRestrictedException: $message'
      : 'WebAccessRestrictedException($statusCode): $message';
}

/// Thrown when public web text extraction fails due to invalid URL, timeout,
/// network error, oversized payload, or empty readable text.
class WebBookExtractionException implements Exception {
  const WebBookExtractionException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode == null
      ? 'WebBookExtractionException: $message'
      : 'WebBookExtractionException($statusCode): $message';
}

typedef WebExtractionProgressCallback = void Function(
  int done,
  int total,
  String stage,
);

/// Pure-text HTTP extractor for public HTTPS web pages, direct EPUB/TXT links,
/// and same-origin multi-chapter book Tables of Contents.
///
/// Architectural guarantees:
/// - Zero WebView; outputs clean native [ParsedBook] chapters only.
/// - Validates initial URL and every redirect hop with
///   [validateRemotePublicHttpsUri] (HTTPS-only, zero localhost/LAN SSRF).
/// - Enforces a strict 200 MB streaming ceiling.
/// - Honestly detects and refuses CAPTCHA / Cloudflare Turnstile / anti-bot /
///   login walls by throwing [WebAccessRestrictedException].
class WebBookExtractor {
  WebBookExtractor({
    http.Client? client,
    this.userAgent = 'ShuTianXia/0.1.0 (https://github.com/wong060404/shutianxia; local-first reader)',
    this.requestTimeout = const Duration(seconds: 25),
    this.maxBytes = 200 * 1024 * 1024,
    this.maxRedirects = 5,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final String userAgent;
  final Duration requestTimeout;
  final int maxBytes;
  final int maxRedirects;

  /// Fetches lightweight metadata and chapter titles from a public HTTPS
  /// [rawUrl] in a single request without downloading every chapter page or
  /// binary archive.
  Future<CatalogBookPreview> fetchPreview(
    String rawUrl, {
    String? fallbackTitle,
    String? fallbackAuthor,
    String fallbackDescription = '',
    String sourceName = '公開網頁',
    bool preferTraditional = true,
    int? maxChapters,
  }) async {
    final Uri initialUri;
    try {
      initialUri = validateRemotePublicHttpsUri(rawUrl, label: '公開網頁');
    } on AiException catch (error) {
      throw WebBookExtractionException(error.message);
    }

    final initialLowerPath = initialUri.path.toLowerCase();
    final defaultTitle = (fallbackTitle?.trim().isNotEmpty ?? false)
        ? fallbackTitle!.trim()
        : (initialUri.pathSegments.isNotEmpty
              ? Uri.decodeComponent(initialUri.pathSegments.last)
              : initialUri.host);
    final defaultAuthor = (fallbackAuthor?.trim().isNotEmpty ?? false)
        ? fallbackAuthor!.trim()
        : '佚名';

    // Avoid downloading potentially large binary EPUB/TXT files just for a
    // pre-import preview.
    if (initialLowerPath.endsWith('.epub') ||
        initialLowerPath.endsWith('.txt')) {
      final isEpub = initialLowerPath.endsWith('.epub');
      return CatalogBookPreview(
        title: defaultTitle.replaceAll(
          RegExp(r'\.(epub|txt)$', caseSensitive: false),
          '',
        ),
        author: defaultAuthor,
        sourceName: sourceName,
        sourceUrl: initialUri.toString(),
        description: fallbackDescription.trim(),
        languages: [preferTraditional ? 'zh-Hant' : 'zh-Hans'],
        formatsSummary: isEpub
            ? (preferTraditional ? 'EPUB 電子書檔案' : 'EPUB 电子书文件')
            : (preferTraditional ? '純文字 TXT 檔案' : '纯文本 TXT 文件'),
        note: preferTraditional
            ? '此來源為直接下載的 ${isEpub ? 'EPUB' : 'TXT'} 檔案，匯入後將自動解析完整章節目錄。'
            : '此来源为直接下载的 ${isEpub ? 'EPUB' : 'TXT'} 文件，导入后将自动解析完整章节目录。',
      );
    }

    final fetched = await _fetchValidatedResource(rawUrl);
    final finalUri = fetched.finalUri;
    final contentType = fetched.contentType.toLowerCase();
    final lowerPath = finalUri.path.toLowerCase();

    if (contentType.contains('application/epub+zip') ||
        lowerPath.endsWith('.epub') ||
        contentType.contains('text/plain') ||
        lowerPath.endsWith('.txt')) {
      final isEpub =
          contentType.contains('application/epub+zip') ||
          lowerPath.endsWith('.epub');
      return CatalogBookPreview(
        title: defaultTitle.replaceAll(
          RegExp(r'\.(epub|txt)$', caseSensitive: false),
          '',
        ),
        author: defaultAuthor,
        sourceName: sourceName,
        sourceUrl: finalUri.toString(),
        description: fallbackDescription.trim(),
        languages: [preferTraditional ? 'zh-Hant' : 'zh-Hans'],
        formatsSummary: isEpub
            ? (preferTraditional ? 'EPUB 電子書檔案' : 'EPUB 电子书文件')
            : (preferTraditional ? '純文字 TXT 檔案' : '纯文本 TXT 文件'),
        note: preferTraditional
            ? '此來源為直接下載的 ${isEpub ? 'EPUB' : 'TXT'} 檔案，匯入後將自動解析完整章節目錄。'
            : '此来源为直接下载的 ${isEpub ? 'EPUB' : 'TXT'} 文件，导入后将自动解析完整章节目录。',
      );
    }

    final html = decodeHtmlBytes(
      fetched.bytes,
      contentTypeHeader: contentType,
      preferTraditional: preferTraditional,
    );
    final restrictionReason = detectAccessRestriction(html);
    if (restrictionReason != null) {
      throw WebAccessRestrictedException(restrictionReason);
    }

    final readable = extractReadableWebBook(html);
    final cleanMain = WebBookCleaning.stripCommonWebNoiseLines(
      readable.content,
    );
    final resolvedTitle = _pickBestTitle(
      extracted: readable.title,
      fallback: fallbackTitle,
      uri: finalUri,
    );
    final resolvedAuthor = _pickBestAuthor(
      extracted: readable.author,
      fallback: fallbackAuthor,
    );

    final chapterLinks = extractSameOriginChapterLinks(
      html,
      finalUri,
      maxChapters: maxChapters,
    );

    final chapters = <PreviewChapterItem>[];
    if (chapterLinks.isNotEmpty) {
      for (final link in chapterLinks) {
        chapters.add(
          PreviewChapterItem(title: link.title, url: link.uri.toString()),
        );
      }
    } else if (cleanMain.length >= 20) {
      final split = Chapterizer.split(cleanMain, fallbackTitle: resolvedTitle);
      for (final ch in split) {
        chapters.add(PreviewChapterItem(title: ch.title));
      }
    }

    var resolvedDescription = fallbackDescription.trim();
    if (resolvedDescription.isEmpty && cleanMain.isNotEmpty) {
      final compact = cleanMain
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .join(' ');
      resolvedDescription = compact.length <= 240
          ? compact
          : '${compact.substring(0, 240).trimRight()}…';
    }

    return CatalogBookPreview(
      title: resolvedTitle,
      author: resolvedAuthor,
      sourceName: sourceName,
      sourceUrl: finalUri.toString(),
      description: resolvedDescription,
      lastChapter: chapters.isNotEmpty ? chapters.last.title : '',
      languages: [preferTraditional ? 'zh-Hant' : 'zh-Hans'],
      formatsSummary: preferTraditional ? '公開網頁純文字擷取' : '公开网页纯文本提取',
      chapters: chapters,
    );
  }

  /// Extracts a clean [ParsedBook] from a public HTTPS [rawUrl].
  Future<ParsedBook> extractFromUrl(
    String rawUrl, {
    String? fallbackTitle,
    String? fallbackAuthor,
    bool preferTraditional = true,
    int? maxChapters,
    Duration politeDelay = const Duration(milliseconds: 200),
    WebExtractionProgressCallback? onProgress,
  }) async {
    onProgress?.call(0, 1, 'fetch');
    final fetched = await _fetchValidatedResource(rawUrl);
    final finalUri = fetched.finalUri;
    final contentType = fetched.contentType.toLowerCase();
    final lowerPath = finalUri.path.toLowerCase();

    final defaultTitle = (fallbackTitle?.trim().isNotEmpty ?? false)
        ? fallbackTitle!.trim()
        : (finalUri.pathSegments.isNotEmpty
              ? Uri.decodeComponent(finalUri.pathSegments.last)
              : finalUri.host);

    // 1. Direct EPUB file URL.
    if (contentType.contains('application/epub+zip') ||
        lowerPath.endsWith('.epub')) {
      onProgress?.call(1, 1, 'parse');
      return parseEpubInIsolate(
        fetched.bytes,
        fallbackTitle: defaultTitle.replaceAll(
          RegExp(r'\.epub$', caseSensitive: false),
          '',
        ),
      );
    }

    // 2. Direct plain-text file URL.
    if (contentType.contains('text/plain') || lowerPath.endsWith('.txt')) {
      onProgress?.call(1, 1, 'parse');
      return parseTextInIsolate(
        fetched.bytes,
        fallbackTitle: defaultTitle.replaceAll(
          RegExp(r'\.txt$', caseSensitive: false),
          '',
        ),
        author: (fallbackAuthor?.trim().isNotEmpty ?? false)
            ? fallbackAuthor!.trim()
            : '佚名',
        language: preferTraditional ? 'zh-Hant' : 'zh-Hans',
        preferTraditional: preferTraditional,
      );
    }

    // 3. HTML page (single-page reading text or same-origin multi-chapter TOC).
    final html = decodeHtmlBytes(
      fetched.bytes,
      contentTypeHeader: contentType,
      preferTraditional: preferTraditional,
    );

    final restrictionReason = detectAccessRestriction(html);
    if (restrictionReason != null) {
      throw WebAccessRestrictedException(restrictionReason);
    }

    final readable = extractReadableWebBook(html);
    final cleanMain = WebBookCleaning.stripCommonWebNoiseLines(
      readable.content,
    );
    final resolvedTitle = _pickBestTitle(
      extracted: readable.title,
      fallback: fallbackTitle,
      uri: finalUri,
    );
    final resolvedAuthor = _pickBestAuthor(
      extracted: readable.author,
      fallback: fallbackAuthor,
    );

    final chapterLinks = extractSameOriginChapterLinks(
      html,
      finalUri,
      maxChapters: maxChapters,
    );

    final looksLikeToc =
        chapterLinks.length >= 3 &&
        (cleanMain.length < 1800 ||
            (chapterLinks.length >= 6 &&
                cleanMain.length / chapterLinks.length < 180));

    if (looksLikeToc) {
      final chapters = <Chapter>[];
      final total = chapterLinks.length;
      WebAccessRestrictedException? firstRestriction;

      for (var i = 0; i < total; i++) {
        if (i > 0 && politeDelay > Duration.zero) {
          await Future<void>.delayed(politeDelay);
        }
        onProgress?.call(i + 1, total, 'chapter');

        final link = chapterLinks[i];
        try {
          ({Uint8List bytes, Uri finalUri, String contentType}) chapterFetch;
          try {
            chapterFetch = await _fetchValidatedResource(link.uri.toString());
          } on WebBookExtractionException {
            // Retry once after a short delay on transient chapter fetch glitches.
            await Future<void>.delayed(const Duration(milliseconds: 300));
            chapterFetch = await _fetchValidatedResource(link.uri.toString());
          }
          final chapterHtml = decodeHtmlBytes(
            chapterFetch.bytes,
            contentTypeHeader: chapterFetch.contentType,
            preferTraditional: preferTraditional,
          );
          final chapterRestriction = detectAccessRestriction(chapterHtml);
          if (chapterRestriction != null) {
            firstRestriction ??= WebAccessRestrictedException(
              chapterRestriction,
            );
            // Stop politely when a site starts serving verification challenges.
            break;
          }
          final chapterReadable = extractReadableWebBook(chapterHtml);
          final chapterClean = WebBookCleaning.stripCommonWebNoiseLines(
            chapterReadable.content,
          );
          if (chapterClean.length < 20) {
            continue;
          }
          chapters.add(
            Chapter(
              id: 'ch-${chapters.length + 1}',
              title: link.title,
              content: chapterClean,
            ),
          );
        } on WebAccessRestrictedException catch (error) {
          firstRestriction ??= error;
          break;
        } on WebBookExtractionException {
          continue;
        }
      }

      if (chapters.isNotEmpty) {
        return ParsedBook(
          title: resolvedTitle,
          author: resolvedAuthor,
          language: preferTraditional ? 'zh-Hant' : 'zh-Hans',
          chapters: chapters,
          licenseNotice: '來源公開網頁：${finalUri.toString()}',
        );
      }
      if (firstRestriction != null && cleanMain.length < 200) {
        throw firstRestriction;
      }
    }

    onProgress?.call(1, 1, 'parse');
    if (cleanMain.length < 20) {
      throw const WebBookExtractionException(
        '該網頁無法擷取足夠的純文字正文（可能需要瀏覽器動態渲染或登入權限）。',
      );
    }

    final chapters = Chapterizer.split(cleanMain, fallbackTitle: resolvedTitle);
    return ParsedBook(
      title: resolvedTitle,
      author: resolvedAuthor,
      language: preferTraditional ? 'zh-Hant' : 'zh-Hans',
      chapters: chapters,
      licenseNotice: '來源公開網頁：${finalUri.toString()}',
    );
  }

  /// Decodes raw HTML bytes using declared HTTP / `<meta charset>` hints when
  /// present, falling back cleanly to [decodeTextBytes] (UTF-8 / Big5 / GBK).
  static String decodeHtmlBytes(
    Uint8List bytes, {
    String contentTypeHeader = '',
    bool preferTraditional = true,
  }) {
    if (bytes.isEmpty) {
      return '';
    }
    var charsetHint = _extractCharset(contentTypeHeader);
    if (charsetHint == null) {
      final headLen = bytes.length < 2048 ? bytes.length : 2048;
      final asciiHead = latin1.decode(
        Uint8List.sublistView(bytes, 0, headLen),
        allowInvalid: true,
      );
      charsetHint = _extractMetaCharset(asciiHead);
    }

    var effectivePreferTraditional = preferTraditional;
    if (charsetHint != null) {
      final lower = charsetHint.toLowerCase();
      if (lower.contains('gbk') ||
          lower.contains('gb2312') ||
          lower.contains('gb18030')) {
        effectivePreferTraditional = false;
      } else if (lower.contains('big5')) {
        effectivePreferTraditional = true;
      }
    }

    return decodeTextBytes(
      bytes,
      preferTraditional: effectivePreferTraditional,
    ).text;
  }

  /// Detects Cloudflare/Turnstile/CAPTCHA/anti-bot challenge pages or login
  /// walls so the app honestly informs the user instead of importing junk.
  static String? detectAccessRestriction(String html) {
    final lower = html.toLowerCase();

    final hasCloudflareChallenge =
        (lower.contains('just a moment...') &&
            (lower.contains('cloudflare') ||
                lower.contains('cf-chl') ||
                lower.contains('challenge-platform'))) ||
        lower.contains('cf-turnstile') ||
        lower.contains('/cdn-cgi/challenge-platform');
    if (hasCloudflareChallenge) {
      return '此網站啟用了人機驗證或存取限制（Cloudflare Challenge），本應用尊重網站規範不繞過驗證，請改選其他公開來源。';
    }

    final hasCaptcha =
        lower.contains('g-recaptcha') ||
        lower.contains('h-captcha') ||
        lower.contains('verify you are human') ||
        lower.contains('captcha-delivery') ||
        (lower.contains('安全验证') && lower.contains('captcha')) ||
        (lower.contains('人機驗證') && html.length < 15000);
    if (hasCaptcha) {
      return '此網站需要進行人機驗證（CAPTCHA），本應用不支援自動通過驗證，請改選其他公開來源。';
    }

    final strippedLen = htmlToPlainText(html).length;
    if (strippedLen < 350 &&
        (lower.contains('access denied') ||
            lower.contains('enable javascript and cookies to continue') ||
            lower.contains('please sign in to read') ||
            lower.contains('訂閱後閱讀') ||
            lower.contains('請先登入後閱讀') ||
            lower.contains('请先登录后阅读'))) {
      return '此網站要求登入、付費訂閱或禁止自動化擷取，請改選其他公開來源。';
    }

    return null;
  }

  Future<({Uint8List bytes, Uri finalUri, String contentType})>
  _fetchValidatedResource(String rawUrl) async {
    Uri currentUri;
    try {
      currentUri = validateRemotePublicHttpsUri(rawUrl, label: '公開網頁');
    } on AiException catch (error) {
      throw WebBookExtractionException(error.message);
    }

    for (var hop = 0; hop <= maxRedirects; hop++) {
      final request = http.Request('GET', currentUri)
        ..followRedirects = false
        ..headers['User-Agent'] = userAgent
        ..headers['Accept'] = 'text/html,application/xhtml+xml,text/plain,application/epub+zip;q=0.9,*/*;q=0.5'
        ..headers['Accept-Language'] =
            'zh-Hant,zh-Hans;q=0.9,zh;q=0.8,en;q=0.5';

      final http.StreamedResponse response;
      try {
        response = await _client.send(request).timeout(requestTimeout);
      } on TimeoutException {
        throw const WebBookExtractionException('網頁連線逾時，請稍後再試或改選其他來源。');
      } catch (_) {
        throw const WebBookExtractionException('無法連線至該網頁，請檢查網路與網址。');
      }

      final status = response.statusCode;
      if (status >= 300 && status < 400) {
        final location = response.headers['location']?.trim();
        await response.stream.drain<void>();
        if (location == null || location.isEmpty) {
          throw WebBookExtractionException(
            '網頁轉址無效（HTTP $status）。',
            statusCode: status,
          );
        }
        final nextUri = currentUri.resolve(location);
        try {
          currentUri = validateRemotePublicHttpsUri(
            nextUri.toString(),
            label: '公開網頁',
          );
        } on AiException catch (error) {
          throw WebBookExtractionException(error.message);
        }
        continue;
      }

      if (status == 401 || status == 403 || status == 429 || status == 503) {
        await response.stream.drain<void>();
        throw WebAccessRestrictedException(
          '此網站限制存取或需要驗證（HTTP $status），本應用尊重網站規範不繞過限制，請改選其他公開來源。',
          statusCode: status,
        );
      }

      if (status < 200 || status >= 300) {
        await response.stream.drain<void>();
        throw WebBookExtractionException(
          '網頁回應錯誤（HTTP $status）。',
          statusCode: status,
        );
      }

      final contentLength = response.contentLength;
      if (contentLength != null && contentLength > maxBytes) {
        await response.stream.drain<void>();
        throw WebBookExtractionException('遠端檔案大小超過安全上限（$maxBytes bytes）。');
      }

      final builder = BytesBuilder(copy: false);
      var received = 0;
      try {
        await for (final chunk in response.stream.timeout(requestTimeout)) {
          received += chunk.length;
          if (received > maxBytes) {
            throw WebBookExtractionException('網頁下載大小超過安全上限（$maxBytes bytes）。');
          }
          builder.add(chunk);
        }
      } on TimeoutException {
        throw const WebBookExtractionException('讀取網頁內容逾時。');
      }

      return (
        bytes: builder.takeBytes(),
        finalUri: currentUri,
        contentType: response.headers['content-type'] ?? '',
      );
    }

    throw const WebBookExtractionException('網頁轉址次數過多，無法讀取內容。');
  }

  static String? _extractCharset(String contentType) {
    final match = RegExp(
      r'charset\s*=\s*"?([a-zA-Z0-9_-]+)"?',
      caseSensitive: false,
    ).firstMatch(contentType);
    return match?.group(1);
  }

  static String? _extractMetaCharset(String asciiHead) {
    final direct = RegExp(
      r'<meta[^>]+charset\s*=\s*["\x27]?([a-zA-Z0-9_-]+)',
      caseSensitive: false,
    ).firstMatch(asciiHead);
    return direct?.group(1);
  }

  static String _pickBestTitle({
    required String extracted,
    required String? fallback,
    required Uri uri,
  }) {
    final cleanExtracted = extracted.trim();
    if (cleanExtracted.isNotEmpty) {
      // Strip common website title suffixes such as " - 維基文庫" or " | Example".
      final stripped = cleanExtracted
          .split(RegExp(r'\s+[-–—|｜_]\s+'))
          .first
          .trim();
      if (stripped.isNotEmpty) {
        return stripped;
      }
      return cleanExtracted;
    }
    if (fallback != null && fallback.trim().isNotEmpty) {
      return fallback.trim();
    }
    return uri.host;
  }

  static String _pickBestAuthor({
    required String? extracted,
    required String? fallback,
  }) {
    if (extracted != null && extracted.trim().isNotEmpty) {
      return extracted.trim();
    }
    if (fallback != null && fallback.trim().isNotEmpty) {
      return fallback.trim();
    }
    return '佚名';
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

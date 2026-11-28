import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/enough_convert.dart';
import 'package:http/http.dart' as http;

import '../../core/encoding.dart';
import '../../domain/booksource/book_source_model.dart';
import '../../domain/booksource/legado_url_template.dart';
import '../../domain/models/book.dart';
import '../../domain/models/catalog_book_preview.dart';
import '../../domain/models/parsed_book.dart';
import '../../domain/services/book_text_organizer.dart';
import '../../domain/services/search_relevance.dart';
import 'legado_rule_evaluator.dart';

/// Exception thrown when a book source cannot be fetched or yields no readable
/// chapters.
class BookSourceException implements Exception {
  const BookSourceException(this.message);
  final String message;

  @override
  String toString() => 'BookSourceException: $message';
}

/// Progress update emitted while searching across multiple built-in book
/// sources.
class BookSourceSearchProgress {
  const BookSourceSearchProgress({
    required this.scannedCount,
    required this.totalPlanned,
    required this.hitsFound,
  });

  final int scannedCount;
  final int totalPlanned;
  final int hitsFound;
}

/// Executes Legado (`shuyuan`) book sources over HTTP(S) using pure-Dart
/// HTML/JSON rule evaluation (zero WebView, zero dynamic JS execution).
class BookSourceClient {
  BookSourceClient({
    http.Client? httpClient,
    this._searchTimeout = const Duration(seconds: 5),
    this._fetchTimeout = const Duration(seconds: 12),
    this._searchConcurrency = 12,
    this._maxSearchSourcesPerPass = 80,
    this._earlyStopHitThreshold = 20,
    this._maxImportChapters,
    this._chapterFetchConcurrency = 6,
  }) : _http = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  static const String _browserUserAgent =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';
  static const int _maxResponseBytes = 8 * 1024 * 1024; // 8 MB per page
  static const int _maxTocPages = 200;
  static const int _maxContentNextPages = 6;

  final http.Client _http;
  final bool _ownsClient;
  final Duration _searchTimeout;
  final Duration _fetchTimeout;
  final int _searchConcurrency;
  final int _maxSearchSourcesPerPass;
  final int _earlyStopHitThreshold;
  final int? _maxImportChapters;
  final int _chapterFetchConcurrency;

  /// Session health scores: positive = fast/responsive hits, negative = failed.
  final Map<String, int> _healthScore = <String, int>{};

  void close() {
    if (_ownsClient) {
      _http.close();
    }
  }

  /// Encodes query parameters using UTF-8 or GBK (needed by many Chinese
  /// `modules/article/search.php` book sources).
  static String encodeQueryByCharset(String value, String charset) {
    final upper = charset.trim().toUpperCase();
    if (upper == 'GBK' || upper == 'GB2312' || upper == 'GB18030') {
      try {
        final bytes = gbk.encode(value);
        final buf = StringBuffer();
        for (final b in bytes) {
          final isUnreserved =
              (b >= 0x30 && b <= 0x39) ||
              (b >= 0x41 && b <= 0x5A) ||
              (b >= 0x61 && b <= 0x7A) ||
              b == 0x2D ||
              b == 0x5F ||
              b == 0x2E ||
              b == 0x7E;
          if (isUnreserved) {
            buf.writeCharCode(b);
          } else if (b == 0x20) {
            buf.write('+');
          } else {
            buf.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
          }
        }
        return buf.toString();
      } catch (_) {
        return Uri.encodeQueryComponent(value);
      }
    }
    return Uri.encodeQueryComponent(value);
  }

  /// Searches a single [LegadoBookSource] for [query]. Automatically folds
  /// Traditional Chinese queries to Simplified for Mainland Simplified book
  /// sources (with Traditional fallback when needed) and filters out unrelated
  /// site recommendations.
  Future<List<BookSourceSearchHit>> searchSingleSource(
    LegadoBookSource source,
    String query,
  ) async {
    final sanitized = SearchRelevance.sanitizeQuery(query);
    if (sanitized.isEmpty || !source.isExecutable) {
      return const [];
    }

    final simplified = SearchRelevance.toSimplified(sanitized);
    final preferTradQuery = _looksLikeTraditionalSource(source);
    final primaryQuery = preferTradQuery ? sanitized : simplified;

    final primaryHits = await _executeSingleSourceSearch(
      source: source,
      requestKey: primaryQuery,
      originalQuery: sanitized,
    );
    if (primaryHits.isNotEmpty) {
      _recordHealth(source.id, 3);
      return primaryHits;
    }

    // If the user's query had Traditional characters and Simplified returned 0
    // relevant hits (e.g. a Traditional-only site without `.tw`/`.hk` host),
    // retry once with the original script.
    if (simplified != sanitized) {
      final alternateQuery = preferTradQuery ? simplified : sanitized;
      final alternateHits = await _executeSingleSourceSearch(
        source: source,
        requestKey: alternateQuery,
        originalQuery: sanitized,
      );
      if (alternateHits.isNotEmpty) {
        _recordHealth(source.id, 3);
        return alternateHits;
      }
    }

    return const [];
  }

  Future<List<BookSourceSearchHit>> _executeSingleSourceSearch({
    required LegadoBookSource source,
    required String requestKey,
    required String originalQuery,
  }) async {
    final spec = LegadoUrlTemplate.resolve(
      template: source.searchUrl,
      baseUrl: source.cleanBaseUrl,
      key: requestKey,
      page: 1,
      defaultHeaders: source.parseHeaders(),
      encodeQuery: encodeQueryByCharset,
    );
    if (spec == null) {
      return const [];
    }

    final fetched = await _executeRequest(spec, timeout: _searchTimeout);
    if (fetched == null) {
      _recordHealth(source.id, -1);
      return const [];
    }

    return parseSearchResponse(
      source: source,
      responseBody: fetched.body,
      responseUrl: fetched.finalUrl,
      query: originalQuery,
    );
  }

  static bool _looksLikeTraditionalSource(LegadoBookSource source) {
    final lowerUrl = source.cleanBaseUrl.toLowerCase();
    final meta = '${source.name} ${source.group}';
    return lowerUrl.contains('.tw') ||
        lowerUrl.contains('.hk') ||
        meta.contains('繁') ||
        meta.contains('台灣') ||
        meta.contains('台湾') ||
        meta.contains('香港');
  }

  /// Parses raw HTML/JSON from a search response using [source.ruleSearch],
  /// filtering out unrelated site recommendation lists and navigation chrome.
  /// Exposed publicly so unit tests can verify rule parsing deterministically.
  List<BookSourceSearchHit> parseSearchResponse({
    required LegadoBookSource source,
    required String responseBody,
    required String responseUrl,
    required String query,
  }) {
    if (_looksLikeAntiBotChallenge(responseBody)) {
      return const [];
    }

    final evaluator = LegadoRuleEvaluator();
    final root = LegadoRuleEvaluator.parseRoot(responseBody);
    final items = evaluator.evaluateElements(root, source.ruleSearch.bookList);
    final hits = <BookSourceSearchHit>[];
    final seenUrls = <String>{};

    for (final item in items) {
      final itemEvaluator = LegadoRuleEvaluator(
        variables: Map<String, String>.from(evaluator.variables),
      );
      final name = _cleanInline(
        itemEvaluator.evaluateString(item, source.ruleSearch.name),
      );
      if (name.isEmpty) {
        continue;
      }

      final author = _cleanInline(
        itemEvaluator.evaluateString(item, source.ruleSearch.author),
      );

      // Reject unrelated "hot recommendations" / navigation links returned by
      // sites when they have no real match for the user's query.
      if (!SearchRelevance.isRelevantBookSourceHit(
        query: query,
        title: name,
        author: author,
      )) {
        continue;
      }

      final rawBookUrl = source.ruleSearch.bookUrl.trim().isEmpty
          ? responseUrl
          : itemEvaluator.evaluateString(item, source.ruleSearch.bookUrl);
      final resolvedBookUri = LegadoUrlTemplate.resolveAbsoluteUri(
        rawBookUrl,
        baseUrl: responseUrl.isNotEmpty ? responseUrl : source.cleanBaseUrl,
      );
      if (resolvedBookUri == null) {
        continue;
      }
      final bookUrl = resolvedBookUri.toString();
      if (!seenUrls.add(bookUrl)) {
        continue;
      }

      final intro = _cleanInline(
        itemEvaluator.evaluateString(
          item,
          source.ruleSearch.intro,
          asHtmlText: true,
        ),
      );
      final kind = _cleanInline(
        itemEvaluator.evaluateString(item, source.ruleSearch.kind),
      );
      final lastChapter = _cleanInline(
        itemEvaluator.evaluateString(item, source.ruleSearch.lastChapter),
      );
      final wordCount = _cleanInline(
        itemEvaluator.evaluateString(item, source.ruleSearch.wordCount),
      );
      final rawCover = itemEvaluator.evaluateString(
        item,
        source.ruleSearch.coverUrl,
      );
      final coverUrl = rawCover.isEmpty
          ? ''
          : (LegadoUrlTemplate.resolveAbsoluteUri(
                  rawCover,
                  baseUrl: responseUrl.isNotEmpty
                      ? responseUrl
                      : source.cleanBaseUrl,
                )?.toString() ??
                '');

      hits.add(
        BookSourceSearchHit(
          sourceId: source.id,
          sourceName: source.name,
          bookName: name,
          bookUrl: bookUrl,
          author: author,
          coverUrl: coverUrl,
          intro: intro,
          kind: kind,
          lastChapter: lastChapter,
          wordCount: wordCount,
        ),
      );
      if (hits.length >= 12) {
        break;
      }
    }

    // Some sites redirect directly to the book detail page on an exact match.
    if (hits.isEmpty && source.ruleBookInfo.name.trim().isNotEmpty) {
      final directName = _cleanInline(
        evaluator.evaluateString(root, source.ruleBookInfo.name),
      );
      final directAuthor = _cleanInline(
        evaluator.evaluateString(root, source.ruleBookInfo.author),
      );
      if (directName.isNotEmpty &&
          SearchRelevance.isRelevantBookSourceHit(
            query: query,
            title: directName,
            author: directAuthor,
          )) {
        final directIntro = _cleanInline(
          evaluator.evaluateString(
            root,
            source.ruleBookInfo.intro,
            asHtmlText: true,
          ),
        );
        hits.add(
          BookSourceSearchHit(
            sourceId: source.id,
            sourceName: source.name,
            bookName: directName,
            bookUrl: responseUrl,
            author: directAuthor,
            intro: directIntro,
          ),
        );
      }
    }

    return hits;
  }

  /// Searches across [sources] in priority order with bounded concurrency and
  /// precision-aware early stop once enough strong matches are gathered.
  Future<List<BookSourceSearchHit>> searchAcrossSources({
    required List<LegadoBookSource> sources,
    required String query,
    void Function(BookSourceSearchProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final sanitized = SearchRelevance.sanitizeQuery(query);
    if (sanitized.isEmpty || sources.isEmpty) {
      return const [];
    }

    final prioritized = _prioritizeSources(
      sources.where((s) => s.isExecutable).toList(),
    );
    if (prioritized.isEmpty) {
      return const [];
    }

    final planned = prioritized.take(_maxSearchSourcesPerPass).toList();
    final allHits = <BookSourceSearchHit>[];
    final seenBookUrls = <String>{};
    var scanned = 0;
    var batchesScanned = 0;
    var strongMatches = 0;

    for (
      var offset = 0;
      offset < planned.length;
      offset += _searchConcurrency
    ) {
      if (isCancelled?.call() == true) {
        break;
      }
      final batchEnd = (offset + _searchConcurrency).clamp(0, planned.length);
      final batch = planned.sublist(offset, batchEnd);

      final batchResults = await Future.wait(
        batch.map((src) async {
          try {
            return await searchSingleSource(src, sanitized);
          } catch (_) {
            _recordHealth(src.id, -1);
            return const <BookSourceSearchHit>[];
          }
        }),
      );

      scanned += batch.length;
      batchesScanned++;
      for (final hits in batchResults) {
        for (final hit in hits) {
          if (seenBookUrls.add(hit.bookUrl)) {
            allHits.add(hit);
            final score = _scoreHit(hit, sanitized);
            if (SearchRelevance.isStrongMatch(score)) {
              strongMatches++;
            }
          }
        }
      }

      onProgress?.call(
        BookSourceSearchProgress(
          scannedCount: scanned,
          totalPlanned: planned.length,
          hitsFound: allHits.length,
        ),
      );

      // Avoid stopping prematurely on loose/partial matches from a single
      // batch; require strong matches across multiple sources before stopping.
      final hasEnoughStrong = strongMatches >= 6 && batchesScanned >= 2;
      final hasEnoughTotal =
          allHits.length >= _earlyStopHitThreshold &&
          strongMatches >= 2 &&
          batchesScanned >= 2;
      if (hasEnoughStrong || hasEnoughTotal) {
        break;
      }
    }

    // Rank by multi-signal relevance score (exact title + author match first,
    // preferring clean titles and complete metadata over loose spin-offs).
    final indexed = [
      for (var i = 0; i < allHits.length; i++)
        (index: i, hit: allHits[i], score: _scoreHit(allHits[i], sanitized)),
    ];
    indexed.sort((a, b) {
      if (a.score != b.score) {
        return b.score.compareTo(a.score);
      }
      return a.index.compareTo(b.index);
    });

    return [for (final e in indexed) e.hit];
  }

  static int _scoreHit(BookSourceSearchHit hit, String query) {
    return SearchRelevance.scoreResult(
      query: query,
      title: hit.bookName,
      author: hit.author,
      description: hit.intro,
      sourceUrl: hit.bookUrl,
      catalogId: 'book_source',
      hasLastChapter: hit.lastChapter.trim().isNotEmpty,
    );
  }

  /// Quickly fetches book metadata (title, author, synopsis, category, word
  /// count, latest chapter) and the full chapter title directory from [source]
  /// WITHOUT downloading chapter bodies, so readers can inspect and verify the
  /// exact edition before importing.
  Future<CatalogBookPreview> fetchBookPreview({
    required LegadoBookSource source,
    required String bookUrl,
    required String fallbackTitle,
    String? fallbackAuthor,
    String fallbackDescription = '',
    bool preferTraditional = true,
  }) async {
    final headers = source.parseHeaders();
    final infoSpec = LegadoUrlTemplate.resolve(
      template: bookUrl,
      baseUrl: source.cleanBaseUrl,
      defaultHeaders: headers,
      encodeQuery: encodeQueryByCharset,
    );
    if (infoSpec == null) {
      throw BookSourceException(preferTraditional ? '書源書籍網址無效。' : '书源书籍网址无效。');
    }

    final infoResponse = await _executeRequest(
      infoSpec,
      timeout: _fetchTimeout,
    );
    if (infoResponse == null || _looksLikeAntiBotChallenge(infoResponse.body)) {
      throw BookSourceException(
        preferTraditional
            ? '書源網站（${source.name}）暫時無法連線或觸發驗證，請改選其他結果。'
            : '书源网站（${source.name}）暂时无法连接或触发验证，请改选其他结果。',
      );
    }

    final infoEvaluator = LegadoRuleEvaluator();
    final infoRoot = LegadoRuleEvaluator.parseRoot(infoResponse.body);
    if (source.ruleBookInfo.init.trim().isNotEmpty) {
      infoEvaluator.evaluateString(infoRoot, source.ruleBookInfo.init);
    }

    final resolvedTitle = _firstNonEmpty([
      _cleanInline(
        infoEvaluator.evaluateString(infoRoot, source.ruleBookInfo.name),
      ),
      fallbackTitle.trim(),
    ]);
    final resolvedAuthor = _firstNonEmpty([
      _cleanInline(
        infoEvaluator.evaluateString(infoRoot, source.ruleBookInfo.author),
      ),
      (fallbackAuthor ?? '').trim(),
      '佚名',
    ]);
    final resolvedIntro = _firstNonEmpty([
      _cleanInline(
        infoEvaluator.evaluateString(
          infoRoot,
          source.ruleBookInfo.intro,
          asHtmlText: true,
        ),
      ),
      fallbackDescription.trim(),
    ]);
    final resolvedKind = _cleanInline(
      infoEvaluator.evaluateString(infoRoot, source.ruleBookInfo.kind),
    );
    final resolvedLastChapter = _cleanInline(
      infoEvaluator.evaluateString(infoRoot, source.ruleBookInfo.lastChapter),
    );
    final resolvedWordCount = _cleanInline(
      infoEvaluator.evaluateString(infoRoot, source.ruleBookInfo.wordCount),
    );

    var tocBody = infoResponse.body;
    var tocUrl = infoResponse.finalUrl;

    if (source.ruleBookInfo.tocUrl.trim().isNotEmpty) {
      final rawTocUrl = infoEvaluator.evaluateString(
        infoRoot,
        source.ruleBookInfo.tocUrl,
      );
      final resolvedTocUri = LegadoUrlTemplate.resolveAbsoluteUri(
        rawTocUrl,
        baseUrl: infoResponse.finalUrl,
      );
      if (resolvedTocUri != null &&
          resolvedTocUri.toString() != infoResponse.finalUrl) {
        final tocSpec = LegadoUrlTemplate.resolve(
          template: resolvedTocUri.toString(),
          baseUrl: source.cleanBaseUrl,
          defaultHeaders: headers,
          encodeQuery: encodeQueryByCharset,
        );
        if (tocSpec != null) {
          final fetchedToc = await _executeRequest(
            tocSpec,
            timeout: _fetchTimeout,
          );
          if (fetchedToc != null &&
              !_looksLikeAntiBotChallenge(fetchedToc.body)) {
            tocBody = fetchedToc.body;
            tocUrl = fetchedToc.finalUrl;
          }
        }
      }
    }

    final tocEntries = await _collectTocEntries(
      source: source,
      initialBody: tocBody,
      initialUrl: tocUrl,
      headers: headers,
      maxEntries: null,
    );

    return CatalogBookPreview(
      title: resolvedTitle.isEmpty ? '未命名書籍' : resolvedTitle,
      author: resolvedAuthor,
      sourceName: source.name,
      sourceUrl: bookUrl,
      description: resolvedIntro,
      kind: resolvedKind,
      lastChapter: resolvedLastChapter.isNotEmpty
          ? resolvedLastChapter
          : (tocEntries.isNotEmpty ? tocEntries.last.title : ''),
      wordCount: resolvedWordCount,
      languages: [preferTraditional ? 'zh-Hant' : 'zh-Hans'],
      chapters: [
        for (final entry in tocEntries)
          PreviewChapterItem(title: entry.title, url: entry.url),
      ],
    );
  }

  /// Fetches book info, chapter TOC, and chapter bodies from [source] for
  /// [bookUrl] and returns a local [ParsedBook] ready for native reading.
  Future<ParsedBook> fetchBook({
    required LegadoBookSource source,
    required String bookUrl,
    required String fallbackTitle,
    String? fallbackAuthor,
    String fallbackDescription = '',
    bool preferTraditional = true,
    void Function(int done, int total, String stage)? onProgress,
  }) async {
    onProgress?.call(0, 0, 'info');

    final headers = source.parseHeaders();
    final infoSpec = LegadoUrlTemplate.resolve(
      template: bookUrl,
      baseUrl: source.cleanBaseUrl,
      defaultHeaders: headers,
      encodeQuery: encodeQueryByCharset,
    );
    if (infoSpec == null) {
      throw BookSourceException(preferTraditional ? '書源書籍網址無效。' : '书源书籍网址无效。');
    }

    final infoResponse = await _executeRequest(
      infoSpec,
      timeout: _fetchTimeout,
    );
    if (infoResponse == null || _looksLikeAntiBotChallenge(infoResponse.body)) {
      throw BookSourceException(
        preferTraditional
            ? '書源網站（${source.name}）暫時無法連線或觸發驗證，請改選其他書源。'
            : '书源网站（${source.name}）暂时无法连接或触发验证，请改选其他书源。',
      );
    }

    final infoEvaluator = LegadoRuleEvaluator();
    final infoRoot = LegadoRuleEvaluator.parseRoot(infoResponse.body);

    if (source.ruleBookInfo.init.trim().isNotEmpty) {
      // Run init rule for side effects like `@put:{...}`.
      infoEvaluator.evaluateString(infoRoot, source.ruleBookInfo.init);
    }

    final resolvedTitle = _firstNonEmpty([
      _cleanInline(
        infoEvaluator.evaluateString(infoRoot, source.ruleBookInfo.name),
      ),
      fallbackTitle.trim(),
    ]);
    final resolvedAuthor = _firstNonEmpty([
      _cleanInline(
        infoEvaluator.evaluateString(infoRoot, source.ruleBookInfo.author),
      ),
      (fallbackAuthor ?? '').trim(),
      '佚名',
    ]);
    final resolvedIntro = _firstNonEmpty([
      _cleanInline(
        infoEvaluator.evaluateString(
          infoRoot,
          source.ruleBookInfo.intro,
          asHtmlText: true,
        ),
      ),
      fallbackDescription.trim(),
    ]);

    // Determine TOC URL (either dedicated tocUrl or same page as book info).
    onProgress?.call(0, 0, 'toc');
    var tocBody = infoResponse.body;
    var tocUrl = infoResponse.finalUrl;

    if (source.ruleBookInfo.tocUrl.trim().isNotEmpty) {
      final rawTocUrl = infoEvaluator.evaluateString(
        infoRoot,
        source.ruleBookInfo.tocUrl,
      );
      final resolvedTocUri = LegadoUrlTemplate.resolveAbsoluteUri(
        rawTocUrl,
        baseUrl: infoResponse.finalUrl,
      );
      if (resolvedTocUri != null &&
          resolvedTocUri.toString() != infoResponse.finalUrl) {
        final tocSpec = LegadoUrlTemplate.resolve(
          template: resolvedTocUri.toString(),
          baseUrl: source.cleanBaseUrl,
          defaultHeaders: headers,
          encodeQuery: encodeQueryByCharset,
        );
        if (tocSpec != null) {
          final fetchedToc = await _executeRequest(
            tocSpec,
            timeout: _fetchTimeout,
          );
          if (fetchedToc != null &&
              !_looksLikeAntiBotChallenge(fetchedToc.body)) {
            tocBody = fetchedToc.body;
            tocUrl = fetchedToc.finalUrl;
          }
        }
      }
    }

    final tocEntries = await _collectTocEntries(
      source: source,
      initialBody: tocBody,
      initialUrl: tocUrl,
      headers: headers,
      maxEntries: _maxImportChapters,
      onPageCollected: (count) => onProgress?.call(count, 0, 'toc'),
    );

    if (tocEntries.isEmpty) {
      throw BookSourceException(
        preferTraditional
            ? '書源（${source.name}）未能解析出有效目錄章節，請嘗試其他書源。'
            : '书源（${source.name}）未能解析出有效目录章节，请尝试其他书源。',
      );
    }

    final limitedEntries = _maxImportChapters == null
        ? tocEntries
        : tocEntries.take(_maxImportChapters).toList();
    final total = limitedEntries.length;
    onProgress?.call(0, total, 'chapter');

    // Fetch chapters with polite bounded concurrency while preserving order.
    final fetchedContents = List<String?>.filled(total, null);
    var completed = 0;

    for (var start = 0; start < total; start += _chapterFetchConcurrency) {
      final end = (start + _chapterFetchConcurrency).clamp(0, total);
      await Future.wait([
        for (var i = start; i < end; i++)
          () async {
            final entry = limitedEntries[i];
            final body = await _fetchSingleChapterText(
              source: source,
              chapterUrl: entry.url,
              chapterTitle: entry.title,
              headers: headers,
            );
            fetchedContents[i] = body;
            completed++;
            onProgress?.call(completed, total, 'chapter');
          }(),
      ]);
    }

    final chapters = <Chapter>[];
    for (var i = 0; i < total; i++) {
      final content = fetchedContents[i]?.trim() ?? '';
      if (content.isEmpty) {
        continue;
      }
      chapters.add(
        Chapter(
          id: 'ch_${chapters.length + 1}',
          title: limitedEntries[i].title,
          content: content,
        ),
      );
    }

    if (chapters.isEmpty) {
      throw BookSourceException(
        preferTraditional
            ? '書源（${source.name}）未能成功擷取章節正文，請改選其他書源。'
            : '书源（${source.name}）未能成功抓取章节正文，请改选其他书源。',
      );
    }

    return ParsedBook(
      title: resolvedTitle.isEmpty ? '未命名書籍' : resolvedTitle,
      author: resolvedAuthor,
      language: preferTraditional ? 'zh-Hant' : 'zh-Hans',
      description: resolvedIntro,
      chapters: chapters,
    );
  }

  /// Extracts chapter entries from a TOC HTML/JSON page (exposed for tests).
  List<BookSourceChapterEntry> parseTocPage({
    required LegadoBookSource source,
    required String responseBody,
    required String pageUrl,
  }) {
    final evaluator = LegadoRuleEvaluator();
    final root = LegadoRuleEvaluator.parseRoot(responseBody);
    final nodes = evaluator.evaluateElements(root, source.ruleToc.chapterList);
    final entries = <BookSourceChapterEntry>[];

    for (final node in nodes) {
      final itemEval = LegadoRuleEvaluator();
      final title = _cleanInline(
        itemEval.evaluateString(node, source.ruleToc.chapterName),
      );
      if (title.isEmpty) {
        continue;
      }
      final rawUrl = source.ruleToc.chapterUrl.trim().isEmpty
          ? pageUrl
          : itemEval.evaluateString(node, source.ruleToc.chapterUrl);
      final resolvedUri = LegadoUrlTemplate.resolveAbsoluteUri(
        rawUrl,
        baseUrl: pageUrl,
      );
      if (resolvedUri == null) {
        continue;
      }
      entries.add(
        BookSourceChapterEntry(title: title, url: resolvedUri.toString()),
      );
    }
    return entries;
  }

  /// Extracts and cleans chapter body text from a chapter page (exposed for
  /// tests).
  String parseChapterContent({
    required LegadoBookSource source,
    required String responseBody,
    String? chapterTitle,
  }) {
    final evaluator = LegadoRuleEvaluator();
    final root = LegadoRuleEvaluator.parseRoot(responseBody);
    var extracted = evaluator.evaluateString(
      root,
      source.ruleContent.content,
      asHtmlText: true,
    );
    if (extracted.isEmpty) {
      return '';
    }
    if (source.ruleContent.replaceRegex.trim().isNotEmpty) {
      extracted = LegadoRuleEvaluator.applyReplaceRegex(
        extracted,
        source.ruleContent.replaceRegex,
      );
    }
    return BookTextOrganizer.cleanDeterministically(
      extracted,
      chapterTitle: chapterTitle,
    );
  }

  Future<List<BookSourceChapterEntry>> _collectTocEntries({
    required LegadoBookSource source,
    required String initialBody,
    required String initialUrl,
    required Map<String, String> headers,
    int? maxEntries,
    void Function(int collectedCount)? onPageCollected,
  }) async {
    final collected = <BookSourceChapterEntry>[];
    final seenChapterUrls = <String>{};
    final visitedTocPages = <String>{initialUrl};

    var currentBody = initialBody;
    var currentUrl = initialUrl;

    for (var page = 0; page < _maxTocPages; page++) {
      final pageEntries = parseTocPage(
        source: source,
        responseBody: currentBody,
        pageUrl: currentUrl,
      );
      var addedOnPage = 0;
      for (final entry in pageEntries) {
        if (seenChapterUrls.add(entry.url)) {
          collected.add(entry);
          addedOnPage++;
          if (maxEntries != null && collected.length >= maxEntries) {
            break;
          }
        }
      }
      onPageCollected?.call(collected.length);

      if ((maxEntries != null && collected.length >= maxEntries) ||
          source.ruleToc.nextTocUrl.trim().isEmpty ||
          (page > 0 && addedOnPage == 0)) {
        break;
      }

      final eval = LegadoRuleEvaluator();
      final root = LegadoRuleEvaluator.parseRoot(currentBody);
      final rawNext = eval.evaluateString(root, source.ruleToc.nextTocUrl);
      final nextUri = LegadoUrlTemplate.resolveAbsoluteUri(
        rawNext,
        baseUrl: currentUrl,
      );
      if (nextUri == null || !visitedTocPages.add(nextUri.toString())) {
        break;
      }

      final nextSpec = LegadoUrlTemplate.resolve(
        template: nextUri.toString(),
        baseUrl: source.cleanBaseUrl,
        defaultHeaders: headers,
        encodeQuery: encodeQueryByCharset,
      );
      if (nextSpec == null) {
        break;
      }
      final fetchedNext = await _executeRequest(
        nextSpec,
        timeout: _fetchTimeout,
      );
      if (fetchedNext == null || _looksLikeAntiBotChallenge(fetchedNext.body)) {
        break;
      }
      currentBody = fetchedNext.body;
      currentUrl = fetchedNext.finalUrl;
    }

    return collected;
  }

  Future<String?> _fetchSingleChapterText({
    required LegadoBookSource source,
    required String chapterUrl,
    required String chapterTitle,
    required Map<String, String> headers,
  }) async {
    final visited = <String>{chapterUrl};
    final parts = <String>[];
    var currentUrl = chapterUrl;

    for (var page = 0; page < _maxContentNextPages; page++) {
      final spec = LegadoUrlTemplate.resolve(
        template: currentUrl,
        baseUrl: source.cleanBaseUrl,
        defaultHeaders: headers,
        encodeQuery: encodeQueryByCharset,
      );
      if (spec == null) {
        break;
      }
      var response = await _executeRequest(spec, timeout: _fetchTimeout);
      if (response == null) {
        // Retry once after a brief backoff on transient network hiccups so
        // chapters are not silently dropped mid-book.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        response = await _executeRequest(spec, timeout: _fetchTimeout);
      }
      if (response == null || _looksLikeAntiBotChallenge(response.body)) {
        break;
      }

      final chunk = parseChapterContent(
        source: source,
        responseBody: response.body,
        chapterTitle: page == 0 ? chapterTitle : null,
      );
      if (chunk.isNotEmpty) {
        parts.add(chunk);
      }

      if (source.ruleContent.nextContentUrl.trim().isEmpty) {
        break;
      }
      final eval = LegadoRuleEvaluator();
      final root = LegadoRuleEvaluator.parseRoot(response.body);
      final rawNext = eval.evaluateString(
        root,
        source.ruleContent.nextContentUrl,
      );
      final nextUri = LegadoUrlTemplate.resolveAbsoluteUri(
        rawNext,
        baseUrl: response.finalUrl,
      );
      if (nextUri == null || !visited.add(nextUri.toString())) {
        break;
      }
      // Stop if nextContentUrl points to the next chapter instead of page 2 of
      // the same chapter (heuristic: only follow if URL shares path stem or
      // contains pagination markers like `_2`, `page=`, `p=`).
      final nextStr = nextUri.toString();
      if (!_looksLikeSameChapterNextPage(currentUrl, nextStr)) {
        break;
      }
      currentUrl = nextStr;
    }

    if (parts.isEmpty) {
      return null;
    }
    return parts.join('\n\n');
  }

  static bool _looksLikeSameChapterNextPage(String currentUrl, String nextUrl) {
    final currentUri = Uri.tryParse(currentUrl);
    final nextUri = Uri.tryParse(nextUrl);
    if (currentUri == null || nextUri == null) {
      return false;
    }
    if (currentUri.host != nextUri.host) {
      return false;
    }
    if (nextUri.queryParameters.containsKey('page') ||
        nextUri.queryParameters.containsKey('p')) {
      return true;
    }
    final curStem = currentUri.path.replaceAll(
      RegExp(r'(_\d+)?\.(html?|shtml|php)$', caseSensitive: false),
      '',
    );
    return curStem.isNotEmpty && nextUri.path.startsWith('${curStem}_');
  }

  Future<({String body, String finalUrl})?> _executeRequest(
    LegadoHttpRequestSpec spec, {
    required Duration timeout,
  }) async {
    try {
      final request = http.Request(spec.method, spec.uri);
      request.headers['User-Agent'] = _browserUserAgent;
      request.headers['Accept'] =
          'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8';
      request.headers['Accept-Language'] = 'zh-CN,zh;q=0.9,zh-TW;q=0.8';
      request.headers.addAll(spec.headers);

      if (spec.method == 'POST' && spec.body != null) {
        final contentType = request.headers.entries
            .where((e) => e.key.toLowerCase() == 'content-type')
            .map((e) => e.value)
            .firstOrNull;
        if (contentType == null) {
          request.headers['Content-Type'] =
              spec.body!.trimLeft().startsWith('{')
              ? 'application/json; charset=utf-8'
              : 'application/x-www-form-urlencoded';
        }
        request.bodyBytes = utf8.encode(spec.body!);
      }

      final streamed = await _http.send(request).timeout(timeout);
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        await streamed.stream.drain<void>();
        return null;
      }

      final bytes = await _readBoundedBytes(streamed.stream);
      if (bytes == null || bytes.isEmpty) {
        return null;
      }

      final declaredCharset = _extractCharset(streamed.headers['content-type']);
      final decoded = _decodeResponseBytes(
        bytes,
        declaredCharset: declaredCharset,
      );
      final finalUrl = streamed.request?.url.toString() ?? spec.uri.toString();
      return (body: decoded, finalUrl: finalUrl);
    } catch (_) {
      return null;
    }
  }

  static String _decodeResponseBytes(
    Uint8List bytes, {
    String? declaredCharset,
  }) {
    final upper = declaredCharset?.trim().toUpperCase();
    if (upper == 'GBK' || upper == 'GB2312' || upper == 'GB18030') {
      try {
        return const GbkCodec(allowInvalid: true).decode(bytes);
      } catch (_) {
        // Fall through to auto-detection.
      }
    } else if (upper == 'BIG5' || upper == 'BIG5-HKSCS') {
      try {
        return const Big5Codec(allowInvalid: true).decode(bytes);
      } catch (_) {
        // Fall through to auto-detection.
      }
    }
    return decodeTextBytes(bytes, preferTraditional: false).text;
  }

  Future<Uint8List?> _readBoundedBytes(http.ByteStream stream) async {
    final builder = BytesBuilder(copy: false);
    var total = 0;
    await for (final chunk in stream) {
      total += chunk.length;
      if (total > _maxResponseBytes) {
        return null;
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  List<LegadoBookSource> _prioritizeSources(List<LegadoBookSource> sources) {
    final indexed = [
      for (var i = 0; i < sources.length; i++) (index: i, source: sources[i]),
    ];
    indexed.sort((a, b) {
      final healthA = _healthScore[a.source.id] ?? 0;
      final healthB = _healthScore[b.source.id] ?? 0;
      if (healthA != healthB) {
        return healthB.compareTo(healthA);
      }
      // Prefer verified/featured groups & HTTPS sources first.
      final bonusA = _sourceQualityBonus(a.source);
      final bonusB = _sourceQualityBonus(b.source);
      if (bonusA != bonusB) {
        return bonusB.compareTo(bonusA);
      }
      if (a.source.weight != b.source.weight) {
        return b.source.weight.compareTo(a.source.weight);
      }
      return a.index.compareTo(b.index);
    });
    return [for (final e in indexed) e.source];
  }

  static int _sourceQualityBonus(LegadoBookSource source) {
    var score = 0;
    if (source.isHttps) {
      score += 4;
    }
    final group = source.group;
    if (group.contains('校验可用') ||
        group.contains('精选') ||
        group.contains('优质') ||
        group.contains('精品')) {
      score += 5;
    }
    if (source.respondTime > 0 && source.respondTime < 5000) {
      score += 2;
    }
    return score;
  }

  void _recordHealth(String sourceId, int delta) {
    final next = ((_healthScore[sourceId] ?? 0) + delta).clamp(-5, 20);
    _healthScore[sourceId] = next;
  }

  static bool _looksLikeAntiBotChallenge(String html) {
    final lower = html.toLowerCase();
    return lower.contains('cf-browser-verification') ||
        lower.contains('just a moment...') ||
        lower.contains('challenge-platform') ||
        lower.contains('checking your browser before accessing') ||
        lower.contains('verify you are human');
  }

  static String? _extractCharset(String? contentType) {
    if (contentType == null) {
      return null;
    }
    final match = RegExp(
      r'charset\s*=\s*([a-zA-Z0-9_\-]+)',
      caseSensitive: false,
    ).firstMatch(contentType);
    return match?.group(1);
  }

  static String _cleanInline(String raw) {
    return raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _firstNonEmpty(List<String> candidates) {
    for (final c in candidates) {
      if (c.trim().isNotEmpty) {
        return c.trim();
      }
    }
    return '';
  }
}

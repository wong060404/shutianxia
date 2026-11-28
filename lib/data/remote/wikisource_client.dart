import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/html_text.dart';
import '../../domain/models/book.dart';
import '../../domain/models/catalog_book.dart';
import '../../domain/models/catalog_book_preview.dart';
import '../../domain/models/parsed_book.dart';
import '../../domain/services/catalog_client.dart';
import '../../domain/services/chapterizer.dart';
import '../../domain/services/web_book_cleaning.dart';
import 'ai_client.dart';

/// Legal Chinese public-domain [CatalogClient] backed by the official Wikimedia
/// MediaWiki API (`zh.wikisource.org`), supporting both single-page classics
/// and multi-chapter subpage assembly.
class WikisourceCatalogClient implements CatalogClient {
  WikisourceCatalogClient({
    http.Client? client,
    this.apiBaseUrl = 'https://zh.wikisource.org/w/api.php',
    this.wikiBaseUrl = 'https://zh.wikisource.org/wiki',
    this.userAgent = 'ShuTianXia/0.1.0 (https://github.com/wong060404/shutianxia; local-first reader)',
    this.searchTimeout = const Duration(seconds: 8),
    this.downloadTimeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  static const List<
    ({String title, String author, String descHant, String descHans})
  >
  _curatedClassics = [
    (
      title: '三國演義',
      author: '羅貫中',
      descHant: '中國古典四大名著之一，描寫東漢末年至西晉初年的群雄逐鹿。',
      descHans: '中国古典四大名著之一，描写东汉末年至西晋初年的群雄逐鹿。',
    ),
    (
      title: '紅樓夢',
      author: '曹雪芹',
      descHant: '古典長篇世情小說巔峰之作，寫賈史王薛四大家族興衰。',
      descHans: '古典长篇世情小说巅峰之作，写贾史王薛四大家族兴衰。',
    ),
    (
      title: '西遊記',
      author: '吳承恩',
      descHant: '神魔章回小說經典，記敘唐僧師徒西行取經歷經九九八十一難。',
      descHans: '神魔章回小说经典，记叙唐僧师徒西行取经历经九九八十一难。',
    ),
    (
      title: '水滸傳',
      author: '施耐庵',
      descHant: '北宋末年梁山泊一百零八位好漢聚義反抗官府的傳奇史詩。',
      descHans: '北宋末年梁山泊一百零八位好汉聚义反抗官府的传奇史诗。',
    ),
    (
      title: '史記',
      author: '司馬遷',
      descHant: '中國第一部紀傳體通史，「史家之絕唱，無韻之離騷」。',
      descHans: '中国第一部纪传体通史，“史家之绝唱，无韵之离骚”。',
    ),
    (
      title: '詩經',
      author: '先秦佚名',
      descHant: '中國最早的詩歌總集，收錄風、雅、頌三百零五篇。',
      descHans: '中国最早的诗歌总集，收录风、雅、颂三百零五篇。',
    ),
    (
      title: '道德經',
      author: '老子',
      descHant: '道家哲學根本經典，五千言論道論德，涵蓋宇宙人生智慧。',
      descHans: '道家哲学根本经典，五千言论道论德，涵盖宇宙人生智慧。',
    ),
    (
      title: '孫子兵法',
      author: '孫武',
      descHant: '兵學聖典十三篇，歷代將帥推崇的謀略與戰略名著。',
      descHans: '兵学圣典十三篇，历代将帅推崇的谋略与战略名著。',
    ),
    (
      title: '聊齋誌異',
      author: '蒲松齡',
      descHant: '清代文言短篇志怪小說集，借狐鬼花妖諷喻世態人情。',
      descHans: '清代文言短篇志怪小说集，借狐鬼花妖讽喻世态人情。',
    ),
    (
      title: '世說新語',
      author: '劉義慶',
      descHant: '魏晉南北朝志人小說代表作，展現名士風度與清談雅趣。',
      descHans: '魏晋南北朝志人小说代表作，展现名士风度与清谈雅趣。',
    ),
    (
      title: '唐詩三百首',
      author: '蘅塘退士 編',
      descHant: '流傳最廣的唐代詩歌選本，收錄李白、杜甫、王維等名家佳作。',
      descHans: '流传最广的唐代诗歌选本，收录李白、杜甫、王维等名家佳作。',
    ),
    (
      title: '古文觀止',
      author: '吳楚材、吳調侯 編',
      descHant: '精選先秦至明代經典散文二百餘篇，歷代古文讀本典範。',
      descHans: '精选先秦至明代经典散文二百余篇，历代古文读本典范。',
    ),
  ];

  final http.Client _client;
  final bool _ownsClient;
  final String apiBaseUrl;
  final String wikiBaseUrl;
  final String userAgent;
  final Duration searchTimeout;
  final Duration downloadTimeout;

  @override
  String get catalogId => 'wikisource';

  @override
  String get displayName => '維基文庫';

  static String _variantFor(String? languageCode) {
    final lower = (languageCode ?? '').toLowerCase();
    if (lower.contains('hans') || lower == 'zh-cn' || lower == 'zh-sg') {
      return 'zh-hans';
    }
    return 'zh-hant';
  }

  @override
  Future<CatalogSearchResult> search({
    required String query,
    String? languageCode = 'zh-Hant',
    String? cursor,
  }) async {
    final trimmed = query.trim();
    final variant = _variantFor(languageCode);
    final preferTraditional = variant == 'zh-hant';

    if (trimmed.isEmpty) {
      return _searchCuratedClassics(
        variant: variant,
        preferTraditional: preferTraditional,
      );
    }

    final offset = int.tryParse(cursor ?? '') ?? 0;
    final uri = Uri.parse(apiBaseUrl).replace(
      queryParameters: {
        'action': 'query',
        'list': 'search',
        'srsearch': trimmed,
        'srnamespace': '0',
        'srlimit': '25',
        if (offset > 0) 'sroffset': '$offset',
        'format': 'json',
        'formatversion': '2',
        'variant': variant,
      },
    );

    final decoded = await _getJson(uri, timeout: searchTimeout);
    final queryObj = decoded['query'];
    if (queryObj is! Map<String, dynamic>) {
      return CatalogSearchResult(items: const [], hasMore: false);
    }
    final searchList = (queryObj['search'] as List<dynamic>?) ?? const [];

    final seenRoots = <String>{};
    final items = <CatalogBook>[];
    for (final raw in searchList) {
      if (raw is! Map<String, dynamic>) {
        continue;
      }
      final rawTitle = (raw['title'] as String?)?.trim() ?? '';
      if (rawTitle.isEmpty) {
        continue;
      }
      // Collapse chapter subpages (`三國演義/第001回`) to the root work (`三國演義`).
      final rootTitle = rawTitle.contains('/')
          ? rawTitle.split('/').first.trim()
          : rawTitle;
      if (rootTitle.isEmpty || !seenRoots.add(rootTitle)) {
        continue;
      }

      final rawSnippet = (raw['snippet'] as String?) ?? '';
      final cleanSnippet = htmlToPlainText(rawSnippet)
          .replaceAll('\n', ' ')
          .trim();
      final pageUrl = '$wikiBaseUrl/${Uri.encodeComponent(rootTitle)}';

      items.add(
        CatalogBook(
          catalogId: catalogId,
          externalId: rootTitle,
          title: rootTitle,
          authors: const [],
          languages: [preferTraditional ? 'zh-Hant' : 'zh-Hans'],
          copyright: false,
          webUrl: pageUrl,
          description: cleanSnippet,
          sourceUrl: pageUrl,
          sourceName: displayName,
        ),
      );
    }

    final cont = decoded['continue'];
    String? nextCursor;
    if (cont is Map<String, dynamic> && cont['sroffset'] != null) {
      nextCursor = cont['sroffset'].toString();
    }

    return CatalogSearchResult(
      items: items,
      hasMore: nextCursor != null && nextCursor.isNotEmpty,
      nextCursor: nextCursor,
    );
  }

  Future<CatalogSearchResult> _searchCuratedClassics({
    required String variant,
    required bool preferTraditional,
  }) async {
    final titlesParam = _curatedClassics.map((c) => c.title).join('|');
    final uri = Uri.parse(apiBaseUrl).replace(
      queryParameters: {
        'action': 'query',
        'titles': titlesParam,
        'prop': 'info',
        'inprop': 'url',
        'redirects': '1',
        'format': 'json',
        'formatversion': '2',
        'variant': variant,
      },
    );

    // Lightweight live verification against zh.wikisource.org so curated
    // entries always carry canonical page URLs; if offline/error, rethrow so
    // CatalogSearchController can surface error accurately.
    final decoded = await _getJson(uri, timeout: searchTimeout);
    final queryObj = decoded['query'];
    final existingPages = <String, String>{};
    if (queryObj is Map<String, dynamic> && queryObj['pages'] is List) {
      for (final page in queryObj['pages'] as List<dynamic>) {
        if (page is Map<String, dynamic> && page['missing'] != true) {
          final title = (page['title'] as String?)?.trim();
          final fullUrl = (page['fullurl'] as String?)?.trim();
          if (title != null && title.isNotEmpty) {
            existingPages[title] =
                fullUrl ?? '$wikiBaseUrl/${Uri.encodeComponent(title)}';
          }
        }
      }
    }

    final items = <CatalogBook>[];
    for (final classic in _curatedClassics) {
      final pageUrl =
          existingPages[classic.title] ??
          '$wikiBaseUrl/${Uri.encodeComponent(classic.title)}';
      items.add(
        CatalogBook(
          catalogId: catalogId,
          externalId: classic.title,
          title: classic.title,
          authors: [classic.author],
          languages: [preferTraditional ? 'zh-Hant' : 'zh-Hans'],
          copyright: false,
          webUrl: pageUrl,
          description: preferTraditional ? classic.descHant : classic.descHans,
          sourceUrl: pageUrl,
          sourceName: displayName,
        ),
      );
    }

    return CatalogSearchResult(items: items, hasMore: false);
  }

  /// Fetches lightweight book metadata and the complete chapter title directory
  /// from Wikisource without downloading every chapter's body text.
  Future<CatalogBookPreview> fetchBookPreview(
    CatalogBook book, {
    bool preferTraditional = true,
    int? maxChapters,
  }) async {
    final rootTitle = book.externalId.trim().isEmpty
        ? book.title.trim()
        : book.externalId.trim();
    final variant = preferTraditional ? 'zh-hant' : 'zh-hans';
    final pageUrl = book.sourceUrl.isNotEmpty
        ? book.sourceUrl
        : '$wikiBaseUrl/${Uri.encodeComponent(rootTitle)}';

    final subpages = await _listSubpages(
      rootTitle: rootTitle,
      maxChapters: maxChapters,
    );

    var resolvedTitle = book.title.trim().isEmpty ? rootTitle : book.title;
    var resolvedAuthor = book.authors.isEmpty ? '佚名' : book.authors.join('、');
    var resolvedDescription = book.description.trim();
    final chapters = <PreviewChapterItem>[];

    if (subpages.length >= 2) {
      for (final subpageTitle in subpages) {
        final label = _chapterLabelFromSubpage(
          rootTitle: rootTitle,
          subpageTitle: subpageTitle,
          displayTitle: '',
        );
        chapters.add(
          PreviewChapterItem(
            title: label,
            url: '$wikiBaseUrl/${Uri.encodeComponent(subpageTitle)}',
          ),
        );
      }

      // Enrich author or synopsis from the root page when missing (non-fatal).
      if (resolvedAuthor == '佚名' || resolvedDescription.isEmpty) {
        try {
          final parsedRoot = await _parseWikiPage(
            pageTitle: rootTitle,
            variant: variant,
          );
          if (parsedRoot.title.isNotEmpty) {
            resolvedTitle = parsedRoot.title;
          }
          if (resolvedAuthor == '佚名' &&
              parsedRoot.author != null &&
              parsedRoot.author!.trim().isNotEmpty) {
            resolvedAuthor = parsedRoot.author!.trim();
          }
          if (resolvedDescription.isEmpty) {
            final cleanRoot = WebBookCleaning.stripCommonWebNoiseLines(
              parsedRoot.content,
            );
            resolvedDescription = _buildPreviewExcerpt(cleanRoot);
          }
        } on CatalogException {
          // Keep subpage chapter list even if root summary page fails to parse.
        }
      }
    } else {
      final parsedMain = await _parseWikiPage(
        pageTitle: rootTitle,
        variant: variant,
      );
      if (parsedMain.title.isNotEmpty) {
        resolvedTitle = parsedMain.title;
      }
      if (resolvedAuthor == '佚名' &&
          parsedMain.author != null &&
          parsedMain.author!.trim().isNotEmpty) {
        resolvedAuthor = parsedMain.author!.trim();
      }
      final cleanMain = WebBookCleaning.stripCommonWebNoiseLines(
        parsedMain.content,
      );
      if (resolvedDescription.isEmpty && cleanMain.isNotEmpty) {
        resolvedDescription = _buildPreviewExcerpt(cleanMain);
      }

      final mainUri = Uri.parse(pageUrl);
      final tocLinks = extractSameOriginChapterLinks(
        parsedMain.rawHtml,
        mainUri,
        maxChapters: maxChapters,
      );
      if (tocLinks.isNotEmpty) {
        for (final link in tocLinks) {
          chapters.add(
            PreviewChapterItem(title: link.title, url: link.uri.toString()),
          );
        }
      } else if (cleanMain.isNotEmpty) {
        final split = Chapterizer.split(
          cleanMain,
          fallbackTitle: resolvedTitle,
        );
        for (final ch in split) {
          chapters.add(PreviewChapterItem(title: ch.title));
        }
      }
    }

    return CatalogBookPreview(
      title: resolvedTitle,
      author: resolvedAuthor,
      sourceName: displayName,
      sourceUrl: pageUrl,
      description: resolvedDescription,
      lastChapter: chapters.isNotEmpty ? chapters.last.title : '',
      languages: book.languages.isEmpty
          ? [preferTraditional ? 'zh-Hant' : 'zh-Hans']
          : book.languages,
      formatsSummary: preferTraditional ? '維基文庫（公有領域純文字）' : '维基文库（公有领域纯文本）',
      chapters: chapters,
    );
  }

  static String _buildPreviewExcerpt(String cleanText, {int maxChars = 240}) {
    final compact = cleanText
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .join(' ')
        .trim();
    if (compact.length <= maxChars) {
      return compact;
    }
    return '${compact.substring(0, maxChars).trimRight()}…';
  }

  /// Fetches and assembles a complete Wikisource public-domain work (either
  /// multi-chapter subpages or a single-page classic) into a clean [ParsedBook].
  Future<ParsedBook> fetchParsedBook(
    CatalogBook book, {
    bool preferTraditional = true,
    int? maxChapters,
    Duration politeDelay = const Duration(milliseconds: 120),
    void Function(int done, int total)? onProgress,
  }) async {
    final rootTitle = book.externalId.trim().isEmpty
        ? book.title.trim()
        : book.externalId.trim();
    final variant = preferTraditional ? 'zh-hant' : 'zh-hans';

    // 1. Discover chapter subpages (`<rootTitle>/...`).
    final subpages = await _listSubpages(
      rootTitle: rootTitle,
      maxChapters: maxChapters,
    );

    final chapters = <Chapter>[];
    String resolvedTitle = book.title.trim().isEmpty ? rootTitle : book.title;
    String resolvedAuthor = book.authors.isEmpty
        ? '佚名'
        : book.authors.join('、');

    if (subpages.length >= 2) {
      final total = subpages.length;
      for (var i = 0; i < total; i++) {
        if (i > 0 && politeDelay > Duration.zero) {
          await Future<void>.delayed(politeDelay);
        }
        onProgress?.call(i + 1, total);

        final subpageTitle = subpages[i];
        try {
          final parsed = await _parseWikiPage(
            pageTitle: subpageTitle,
            variant: variant,
          );
          final cleaned = WebBookCleaning.stripCommonWebNoiseLines(
            parsed.content,
          );
          if (cleaned.length < 20) {
            continue;
          }
          final chapterLabel = _chapterLabelFromSubpage(
            rootTitle: rootTitle,
            subpageTitle: subpageTitle,
            displayTitle: parsed.title,
          );
          chapters.add(
            Chapter(
              id: 'ch-${chapters.length + 1}',
              title: chapterLabel,
              content: cleaned,
            ),
          );
        } on CatalogException {
          // Skip transient single-subpage parse glitches without failing whole book.
          continue;
        }
      }
    }

    // 2. Single-page work or fallback when subpage listing was empty.
    if (chapters.isEmpty) {
      onProgress?.call(1, 1);
      final parsedMain = await _parseWikiPage(
        pageTitle: rootTitle,
        variant: variant,
      );
      if (parsedMain.title.isNotEmpty) {
        resolvedTitle = parsedMain.title;
      }
      if (resolvedAuthor == '佚名' &&
          parsedMain.author != null &&
          parsedMain.author!.isNotEmpty) {
        resolvedAuthor = parsedMain.author!;
      }

      // Check if main page is a TOC linking to chapter pages under non-prefix paths.
      final mainUri = Uri.parse(
        book.sourceUrl.isNotEmpty
            ? book.sourceUrl
            : '$wikiBaseUrl/${Uri.encodeComponent(rootTitle)}',
      );
      final tocLinks = extractSameOriginChapterLinks(
        parsedMain.rawHtml,
        mainUri,
        maxChapters: maxChapters,
      );

      final mainClean = WebBookCleaning.stripCommonWebNoiseLines(
        parsedMain.content,
      );
      final looksLikeToc =
          tocLinks.length >= 3 &&
          (mainClean.length < 1800 ||
              (tocLinks.length >= 6 &&
                  mainClean.length / tocLinks.length < 180));

      if (looksLikeToc) {
        final total = tocLinks.length;
        for (var i = 0; i < total; i++) {
          if (i > 0 && politeDelay > Duration.zero) {
            await Future<void>.delayed(politeDelay);
          }
          onProgress?.call(i + 1, total);

          final link = tocLinks[i];
          final linkedTitle = _extractWikiPageTitleFromUri(link.uri);
          if (linkedTitle == null || linkedTitle.isEmpty) {
            continue;
          }
          try {
            final parsedChapter = await _parseWikiPage(
              pageTitle: linkedTitle,
              variant: variant,
            );
            final cleaned = WebBookCleaning.stripCommonWebNoiseLines(
              parsedChapter.content,
            );
            if (cleaned.length < 20) {
              continue;
            }
            chapters.add(
              Chapter(
                id: 'ch-${chapters.length + 1}',
                title: link.title,
                content: cleaned,
              ),
            );
          } on CatalogException {
            continue;
          }
        }
      }

      if (chapters.isEmpty) {
        if (mainClean.isEmpty) {
          throw const CatalogException('維基文庫此頁面沒有可讀取的正文內容。');
        }
        chapters.addAll(
          Chapterizer.split(mainClean, fallbackTitle: resolvedTitle),
        );
      }
    }

    return ParsedBook(
      title: resolvedTitle,
      author: resolvedAuthor,
      language: preferTraditional ? 'zh-Hant' : 'zh-Hans',
      description: book.description,
      chapters: chapters,
      licenseNotice: '來源：維基文庫（公有領域／CC BY-SA 公開典藏）\n${book.sourceUrl}',
    );
  }

  Future<List<String>> _listSubpages({
    required String rootTitle,
    int? maxChapters,
  }) async {
    const maxPages = 40; // Up to 20,000 subpages (40 × 500 MediaWiki max).
    final titles = <String>[];
    final seen = <String>{};
    final seenContinueTokens = <String>{};
    String? apContinue;

    for (var page = 0; page < maxPages; page++) {
      final remaining = maxChapters == null
          ? 500
          : (maxChapters - titles.length).clamp(1, 500);
      final uri = Uri.parse(apiBaseUrl).replace(
        queryParameters: {
          'action': 'query',
          'list': 'allpages',
          'apprefix': '$rootTitle/',
          'apnamespace': '0',
          'apfilterredir': 'nonredirects',
          'aplimit': '$remaining',
          if (apContinue != null && apContinue.isNotEmpty)
            'apcontinue': apContinue,
          'format': 'json',
          'formatversion': '2',
        },
      );

      final decoded = await _getJson(uri, timeout: searchTimeout);
      final queryObj = decoded['query'];
      if (queryObj is! Map<String, dynamic> || queryObj['allpages'] is! List) {
        break;
      }

      for (final entry in queryObj['allpages'] as List<dynamic>) {
        if (entry is Map<String, dynamic>) {
          final t = (entry['title'] as String?)?.trim();
          if (t != null && t.isNotEmpty && seen.add(t)) {
            titles.add(t);
            if (maxChapters != null && titles.length >= maxChapters) {
              break;
            }
          }
        }
      }

      if (maxChapters != null && titles.length >= maxChapters) {
        break;
      }

      final cont = decoded['continue'];
      final nextToken = cont is Map<String, dynamic>
          ? (cont['apcontinue'] as String?)?.trim()
          : null;
      if (nextToken == null ||
          nextToken.isEmpty ||
          !seenContinueTokens.add(nextToken)) {
        break;
      }
      apContinue = nextToken;
    }

    titles.sort(compareChapterTitlesNaturally);
    return titles;
  }

  Future<({String title, String? author, String content, String rawHtml})>
  _parseWikiPage({required String pageTitle, required String variant}) async {
    final uri = Uri.parse(apiBaseUrl).replace(
      queryParameters: {
        'action': 'parse',
        'page': pageTitle,
        'prop': 'text|displaytitle',
        'redirects': '1',
        'disableeditsection': '1',
        'disabletoc': '1',
        'format': 'json',
        'formatversion': '2',
        'variant': variant,
      },
    );

    final decoded = await _getJson(uri, timeout: downloadTimeout);
    final parseObj = decoded['parse'];
    if (parseObj is! Map<String, dynamic>) {
      throw const CatalogException('無法從維基文庫解析頁面內容。');
    }
    final rawHtml = (parseObj['text'] as String?) ?? '';
    final rawDisplayTitle =
        (parseObj['displaytitle'] as String?) ??
        (parseObj['title'] as String?) ??
        pageTitle;
    final cleanTitle = htmlToPlainText(rawDisplayTitle)
        .replaceAll('\n', ' ')
        .trim();
    final readable = extractReadableWebBook(rawHtml);

    return (
      title: cleanTitle.isEmpty ? pageTitle : cleanTitle,
      author: readable.author,
      content: readable.content,
      rawHtml: rawHtml,
    );
  }

  static String _chapterLabelFromSubpage({
    required String rootTitle,
    required String subpageTitle,
    required String displayTitle,
  }) {
    final prefix = '$rootTitle/';
    if (subpageTitle.startsWith(prefix)) {
      final suffix = subpageTitle.substring(prefix.length).trim();
      if (suffix.isNotEmpty) {
        return suffix;
      }
    }
    if (displayTitle.contains('/')) {
      final suffix = displayTitle.split('/').last.trim();
      if (suffix.isNotEmpty) {
        return suffix;
      }
    }
    return displayTitle.isEmpty ? subpageTitle : displayTitle;
  }

  static String? _extractWikiPageTitleFromUri(Uri uri) {
    final segments = uri.pathSegments;
    final wikiIndex = segments.indexOf('wiki');
    if (wikiIndex != -1 && wikiIndex + 1 < segments.length) {
      return Uri.decodeComponent(segments.sublist(wikiIndex + 1).join('/'));
    }
    return null;
  }

  /// Compares chapter/subpage titles naturally so `第2回` precedes `第10回`
  /// and `第二回` precedes `第十回`.
  static int compareChapterTitlesNaturally(String a, String b) {
    final numA = extractChapterOrderNumber(a);
    final numB = extractChapterOrderNumber(b);
    if (numA != null && numB != null && numA != numB) {
      return numA.compareTo(numB);
    }
    return a.compareTo(b);
  }

  static int? extractChapterOrderNumber(String title) {
    final suffix = title.contains('/') ? title.split('/').last : title;
    final arabicMatch = RegExp(r'(\d+)').firstMatch(suffix);
    if (arabicMatch != null) {
      return int.tryParse(arabicMatch.group(1)!);
    }
    final zhMatch = RegExp(r'([零〇一二三四五六七八九十百千萬兩两]+)').firstMatch(suffix);
    if (zhMatch != null) {
      return _parseChineseNumeral(zhMatch.group(1)!);
    }
    return null;
  }

  static int? _parseChineseNumeral(String input) {
    const digits = {
      '零': 0,
      '〇': 0,
      '一': 1,
      '二': 2,
      '兩': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };
    const units = {'十': 10, '百': 100, '千': 1000, '萬': 10000};

    var total = 0;
    var current = 0;
    var sawAny = false;
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      if (digits.containsKey(ch)) {
        current = digits[ch]!;
        sawAny = true;
      } else if (units.containsKey(ch)) {
        final unit = units[ch]!;
        if (current == 0) {
          current = 1;
        }
        total += current * unit;
        current = 0;
        sawAny = true;
      }
    }
    total += current;
    return sawAny ? total : null;
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri, {
    required Duration timeout,
  }) async {
    try {
      validateRemotePublicHttpsUri(uri.toString(), label: '維基文庫網址');
    } on AiException catch (error) {
      throw CatalogException(error.message);
    }

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
          )
          .timeout(timeout);
    } on TimeoutException catch (error) {
      throw CatalogException('維基文庫查詢逾時，請稍後再試。', cause: error);
    } catch (error) {
      throw CatalogException('無法連線至維基文庫：$error', cause: error);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CatalogException(
        '維基文庫回應錯誤（HTTP ${response.statusCode}）',
        statusCode: response.statusCode,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (error) {
      throw CatalogException('維基文庫回傳格式異常。', cause: error);
    }

    if (decoded is! Map<String, dynamic>) {
      throw const CatalogException('維基文庫回傳結構無效。');
    }
    return decoded;
  }

  @override
  Future<Uint8List> downloadBytes(
    String url, {
    int maxBytes = 200 * 1024 * 1024,
  }) async {
    final Uri uri;
    try {
      uri = validateRemotePublicHttpsUri(url, label: '維基文庫下載網址');
    } on AiException catch (error) {
      throw CatalogException(error.message);
    }

    final request = http.Request('GET', uri)..headers['User-Agent'] = userAgent;
    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(downloadTimeout);
    } on TimeoutException catch (error) {
      throw CatalogException('下載維基文庫內容逾時。', cause: error);
    } catch (error) {
      throw CatalogException('下載維基文庫內容失敗：$error', cause: error);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CatalogException(
        '下載維基文庫內容失敗（HTTP ${response.statusCode}）',
        statusCode: response.statusCode,
      );
    }

    final builder = BytesBuilder(copy: false);
    var received = 0;
    await for (final chunk in response.stream.timeout(downloadTimeout)) {
      received += chunk.length;
      if (received > maxBytes) {
        throw CatalogException('下載內容大小超過安全上限（$maxBytes bytes）。');
      }
      builder.add(chunk);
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

import 'chinese_script_converter.dart';

/// Pure-Dart search query normalization, Traditional↔Simplified Chinese script
/// folding, junk-result filtering, and multi-signal relevance scoring shared
/// across built-in book sources, public-domain catalogs, and web discovery.
class SearchRelevance {
  const SearchRelevance._();

  static final RegExp _bookBracketPattern = RegExp(
    r'[《》〈〉「」『』【】\[\]（）()""'
    "'"
    r'<>]',
  );
  static final RegExp _nonWordPattern = RegExp(
    r'[\s\-_—–·•,，.。:：;；!！?？/\\|+]+',
  );

  /// Common SEO / book-site noise suffixes appended to web page titles.
  static final RegExp _siteTitleSuffixPattern = RegExp(
    r'(\s*[-–—|｜_]\s*.*$)|'
    r'(最新章[節节].*$)|'
    r'(無彈窗.*$)|(无弹窗.*$)|'
    r'(TXT[全全本]*下[載载].*$)|(txt[全全本]*下[載载].*$)|'
    r'(全本[小書书][說说].*$)',
    caseSensitive: false,
  );

  /// Additional reading-intent suffixes stripped only when computing exact
  /// title match scores (so `駱駝祥子全文閱讀` scores like `駱駝祥子`).
  static final RegExp _readingSuffixPattern = RegExp(
    r'(免[費费]?[全全文]*[閱阅][讀读].*$)|'
    r'(全文[免免費费]*[閱阅][讀读].*$)|'
    r'(在[線线][閱阅][讀读].*$)|'
    r'(全文$)',
    caseSensitive: false,
  );

  /// Obvious navigation / site-chrome labels sometimes captured by loose
  /// Legado book-source CSS rules.
  static const Set<String> _navChromeTitles = {
    '首页',
    '主页',
    '排行榜',
    '排行',
    '分类',
    '书架',
    '我的书架',
    '全本',
    '完本',
    '全本小说',
    '登录',
    '注册',
    '更多',
    '下一页',
    '上一页',
    '目录',
    '返回',
    '联系我们',
    '关于我们',
  };

  /// Non-book derivative / review / encyclopedia keywords penalized when not
  /// explicitly requested by the user's query.
  static const List<String> _noiseKeywords = [
    '同人',
    '读后感',
    '书评',
    '影评',
    '剧评',
    '百科',
    '百度百科',
    '维基百科',
    '解析',
    '解说',
    '剧情介绍',
    '分集剧情',
    '演员表',
    '漫画',
    '有声',
    '广播剧',
    '听书',
    '攻略',
    '问答',
    '讨论',
  ];

  /// Cleans user input by stripping book brackets (`《》`, `「」`, etc.) and
  /// normalizing spaces while preserving user's intended script.
  static String sanitizeQuery(String raw) {
    return raw
        .replaceAll(_bookBracketPattern, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Folds Traditional Chinese characters into Simplified Chinese so
  /// queries match Simplified book sources and catalogs seamlessly.
  static String toSimplified(String input) =>
      ChineseScriptConverter.toSimplified(input);

  /// Strips noisy website suffixes (`_最新章节`, `- 笔趣阁`, `全文阅读`) from web
  /// page titles for cleaner display and fairer relevance comparison.
  static String stripSiteTitleSuffix(String rawTitle) {
    final trimmed = rawTitle.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final stripped = trimmed.replaceFirst(_siteTitleSuffixPattern, '').trim();
    if (stripped.length >= 2) {
      return stripped;
    }
    return trimmed;
  }

  /// Normalizes a book title, author, or query into canonical Simplified
  /// lowercase without punctuation or whitespace for exact/substring matching.
  static String normalizeForMatch(String raw) {
    if (raw.isEmpty) {
      return '';
    }
    final simplified = toSimplified(raw).toLowerCase();
    return simplified
        .replaceAll(_bookBracketPattern, '')
        .replaceAll(_nonWordPattern, '')
        .trim();
  }

  /// Splits a sanitized query into non-empty normalized tokens (e.g. `凡人修仙傳 忘語`
  /// -> `['凡人修仙传', '忘语']`).
  static List<String> normalizedTokens(String rawQuery) {
    final sanitized = sanitizeQuery(rawQuery);
    if (sanitized.isEmpty) {
      return const [];
    }
    return sanitized
        .split(RegExp(r'\s+'))
        .map(normalizeForMatch)
        .where((t) => t.isNotEmpty)
        .toList();
  }

  /// Returns whether a hit parsed from a Legado book source is genuinely
  /// relevant to [query], filtering out unrelated "hot recommendations" or
  /// site navigation links returned by broken/loose book sources.
  static bool isRelevantBookSourceHit({
    required String query,
    required String title,
    String author = '',
  }) {
    final normQuery = normalizeForMatch(query);
    final normTitle = normalizeForMatch(stripSiteTitleSuffix(title));
    final normAuthor = normalizeForMatch(author);
    if (normQuery.isEmpty || normTitle.isEmpty) {
      return false;
    }
    if (_navChromeTitles.contains(normTitle)) {
      return false;
    }

    // 1. Direct match on full normalized query against title or author.
    if (normTitle.contains(normQuery) || normAuthor.contains(normQuery)) {
      return true;
    }
    if (normTitle.length >= 2 && normQuery.contains(normTitle)) {
      return true;
    }

    // 2. Multi-token query (e.g. "三國演義 羅貫中" or "凡人修仙傳 忘語").
    final tokens = normalizedTokens(query);
    if (tokens.length >= 2) {
      final combined = '$normTitle $normAuthor';
      var matchedTokens = 0;
      for (final token in tokens) {
        if (token.isNotEmpty &&
            (combined.contains(token) ||
                _charOverlapRatio(token, normTitle) >= 0.7 ||
                (normAuthor.isNotEmpty &&
                    _charOverlapRatio(token, normAuthor) >= 0.7))) {
          matchedTokens++;
        }
      }
      if (matchedTokens >= 1 &&
          (matchedTokens / tokens.length >= 0.5 ||
              normTitle.contains(tokens.first))) {
        return true;
      }
    }

    // 3. Fuzzy character overlap for partial / variant book titles (e.g.
    //    "三国演义" vs "三国志演义"). Require high overlap so random books
    //    sharing 1 common character ("大", "仙", "之") are rejected.
    if (normQuery.length >= 2) {
      final titleOverlap = _charOverlapRatio(normQuery, normTitle);
      final authorOverlap = normAuthor.isEmpty
          ? 0.0
          : _charOverlapRatio(normQuery, normAuthor);
      if (titleOverlap >= 0.65 || authorOverlap >= 0.8) {
        return true;
      }
    }

    return false;
  }

  /// Computes a deterministic relevance score (`0..1200`) for ranking search
  /// results across book sources, public-domain catalogs, and web discovery.
  static int scoreResult({
    required String query,
    required String title,
    String author = '',
    String description = '',
    String sourceUrl = '',
    String catalogId = '',
    bool hasLastChapter = false,
  }) {
    final normQuery = normalizeForMatch(query);
    if (normQuery.isEmpty) {
      return 0;
    }

    final cleanedTitle = stripSiteTitleSuffix(title);
    final scoringTitle = cleanedTitle
        .replaceFirst(_readingSuffixPattern, '')
        .trim();
    final normTitle = normalizeForMatch(
      scoringTitle.length >= 2 ? scoringTitle : cleanedTitle,
    );
    final normRawTitle = normalizeForMatch(title);
    final normAuthor = normalizeForMatch(author);
    final normDesc = normalizeForMatch(description);
    final tokens = normalizedTokens(query);

    var score = 0;

    // 1. Primary title matching (strongest signal).
    if (normTitle == normQuery || normRawTitle == normQuery) {
      score += 620;
    } else if (normTitle.startsWith(normQuery)) {
      final extraChars = (normTitle.length - normQuery.length).clamp(0, 20);
      score += 440 - (extraChars * 8);
    } else if (normTitle.contains(normQuery)) {
      final extraChars = (normTitle.length - normQuery.length).clamp(0, 24);
      score += 340 - (extraChars * 6);
    } else if (normTitle.length >= 2 && normQuery.contains(normTitle)) {
      final diff = (normQuery.length - normTitle.length).clamp(0, 20);
      score += 360 - (diff * 8);
    }

    // 2. Multi-token query ("Title Author") boost when title & author both hit.
    if (tokens.length >= 2) {
      final firstToken = tokens.first;
      if (score == 0) {
        if (normTitle == firstToken) {
          score += 520;
        } else if (normTitle.startsWith(firstToken)) {
          score += 360;
        } else if (normTitle.contains(firstToken)) {
          score += 260;
        }
      }
      var authorMatched = false;
      for (final token in tokens.skip(1)) {
        if (normAuthor.isNotEmpty &&
            (normAuthor == token || normAuthor.contains(token))) {
          authorMatched = true;
          break;
        }
      }
      if (authorMatched) {
        score += 200;
      }
    }

    // 3. Direct author search match (e.g. searching "羅貫中" or "金庸").
    if (normAuthor.isNotEmpty) {
      if (normAuthor == normQuery) {
        score += 380;
      } else if (normAuthor.contains(normQuery)) {
        score += 230;
      }
    }

    // 4. Fuzzy character overlap fallback when exact/substring didn't fire.
    if (score == 0 && normQuery.length >= 2) {
      final titleOverlap = _charOverlapRatio(normQuery, normTitle);
      if (titleOverlap >= 0.5) {
        score += (titleOverlap * 200).round();
      } else if (normDesc.contains(normQuery)) {
        score += 75;
      }
    } else if (normDesc.contains(normQuery)) {
      score += 20;
    }

    // 5. Penalize derivative / encyclopedia / review noise unless user asked for it.
    for (final keyword in _noiseKeywords) {
      if (!normQuery.contains(keyword) &&
          (normRawTitle.contains(keyword) || normTitle.contains(keyword))) {
        score -= 180;
        break;
      }
    }

    // 6. Small quality & completeness tie-breaker (never overrides title accuracy).
    if (score > 0) {
      if (catalogId == 'book_source') {
        if (normAuthor.isNotEmpty) score += 16;
        if (hasLastChapter) score += 14;
        if (normDesc.isNotEmpty) score += 8;
      } else if (catalogId == 'wikisource') {
        score += 18;
      } else if (catalogId == 'internet_archive' || catalogId == 'gutenberg') {
        score += 12;
      } else if (catalogId == 'web_discovery') {
        final lowerUrl = sourceUrl.toLowerCase();
        if (lowerUrl.endsWith('.epub') ||
            lowerUrl.endsWith('.txt') ||
            lowerUrl.contains('/book') ||
            lowerUrl.contains('/novel') ||
            lowerUrl.contains('wikisource.org') ||
            lowerUrl.contains('ctext.org')) {
          score += 20;
        }
      }
    }

    return score < 0 ? 0 : score;
  }

  /// Threshold indicating a high-confidence title or author match (used by
  /// book-source search to avoid stopping early on weak/loose matches).
  static bool isStrongMatch(int score) => score >= 320;

  static double _charOverlapRatio(String needle, String haystack) {
    if (needle.isEmpty || haystack.isEmpty) {
      return 0.0;
    }
    final needleRunes = needle.runes.toSet();
    final haystackRunes = haystack.runes.toSet();
    var matched = 0;
    for (final r in needleRunes) {
      if (haystackRunes.contains(r)) {
        matched++;
      }
    }
    return matched / needleRunes.length;
  }
}

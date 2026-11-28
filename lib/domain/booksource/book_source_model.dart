import 'dart:convert';

import 'package:meta/meta.dart';

/// Compatibility classification for a Legado (`shuyuan`) book source.
enum BookSourceCompatibility {
  /// Ready for direct execution by ShuTianXia's pure-Dart rule engine.
  executable,

  /// Requires a JavaScript runtime (`<js>`, `@js:`, `java.*`, complex `{{...}}`).
  requiresJavaScript,

  /// Requires account login (`loginUrl` configured).
  requiresLogin,

  /// Non-text book source (audio / image / file).
  nonTextType,

  /// Missing `searchUrl` or essential search/TOC/content rules.
  missingRules,
}

/// Immutable Legado `ruleSearch` definition.
@immutable
class LegadoSearchRule {
  const LegadoSearchRule({
    this.bookList = '',
    this.name = '',
    this.author = '',
    this.bookUrl = '',
    this.coverUrl = '',
    this.intro = '',
    this.kind = '',
    this.lastChapter = '',
    this.wordCount = '',
  });

  final String bookList;
  final String name;
  final String author;
  final String bookUrl;
  final String coverUrl;
  final String intro;
  final String kind;
  final String lastChapter;
  final String wordCount;

  bool get isUsable => bookList.trim().isNotEmpty && name.trim().isNotEmpty;

  factory LegadoSearchRule.fromJson(Object? raw) {
    if (raw is! Map) {
      return const LegadoSearchRule();
    }
    return LegadoSearchRule(
      bookList: _str(raw['bookList']),
      name: _str(raw['name']),
      author: _str(raw['author']),
      bookUrl: _str(raw['bookUrl']),
      coverUrl: _str(raw['coverUrl']),
      intro: _str(raw['intro']),
      kind: _str(raw['kind']),
      lastChapter: _str(raw['lastChapter']),
      wordCount: _str(raw['wordCount']),
    );
  }

  Iterable<String> get allRules => [
    bookList,
    name,
    author,
    bookUrl,
    coverUrl,
    intro,
    kind,
    lastChapter,
    wordCount,
  ];
}

/// Immutable Legado `ruleBookInfo` definition.
@immutable
class LegadoBookInfoRule {
  const LegadoBookInfoRule({
    this.init = '',
    this.name = '',
    this.author = '',
    this.intro = '',
    this.kind = '',
    this.lastChapter = '',
    this.coverUrl = '',
    this.tocUrl = '',
    this.wordCount = '',
  });

  final String init;
  final String name;
  final String author;
  final String intro;
  final String kind;
  final String lastChapter;
  final String coverUrl;
  final String tocUrl;
  final String wordCount;

  factory LegadoBookInfoRule.fromJson(Object? raw) {
    if (raw is! Map) {
      return const LegadoBookInfoRule();
    }
    return LegadoBookInfoRule(
      init: _str(raw['init']),
      name: _str(raw['name']),
      author: _str(raw['author']),
      intro: _str(raw['intro']),
      kind: _str(raw['kind']),
      lastChapter: _str(raw['lastChapter']),
      coverUrl: _str(raw['coverUrl']),
      tocUrl: _str(raw['tocUrl']),
      wordCount: _str(raw['wordCount']),
    );
  }

  Iterable<String> get allRules => [
    init,
    name,
    author,
    intro,
    kind,
    lastChapter,
    coverUrl,
    tocUrl,
    wordCount,
  ];
}

/// Immutable Legado `ruleToc` definition.
@immutable
class LegadoTocRule {
  const LegadoTocRule({
    this.chapterList = '',
    this.chapterName = '',
    this.chapterUrl = '',
    this.nextTocUrl = '',
    this.isVip = '',
    this.isVolume = '',
  });

  final String chapterList;
  final String chapterName;
  final String chapterUrl;
  final String nextTocUrl;
  final String isVip;
  final String isVolume;

  bool get isUsable =>
      chapterList.trim().isNotEmpty && chapterName.trim().isNotEmpty;

  factory LegadoTocRule.fromJson(Object? raw) {
    if (raw is! Map) {
      return const LegadoTocRule();
    }
    return LegadoTocRule(
      chapterList: _str(raw['chapterList']),
      chapterName: _str(raw['chapterName']),
      chapterUrl: _str(raw['chapterUrl']),
      nextTocUrl: _str(raw['nextTocUrl']),
      isVip: _str(raw['isVip']),
      isVolume: _str(raw['isVolume']),
    );
  }

  Iterable<String> get allRules => [
    chapterList,
    chapterName,
    chapterUrl,
    nextTocUrl,
    isVip,
    isVolume,
  ];
}

/// Immutable Legado `ruleContent` definition.
@immutable
class LegadoContentRule {
  const LegadoContentRule({
    this.content = '',
    this.nextContentUrl = '',
    this.replaceRegex = '',
  });

  final String content;
  final String nextContentUrl;
  final String replaceRegex;

  bool get isUsable => content.trim().isNotEmpty;

  factory LegadoContentRule.fromJson(Object? raw) {
    if (raw is! Map) {
      return const LegadoContentRule();
    }
    return LegadoContentRule(
      content: _str(raw['content']),
      nextContentUrl: _str(raw['nextContentUrl']),
      replaceRegex: _str(raw['replaceRegex']),
    );
  }

  Iterable<String> get allRules => [content, nextContentUrl, replaceRegex];
}

/// A single Legado (`shuyuan`) book source entry.
@immutable
class LegadoBookSource {
  const LegadoBookSource({
    required this.name,
    required this.url,
    this.group = '',
    this.bookSourceType = 0,
    this.comment = '',
    this.enabledByDefault = true,
    this.searchUrl = '',
    this.header = '',
    this.loginUrl = '',
    this.weight = 0,
    this.customOrder = 0,
    this.respondTime = 180000,
    this.ruleSearch = const LegadoSearchRule(),
    this.ruleBookInfo = const LegadoBookInfoRule(),
    this.ruleToc = const LegadoTocRule(),
    this.ruleContent = const LegadoContentRule(),
  });

  final String name;
  final String url;
  final String group;

  /// Legado type: 0 = text, 1 = audio, 2 = image, 3 = file.
  final int bookSourceType;
  final String comment;
  final bool enabledByDefault;
  final String searchUrl;
  final String header;
  final String loginUrl;
  final int weight;
  final int customOrder;
  final int respondTime;
  final LegadoSearchRule ruleSearch;
  final LegadoBookInfoRule ruleBookInfo;
  final LegadoTocRule ruleToc;
  final LegadoContentRule ruleContent;

  /// Stable unique identifier for persistence & lookup.
  String get id => url.trim();

  /// Base HTTP(S) origin with Legado `#note` annotations stripped.
  String get cleanBaseUrl {
    final trimmed = url.trim();
    final hashIndex = trimmed.indexOf('#');
    final withoutHash = hashIndex >= 0
        ? trimmed.substring(0, hashIndex)
        : trimmed;
    return withoutHash.trim();
  }

  bool get isHttps => cleanBaseUrl.toLowerCase().startsWith('https://');

  /// Evaluates whether this source can be executed directly by the pure-Dart
  /// rule engine without a JS VM or account login.
  BookSourceCompatibility get compatibility {
    if (bookSourceType != 0) {
      return BookSourceCompatibility.nonTextType;
    }
    if (loginUrl.trim().isNotEmpty) {
      return BookSourceCompatibility.requiresLogin;
    }
    if (searchUrl.trim().isEmpty ||
        !ruleSearch.isUsable ||
        !ruleToc.isUsable ||
        !ruleContent.isUsable) {
      return BookSourceCompatibility.missingRules;
    }
    if (_usesJavaScript(searchUrl) ||
        _anyUsesJavaScript(ruleSearch.allRules) ||
        _anyUsesJavaScript(ruleBookInfo.allRules) ||
        _anyUsesJavaScript(ruleToc.allRules) ||
        _anyUsesJavaScript(ruleContent.allRules)) {
      return BookSourceCompatibility.requiresJavaScript;
    }
    return BookSourceCompatibility.executable;
  }

  bool get isExecutable => compatibility == BookSourceCompatibility.executable;

  /// Parses `header` JSON if present into a string map.
  Map<String, String> parseHeaders() {
    final raw = header.trim();
    if (raw.isEmpty || !raw.startsWith('{')) {
      return const <String, String>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final result = <String, String>{};
        for (final entry in decoded.entries) {
          final k = entry.key.toString().trim();
          final v = entry.value?.toString().trim() ?? '';
          if (k.isNotEmpty && v.isNotEmpty) {
            result[k] = v;
          }
        }
        return result;
      }
    } catch (_) {
      // Ignore malformed optional header JSON in community sources.
    }
    return const <String, String>{};
  }

  factory LegadoBookSource.fromJson(Map<String, dynamic> json) {
    final name = _str(json['bookSourceName']).trim();
    final url = _str(json['bookSourceUrl']).trim();
    return LegadoBookSource(
      name: name.isEmpty ? url : name,
      url: url,
      group: _str(json['bookSourceGroup']).trim(),
      bookSourceType: _int(json['bookSourceType'], fallback: 0),
      comment: _str(json['bookSourceComment']).trim(),
      enabledByDefault: json['enabled'] is bool
          ? json['enabled'] as bool
          : true,
      searchUrl: _str(json['searchUrl']).trim(),
      header: _str(json['header']).trim(),
      loginUrl: _str(json['loginUrl']).trim(),
      weight: _int(json['weight'], fallback: 0),
      customOrder: _int(json['customOrder'], fallback: 0),
      respondTime: _int(json['respondTime'], fallback: 180000),
      ruleSearch: LegadoSearchRule.fromJson(json['ruleSearch']),
      ruleBookInfo: LegadoBookInfoRule.fromJson(json['ruleBookInfo']),
      ruleToc: LegadoTocRule.fromJson(json['ruleToc']),
      ruleContent: LegadoContentRule.fromJson(json['ruleContent']),
    );
  }

  /// Parses a Legado `shuyuan` JSON array (or single JSON object) into a list
  /// of unique [LegadoBookSource] records, preserving source order.
  static List<LegadoBookSource> parseListJson(String rawJson) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) {
      return const [];
    }
    final decoded = jsonDecode(trimmed);
    final rawItems = <Map<String, dynamic>>[];
    if (decoded is List) {
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          rawItems.add(item);
        } else if (item is Map) {
          rawItems.add(Map<String, dynamic>.from(item));
        }
      }
    } else if (decoded is Map<String, dynamic>) {
      rawItems.add(decoded);
    } else if (decoded is Map) {
      rawItems.add(Map<String, dynamic>.from(decoded));
    }

    final seenIds = <String>{};
    final result = <LegadoBookSource>[];
    for (final raw in rawItems) {
      final source = LegadoBookSource.fromJson(raw);
      if (source.url.isEmpty) {
        continue;
      }
      if (!seenIds.add(source.id)) {
        continue;
      }
      result.add(source);
    }
    return result;
  }

  static final RegExp _complexMustache = RegExp(
    r'\{\{(?!\s*(?:key|page|searchKey|searchPage)\s*\}\})[^}]*\}\}',
  );

  static bool _anyUsesJavaScript(Iterable<String> rules) {
    for (final rule in rules) {
      if (_usesJavaScript(rule)) {
        return true;
      }
    }
    return false;
  }

  static bool _usesJavaScript(String value) {
    if (value.isEmpty) {
      return false;
    }
    final lower = value.toLowerCase();
    if (lower.contains('<js>') ||
        lower.contains('@js:') ||
        lower.contains('java.') ||
        lower.contains('source.get') ||
        lower.contains('cookie.')) {
      return true;
    }
    return _complexMustache.hasMatch(value);
  }
}

/// A search hit returned by executing a [LegadoBookSource].
@immutable
class BookSourceSearchHit {
  const BookSourceSearchHit({
    required this.sourceId,
    required this.sourceName,
    required this.bookName,
    required this.bookUrl,
    this.author = '',
    this.coverUrl = '',
    this.intro = '',
    this.kind = '',
    this.lastChapter = '',
    this.wordCount = '',
  });

  final String sourceId;
  final String sourceName;
  final String bookName;
  final String bookUrl;
  final String author;
  final String coverUrl;
  final String intro;
  final String kind;
  final String lastChapter;
  final String wordCount;
}

/// A single chapter entry extracted from a book's TOC page.
@immutable
class BookSourceChapterEntry {
  const BookSourceChapterEntry({required this.title, required this.url});

  final String title;
  final String url;
}

String _str(Object? value) => value == null ? '' : value.toString();

int _int(Object? value, {required int fallback}) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value.trim()) ?? fallback;
  }
  return fallback;
}

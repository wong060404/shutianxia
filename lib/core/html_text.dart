import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'text_utils.dart';

const Set<String> _ignoredTags = {
  'script',
  'style',
  'nav',
  'noscript',
  'svg',
  'head',
  'iframe',
  'template',
};

const Set<String> _blockTags = {
  'p',
  'div',
  'section',
  'article',
  'header',
  'footer',
  'blockquote',
  'pre',
  'li',
  'tr',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'hr',
};

/// Converts XHTML/HTML document source into clean paragraph-separated plain
/// text suitable for [Chapter.content].
String htmlToPlainText(String htmlSource) {
  final document = html_parser.parse(htmlSource);
  final root = document.body ?? document.documentElement;
  if (root == null) {
    return '';
  }

  final buffer = StringBuffer();
  _walkNode(root, buffer);
  return normalizeBookText(buffer.toString());
}

/// Extracts the most appropriate chapter/document title from `<title>` or the
/// first heading (`h1`–`h3`).
String? extractHtmlTitle(String htmlSource) {
  final document = html_parser.parse(htmlSource);
  for (final selector in const ['h1', 'h2', 'h3', 'title']) {
    final element = document.querySelector(selector);
    final text = element?.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text != null && text.isNotEmpty) {
      return text;
    }
  }
  return null;
}

void _walkNode(dom.Node node, StringBuffer buffer) {
  if (node is dom.Text) {
    final collapsed = node.text.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
    if (collapsed.isNotEmpty) {
      buffer.write(collapsed);
    }
    return;
  }

  if (node is! dom.Element) {
    for (final child in node.nodes) {
      _walkNode(child, buffer);
    }
    return;
  }

  final tag = node.localName?.toLowerCase() ?? '';
  if (_ignoredTags.contains(tag)) {
    return;
  }
  if (tag == 'br') {
    buffer.write('\n');
    return;
  }

  final isBlock = _blockTags.contains(tag);
  if (isBlock) {
    buffer.write('\n\n');
  }
  for (final child in node.nodes) {
    _walkNode(child, buffer);
  }
  if (isBlock) {
    buffer.write('\n\n');
  }
}

/// Extracted clean title + main prose content from an HTML web page.
class ReadableWebPage {
  const ReadableWebPage({
    required this.title,
    required this.content,
    this.author,
  });

  final String title;
  final String content;
  final String? author;
}

/// A candidate chapter link extracted from a same-origin table-of-contents page.
class ChapterLinkCandidate {
  const ChapterLinkCandidate({required this.title, required this.uri});

  final String title;
  final Uri uri;
}

const Set<String> _webExtraIgnoredTags = {
  'script',
  'style',
  'nav',
  'noscript',
  'svg',
  'head',
  'iframe',
  'template',
  'form',
  'button',
  'input',
  'select',
  'textarea',
  'aside',
  'footer',
  'header',
};

final RegExp _adOrChromeAttrPattern = RegExp(
  r'(?:^|[-_\s])('
  r'ad|ads|advert|advertisement|banner|sponsor|promo|popup|modal|cookie|'
  r'nav|navbar|navigation|menu|sidebar|side-bar|toolbar|breadcrumb|pager|pagination|'
  r'footer|header|comment|comments|share|social|related|recommend|copyright|'
  r'mw-editsection|mw-jump-link|mw-indicators|catlinks|printfooter|noprint|ws-noexport|licenseContainer'
  r')(?:$|[-_\s])',
  caseSensitive: false,
);

/// Extracts clean, ad-free reading text from arbitrary HTML web pages using a
/// deterministic Readability-style main-content container scorer.
ReadableWebPage extractReadableWebBook(String htmlSource) {
  final document = html_parser.parse(htmlSource);
  final title = extractHtmlTitle(htmlSource) ?? '';
  final author = _extractMetaAuthor(document);

  final body = document.body ?? document.documentElement;
  if (body == null) {
    return ReadableWebPage(title: title, content: '', author: author);
  }

  // Clone-like clean pass by pruning obvious chrome/ad nodes before scoring.
  _pruneChromeNodes(body);

  final bestContainer = _selectMainContentElement(body);
  final buffer = StringBuffer();
  _walkCleanWebNode(bestContainer, buffer);
  var content = normalizeBookText(buffer.toString());

  // Fallback to full pruned body if the chosen container ended up too short.
  if (content.length < 80 && !identical(bestContainer, body)) {
    final fallbackBuf = StringBuffer();
    _walkCleanWebNode(body, fallbackBuf);
    final fallback = normalizeBookText(fallbackBuf.toString());
    if (fallback.length > content.length) {
      content = fallback;
    }
  }

  return ReadableWebPage(title: title, content: content, author: author);
}

String? _extractMetaAuthor(dom.Document document) {
  for (final meta in document.querySelectorAll('meta')) {
    final name = (meta.attributes['name'] ?? meta.attributes['property'] ?? '')
        .toLowerCase();
    if (name == 'author' ||
        name == 'og:novel:author' ||
        name == 'article:author') {
      final value = meta.attributes['content']?.trim();
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }
  }
  return null;
}

void _pruneChromeNodes(dom.Element root) {
  final toRemove = <dom.Element>[];
  void visit(dom.Element el) {
    final tag = el.localName?.toLowerCase() ?? '';
    if (_webExtraIgnoredTags.contains(tag)) {
      toRemove.add(el);
      return;
    }
    final idClass = '${el.id} ${el.className}'.trim();
    if (idClass.isNotEmpty &&
        tag != 'body' &&
        tag != 'html' &&
        tag != 'main' &&
        tag != 'article' &&
        _adOrChromeAttrPattern.hasMatch(idClass)) {
      // Preserve Wikisource's main parsed content wrapper even if nested attrs exist.
      if (!idClass.contains('mw-parser-output') &&
          !idClass.contains('mw-content-text') &&
          !idClass.contains('prp-pages-output')) {
        toRemove.add(el);
        return;
      }
    }
    for (final child in el.children) {
      visit(child);
    }
  }

  for (final child in root.children) {
    visit(child);
  }
  for (final node in toRemove) {
    node.remove();
  }
}

dom.Element _selectMainContentElement(dom.Element body) {
  // Known clean semantic containers first (Wikisource, EPUB/article, main).
  for (final selector in const [
    '.prp-pages-output',
    '.mw-parser-output',
    '#mw-content-text',
    'article',
    'main',
  ]) {
    final candidate = body.querySelector(selector);
    if (candidate != null && candidate.text.trim().length >= 120) {
      return candidate;
    }
  }

  dom.Element best = body;
  var bestScore = _scoreContentContainer(body);

  for (final el in body.querySelectorAll('div, section, article, main')) {
    final score = _scoreContentContainer(el);
    if (score > bestScore) {
      bestScore = score;
      best = el;
    }
  }
  return best;
}

double _scoreContentContainer(dom.Element el) {
  final text = el.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length < 100) {
    return 0;
  }
  var linkTextLen = 0;
  for (final a in el.querySelectorAll('a')) {
    linkTextLen += a.text.trim().length;
  }
  final linkRatio = linkTextLen / text.length;
  if (linkRatio > 0.55) {
    return 0;
  }
  final pCount = el.querySelectorAll('p').length;
  final punctuationCount = RegExp(r'[。，！？；：,.!?]').allMatches(text).length;
  final ownTextBonus = (text.length - linkTextLen).toDouble();
  return ownTextBonus * (1.0 - linkRatio) +
      pCount * 35.0 +
      punctuationCount * 8.0;
}

void _walkCleanWebNode(dom.Node node, StringBuffer buffer) {
  if (node is dom.Text) {
    final collapsed = node.text.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
    if (collapsed.isNotEmpty) {
      buffer.write(collapsed);
    }
    return;
  }

  if (node is! dom.Element) {
    for (final child in node.nodes) {
      _walkCleanWebNode(child, buffer);
    }
    return;
  }

  final tag = node.localName?.toLowerCase() ?? '';
  if (_webExtraIgnoredTags.contains(tag)) {
    return;
  }
  if (tag == 'br') {
    buffer.write('\n');
    return;
  }

  final isBlock = _blockTags.contains(tag);
  if (isBlock) {
    buffer.write('\n\n');
  }
  for (final child in node.nodes) {
    _walkCleanWebNode(child, buffer);
  }
  if (isBlock) {
    buffer.write('\n\n');
  }
}

final RegExp _chapterLinkTitlePattern = RegExp(
  r'(?:'
  r'第[零〇一二三四五六七八九十百千萬万兩两0-9０-９]{1,10}\s*[章回節节卷篇部集]'
  r'|^(?:序章|楔子|前言|序言|引子|尾聲|尾声|後記|后记|番外)'
  r'|(?:chapter|part|book|section)\s+(?:[0-9]+|[ivxlcdm]+)'
  r')',
  caseSensitive: false,
);

/// Extracts deduplicated same-origin chapter links from a book's Table of
/// Contents HTML page.
List<ChapterLinkCandidate> extractSameOriginChapterLinks(
  String htmlSource,
  Uri pageUri, {
  int? maxChapters,
}) {
  final document = html_parser.parse(htmlSource);
  final body = document.body ?? document.documentElement;
  if (body == null) {
    return const [];
  }
  _pruneChromeNodes(body);

  final seen = <String>{};
  final candidates = <ChapterLinkCandidate>[];
  final pageKey = '${pageUri.scheme}://${pageUri.host}${pageUri.path}';

  for (final anchor in body.querySelectorAll('a[href]')) {
    final href = anchor.attributes['href']?.trim() ?? '';
    if (href.isEmpty ||
        href.startsWith('#') ||
        href.startsWith('javascript:') ||
        href.startsWith('mailto:')) {
      continue;
    }
    final label = anchor.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (label.isEmpty || label.length > 80) {
      continue;
    }

    final Uri resolved;
    try {
      resolved = pageUri.resolve(href).removeFragment();
    } catch (_) {
      continue;
    }

    if (resolved.scheme != 'https' ||
        resolved.host.toLowerCase() != pageUri.host.toLowerCase()) {
      continue;
    }
    final key = '${resolved.scheme}://${resolved.host}${resolved.path}';
    if (key == pageKey || seen.contains(key)) {
      continue;
    }

    final isChapterLabel = _chapterLinkTitlePattern.hasMatch(label);
    final isSubpath =
        pageUri.path.length > 1 &&
        resolved.path.startsWith(
          pageUri.path.endsWith('/') ? pageUri.path : '${pageUri.path}/',
        );

    if (isChapterLabel || isSubpath) {
      seen.add(key);
      candidates.add(ChapterLinkCandidate(title: label, uri: resolved));
      if (maxChapters != null && candidates.length >= maxChapters) {
        break;
      }
    }
  }

  return candidates;
}

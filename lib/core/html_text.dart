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

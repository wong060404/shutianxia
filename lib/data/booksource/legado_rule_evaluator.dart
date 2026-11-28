import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../../core/html_text.dart';

/// Evaluates Legado (`shuyuan`) CSS / JSoup Default / basic XPath / JSONPath
/// rules against HTML documents, HTML elements, or JSON payloads.
///
/// Supported syntax:
/// - Combinators: `||` (first non-empty), `&&` (concat), `%%` (interleave)
/// - Regex replace/strip: `##pattern##replacement` (supports `$1`..`$9`),
///   `##pattern` (remove), `##pattern##replacement###` (replace first)
/// - JSoup Default chains (`@`-separated):
///   `class.<cls>[.<idx>]`, `id.<id>[.<idx>]`, `tag.<tag>[.<idx>]`,
///   `text.<needle>[.<idx>]`, `children`, raw CSS selectors, negative &
///   exclusion slices (`.0`, `.-1`, `!0:1:2`, `[0:5]`, `[!0:11]`),
///   and extractors (`text`, `textNodes`, `ownText`, `html`, `all`, `href`,
///   `src`, `alt`, `content`, `value`, `title`, or arbitrary attribute name).
/// - `@css:` prefix, `@XPath:` / `//...` basic XPath, `@json:` / `$.` JSONPath.
/// - `@put:{k:"rule",...}` and `@get:{k}` variable sharing within a context.
class LegadoRuleEvaluator {
  LegadoRuleEvaluator({Map<String, String>? variables})
    : _variables = variables ?? <String, String>{};

  final Map<String, String> _variables;

  Map<String, String> get variables => _variables;

  /// Evaluates a rule expected to return a list of matched elements or JSON
  /// objects (e.g. `ruleSearch.bookList`, `ruleToc.chapterList`).
  List<Object> evaluateElements(Object root, String rule) {
    final trimmed = rule.trim();
    if (trimmed.isEmpty) {
      return const [];
    }

    // Handle leading `@put:{...}` side effects before evaluating the main rule.
    final stripped = _processPutDirectives(root, trimmed);
    if (stripped.isEmpty) {
      return const [];
    }

    // Handle `||` fallback combinator.
    if (_containsTopLevel(stripped, '||')) {
      for (final branch in _splitTopLevel(stripped, '||')) {
        final items = evaluateElements(root, branch);
        if (items.isNotEmpty) {
          return items;
        }
      }
      return const [];
    }

    // Handle `&&` concatenation combinator.
    if (_containsTopLevel(stripped, '&&')) {
      final combined = <Object>[];
      for (final branch in _splitTopLevel(stripped, '&&')) {
        combined.addAll(evaluateElements(root, branch));
      }
      return combined;
    }

    // Handle `%%` interleave combinator.
    if (_containsTopLevel(stripped, '%%')) {
      final groups = _splitTopLevel(
        stripped,
        '%%',
      ).map((b) => evaluateElements(root, b)).toList();
      final maxLen = groups.fold<int>(0, (m, g) => g.length > m ? g.length : m);
      final interleaved = <Object>[];
      for (var i = 0; i < maxLen; i++) {
        for (final g in groups) {
          if (i < g.length) {
            interleaved.add(g[i]);
          }
        }
      }
      return interleaved;
    }

    // Strip any trailing regex spec on element rules (rare, ignore safely).
    final ruleOnly = _splitRegexTail(stripped).rulePart.trim();
    if (ruleOnly.isEmpty) {
      return const [];
    }

    // JSONPath / @json:
    if (ruleOnly.startsWith('@json:') ||
        ruleOnly.startsWith(r'$.') ||
        ruleOnly.startsWith(r'$[')) {
      final expr = ruleOnly.startsWith('@json:')
          ? ruleOnly.substring(6).trim()
          : ruleOnly;
      return _evaluateJsonList(root, expr);
    }

    final baseElements = _asElements(root);
    if (baseElements.isEmpty) {
      return const [];
    }

    // Basic XPath
    if (ruleOnly.startsWith('@XPath:') ||
        ruleOnly.startsWith('//') ||
        ruleOnly.startsWith('.//')) {
      final expr = ruleOnly.startsWith('@XPath:')
          ? ruleOnly.substring(7).trim()
          : ruleOnly;
      return _evaluateXPathElements(baseElements, expr);
    }

    // @css:
    if (ruleOnly.startsWith('@css:')) {
      final cssExpr = ruleOnly.substring(5).trim();
      final atIdx = cssExpr.lastIndexOf('@');
      final selector = atIdx > 0 ? cssExpr.substring(0, atIdx).trim() : cssExpr;
      return _queryCssAll(baseElements, selector);
    }

    // Reverse order prefix `-` in Legado `chapterList` (e.g. `-class.list@dd`).
    var working = ruleOnly;
    var reverse = false;
    if (working.startsWith('-')) {
      reverse = true;
      working = working.substring(1).trim();
    }

    final result = _evaluateDefaultChainElements(baseElements, working);
    return reverse ? result.reversed.toList() : result;
  }

  /// Evaluates a rule expected to return a string value (e.g. book name,
  /// author, URL, intro, chapter content).
  String evaluateString(Object root, String rule, {bool asHtmlText = false}) {
    final trimmed = rule.trim();
    if (trimmed.isEmpty) {
      return '';
    }

    final stripped = _processPutDirectives(root, trimmed);
    if (stripped.isEmpty) {
      return '';
    }

    // Substitute `@get:{var}` references.
    final resolvedGet = stripped.replaceAllMapped(
      RegExp(r'@get:\{([^}]+)\}'),
      (m) => _variables[(m.group(1) ?? '').trim()] ?? '',
    );
    if (resolvedGet != stripped &&
        !resolvedGet.contains('@') &&
        !resolvedGet.contains('##') &&
        !resolvedGet.startsWith('//') &&
        !resolvedGet.startsWith(r'$.')) {
      return resolvedGet.trim();
    }

    // Handle `||` fallback combinator.
    if (_containsTopLevel(resolvedGet, '||')) {
      for (final branch in _splitTopLevel(resolvedGet, '||')) {
        final value = evaluateString(root, branch, asHtmlText: asHtmlText);
        if (value.trim().isNotEmpty) {
          return value;
        }
      }
      return '';
    }

    // Handle `&&` concatenation combinator.
    if (_containsTopLevel(resolvedGet, '&&')) {
      final parts = <String>[];
      for (final branch in _splitTopLevel(resolvedGet, '&&')) {
        final value = evaluateString(root, branch, asHtmlText: asHtmlText);
        if (value.trim().isNotEmpty) {
          parts.add(value.trim());
        }
      }
      return parts.join('\n');
    }

    final split = _splitRegexTail(resolvedGet);
    final rulePart = split.rulePart.trim();

    String extracted;
    if (rulePart.isEmpty) {
      extracted = _stringifyRoot(root, asHtmlText: asHtmlText);
    } else if (rulePart.startsWith('@json:') ||
        rulePart.startsWith(r'$.') ||
        rulePart.startsWith(r'$[')) {
      final expr = rulePart.startsWith('@json:')
          ? rulePart.substring(6).trim()
          : rulePart;
      extracted = _evaluateJsonString(root, expr);
    } else if (rulePart.startsWith('@XPath:') ||
        rulePart.startsWith('//') ||
        rulePart.startsWith('.//')) {
      final expr = rulePart.startsWith('@XPath:')
          ? rulePart.substring(7).trim()
          : rulePart;
      extracted = _evaluateXPathString(
        _asElements(root),
        expr,
        asHtmlText: asHtmlText,
      );
    } else if (rulePart.startsWith('@css:')) {
      extracted = _evaluateCssString(
        _asElements(root),
        rulePart.substring(5).trim(),
        asHtmlText: asHtmlText,
      );
    } else {
      extracted = _evaluateDefaultChainString(
        _asElements(root),
        rulePart,
        asHtmlText: asHtmlText,
      );
    }

    if (split.regexSpecs.isNotEmpty) {
      extracted = applyReplaceRegexSpecs(extracted, split.regexSpecs);
    }

    return extracted.trim();
  }

  /// Applies Legado `replaceRegex` chains (which may contain one or more
  /// `##pattern##replacement` rules separated by newlines or chained `##`).
  static String applyReplaceRegex(String input, String replaceRegexRule) {
    final trimmed = replaceRegexRule.trim();
    if (trimmed.isEmpty || input.isEmpty) {
      return input;
    }

    var current = input;
    for (final rawLine in trimmed.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        continue;
      }
      if (line.startsWith('##')) {
        final specs = _splitRegexTail(line).regexSpecs;
        current = applyReplaceRegexSpecs(current, specs);
      } else {
        // Plain regex without leading `##` means strip matches.
        try {
          current = current.replaceAll(
            RegExp(line, multiLine: true, dotAll: true),
            '',
          );
        } catch (_) {
          // Ignore invalid community regex.
        }
      }
    }
    return current;
  }

  static String applyReplaceRegexSpecs(
    String input,
    List<({String pattern, String replacement, bool replaceFirst})> specs,
  ) {
    var current = input;
    for (final spec in specs) {
      if (spec.pattern.isEmpty) {
        continue;
      }
      try {
        final regex = RegExp(spec.pattern, multiLine: true, dotAll: true);
        final repl = spec.replacement
            .replaceAll(r'\n', '\n')
            .replaceAll(r'\t', '\t');
        if (spec.replaceFirst) {
          current = current.replaceFirstMapped(
            regex,
            (m) => _expandReplacement(repl, m),
          );
        } else {
          current = current.replaceAllMapped(
            regex,
            (m) => _expandReplacement(repl, m),
          );
        }
      } catch (_) {
        // Community rules occasionally contain Java-only regex flags; skip cleanly.
      }
    }
    return current;
  }

  static String _expandReplacement(String template, Match match) {
    return template.replaceAllMapped(RegExp(r'\$(\d)'), (m) {
      final idx = int.tryParse(m.group(1) ?? '');
      if (idx == null || idx > match.groupCount) {
        return '';
      }
      return match.group(idx) ?? '';
    });
  }

  /// Parses an HTML string into a [dom.Document] root for repeated rule calls.
  static Object parseRoot(String rawBody) {
    final trimmed = rawBody.trimLeft();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      try {
        return jsonDecode(trimmed) as Object;
      } catch (_) {
        // Fall through to HTML parsing.
      }
    }
    return html_parser.parse(rawBody);
  }

  // ---------------------------------------------------------------------------
  // @put:{...} variable handling
  // ---------------------------------------------------------------------------

  String _processPutDirectives(Object root, String rule) {
    var working = rule;
    final putRegex = RegExp(r'@put:\s*\{([\s\S]*?)\}');
    for (final match in putRegex.allMatches(rule)) {
      final body = match.group(1) ?? '';
      _parseAndStorePutPairs(root, body);
    }
    working = working.replaceAll(putRegex, '').trim();
    return working;
  }

  void _parseAndStorePutPairs(Object root, String body) {
    // Parse pairs like `n:"[property$=book_name]@content", a:"..."`.
    final pairRegex = RegExp(
      r'''["']?([A-Za-z0-9_]+)["']?\s*:\s*"((?:[^"\\]|\\.)*)"''',
    );
    for (final m in pairRegex.allMatches(body)) {
      final key = (m.group(1) ?? '').trim();
      final subRule = (m.group(2) ?? '').replaceAll(r'\"', '"').trim();
      if (key.isEmpty || subRule.isEmpty) {
        continue;
      }
      final val = evaluateString(root, subRule);
      if (val.isNotEmpty) {
        _variables[key] = val;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // JSoup Default chain evaluation
  // ---------------------------------------------------------------------------

  List<dom.Element> _evaluateDefaultChainElements(
    List<dom.Element> current,
    String rule,
  ) {
    final steps = rule
        .split('@')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    var elements = current;
    for (final step in steps) {
      if (elements.isEmpty) {
        return const [];
      }
      elements = _applyElementStep(elements, step);
    }
    return elements;
  }

  String _evaluateDefaultChainString(
    List<dom.Element> current,
    String rule, {
    required bool asHtmlText,
  }) {
    if (current.isEmpty) {
      return '';
    }
    final steps = rule
        .split('@')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (steps.isEmpty) {
      return _extractFromElements(current, 'text', asHtmlText: asHtmlText);
    }

    var elements = current;
    var extractor = 'text';
    var hasExplicitExtractor = false;

    for (var i = 0; i < steps.length; i++) {
      final step = steps[i];
      final isLast = i == steps.length - 1;
      if (isLast && _isExtractorToken(step)) {
        extractor = step;
        hasExplicitExtractor = true;
        break;
      }
      elements = _applyElementStep(elements, step);
      if (elements.isEmpty) {
        return '';
      }
    }

    if (!hasExplicitExtractor && steps.length == 1) {
      // Single-token bare attribute like `href`, `src`, `text`, `html`.
      if (_isExtractorToken(steps.first)) {
        return _extractFromElements(
          current,
          steps.first,
          asHtmlText: asHtmlText,
        );
      }
    }

    return _extractFromElements(elements, extractor, asHtmlText: asHtmlText);
  }

  bool _isExtractorToken(String step) {
    if (step.contains('.') ||
        step.contains('#') ||
        step.contains('[') ||
        step.contains(' ') ||
        step.contains('!') ||
        step.contains(':')) {
      return false;
    }
    const knownExtractors = {
      'text',
      'textNodes',
      'ownText',
      'html',
      'all',
      'href',
      'src',
      'alt',
      'title',
      'content',
      'value',
      'data-src',
      'data-original',
      'data-url',
      'data-href',
    };
    if (knownExtractors.contains(step)) {
      return true;
    }
    // Any lowercase attribute like `data-*` or simple attribute token when it is
    // NOT an HTML tag name like `a`, `p`, `div`, `li`, `dd`, `tr`, `td`, `img`, `span`.
    const commonTags = {
      'a',
      'p',
      'div',
      'span',
      'li',
      'ul',
      'ol',
      'dd',
      'dt',
      'dl',
      'tr',
      'td',
      'th',
      'table',
      'tbody',
      'img',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
      'em',
      'i',
      'b',
      'strong',
      'small',
      'font',
      'meta',
      'option',
      'select',
      'article',
      'section',
      'header',
      'footer',
      'nav',
      'main',
      'children',
    };
    return !commonTags.contains(step.toLowerCase()) &&
        RegExp(r'^[a-zA-Z][a-zA-Z0-9_-]*$').hasMatch(step);
  }

  List<dom.Element> _applyElementStep(List<dom.Element> parents, String step) {
    if (step == 'children') {
      return [for (final p in parents) ...p.children];
    }

    // Separate trailing index/slice selector (e.g. `.0`, `.-1`, `!0:1:2`, `[0:5]`).
    final parsed = _parseStepAndIndex(step);
    final selectorExpr = parsed.selector.trim();
    final matched = <dom.Element>[];

    if (selectorExpr.startsWith('class.')) {
      final cls = selectorExpr.substring(6).trim();
      final classes = cls
          .split(RegExp(r'\s+'))
          .where((c) => c.isNotEmpty)
          .map(_escapeCssIdent)
          .toList();
      if (classes.isNotEmpty) {
        final css = classes.map((c) => '.$c').join();
        matched.addAll(_queryCssAll(parents, css));
      }
    } else if (selectorExpr.startsWith('id.')) {
      final id = _escapeCssIdent(selectorExpr.substring(3).trim());
      if (id.isNotEmpty) {
        matched.addAll(_queryCssAll(parents, '#$id'));
      }
    } else if (selectorExpr.startsWith('tag.')) {
      final tag = selectorExpr.substring(4).trim();
      if (tag.isNotEmpty) {
        matched.addAll(_queryCssAll(parents, tag));
      }
    } else if (selectorExpr.startsWith('text.')) {
      final needle = selectorExpr.substring(5).trim();
      if (needle.isNotEmpty) {
        for (final parent in parents) {
          for (final el in parent.querySelectorAll('a,button,span,li,div,p')) {
            if (el.text.trim().contains(needle)) {
              matched.add(el);
            }
          }
        }
      }
    } else if (selectorExpr.isNotEmpty) {
      matched.addAll(_queryCssAll(parents, selectorExpr));
    } else {
      matched.addAll(parents);
    }

    if (parsed.indexSpec == null || parsed.indexSpec!.isEmpty) {
      return matched;
    }
    return _applyIndexSpec(matched, parsed.indexSpec!);
  }

  /// Splits a step like `class.author.0`, `tag.a.-1`, `dd!0:1:2`, or
  /// `.item[0:5]` into its base selector and optional index specification.
  ({String selector, String? indexSpec}) _parseStepAndIndex(String step) {
    // Bracket index syntax `[0:5]` or `[!0:11]` or `[-1]` (NOT CSS `[attr=val]`).
    final bracketMatch = RegExp(r'\[([!\-0-9:,]+)\]$').firstMatch(step);
    if (bracketMatch != null) {
      return (
        selector: step.substring(0, bracketMatch.start),
        indexSpec: bracketMatch.group(1),
      );
    }

    // Exclusion syntax `dd!0:1:2:3` or `li!0`.
    final bangIdx = step.indexOf('!');
    if (bangIdx > 0) {
      final tail = step.substring(bangIdx);
      if (RegExp(r'^![\-0-9:,]+$').hasMatch(tail)) {
        return (selector: step.substring(0, bangIdx), indexSpec: tail);
      }
    }

    // Trailing dot index `.0`, `.-1`, `.1` (common in `class.foo.0`, `a.0`, `.small.2`).
    final dotIndexMatch = RegExp(r'\.(-?\d+)$').firstMatch(step);
    if (dotIndexMatch != null) {
      return (
        selector: step.substring(0, dotIndexMatch.start),
        indexSpec: dotIndexMatch.group(1),
      );
    }

    return (selector: step, indexSpec: null);
  }

  List<dom.Element> _applyIndexSpec(List<dom.Element> items, String spec) {
    if (items.isEmpty) {
      return const [];
    }
    final trimmed = spec.trim();
    if (trimmed.isEmpty) {
      return items;
    }

    final exclude = trimmed.startsWith('!');
    final body = exclude ? trimmed.substring(1) : trimmed;
    final selectedIndices = <int>{};
    final orderedIndices = <int>[];

    // Legado uses `:` either as a list of indices (`!0:1:2:3`) OR as a slice
    // (`0:5` when inside brackets). Distinguish: if there are > 2 colon parts
    // (like `0:1:2:3`) treat as explicit index list; if 2 parts `a:b` with
    // exclude (`!0:1`) treat both as explicit indices unless `b > a + 1` in
    // bracket slice; handle both safely.
    final parts = body.split(':');
    if (parts.length == 1) {
      for (final token in body.split(',')) {
        final idx = _resolveSingleIndex(token, items.length);
        if (idx != null && selectedIndices.add(idx)) {
          orderedIndices.add(idx);
        }
      }
    } else if (parts.length == 2 && !body.contains(',')) {
      final startRaw = parts[0].trim();
      final endRaw = parts[1].trim();
      final start = startRaw.isEmpty
          ? 0
          : (_resolveSingleIndex(startRaw, items.length) ?? 0);
      final end = endRaw.isEmpty
          ? items.length - 1
          : (_resolveSingleIndex(endRaw, items.length) ?? items.length - 1);
      if (start <= end) {
        for (var i = start; i <= end && i < items.length; i++) {
          if (selectedIndices.add(i)) {
            orderedIndices.add(i);
          }
        }
      } else {
        for (var i = start; i >= end && i >= 0; i--) {
          if (selectedIndices.add(i)) {
            orderedIndices.add(i);
          }
        }
      }
    } else {
      for (final token in body.split(RegExp(r'[:,]'))) {
        final idx = _resolveSingleIndex(token, items.length);
        if (idx != null && selectedIndices.add(idx)) {
          orderedIndices.add(idx);
        }
      }
    }

    if (exclude) {
      return [
        for (var i = 0; i < items.length; i++)
          if (!selectedIndices.contains(i)) items[i],
      ];
    }
    return [for (final i in orderedIndices) items[i]];
  }

  int? _resolveSingleIndex(String token, int length) {
    final parsed = int.tryParse(token.trim());
    if (parsed == null) {
      return null;
    }
    final resolved = parsed < 0 ? length + parsed : parsed;
    if (resolved < 0 || resolved >= length) {
      return null;
    }
    return resolved;
  }

  String _extractFromElements(
    List<dom.Element> elements,
    String extractor, {
    required bool asHtmlText,
  }) {
    if (elements.isEmpty) {
      return '';
    }
    switch (extractor) {
      case 'html':
      case 'all':
        final joinedHtml = elements.map((e) => e.innerHtml).join('\n');
        return asHtmlText ? htmlToPlainText(joinedHtml) : joinedHtml;
      case 'text':
        if (asHtmlText) {
          final joinedHtml = elements.map((e) => e.innerHtml).join('\n\n');
          final plain = htmlToPlainText(joinedHtml);
          if (plain.isNotEmpty) {
            return plain;
          }
        }
        return elements
            .map((e) => e.text.trim())
            .where((t) => t.isNotEmpty)
            .join('\n');
      case 'textNodes':
        final lines = <String>[];
        for (final el in elements) {
          for (final node in el.nodes) {
            if (node.nodeType == dom.Node.TEXT_NODE) {
              final text = (node.text ?? '').trim();
              if (text.isNotEmpty) {
                lines.add(text);
              }
            }
          }
        }
        return lines.join('\n');
      case 'ownText':
        final lines = <String>[];
        for (final el in elements) {
          final own = el.nodes
              .where((n) => n.nodeType == dom.Node.TEXT_NODE)
              .map((n) => (n.text ?? '').trim())
              .where((t) => t.isNotEmpty)
              .join(' ');
          if (own.isNotEmpty) {
            lines.add(own);
          }
        }
        return lines.join('\n');
      default:
        for (final el in elements) {
          final attr = el.attributes[extractor]?.trim();
          if (attr != null && attr.isNotEmpty) {
            return attr;
          }
        }
        return '';
    }
  }

  // ---------------------------------------------------------------------------
  // @css: evaluation
  // ---------------------------------------------------------------------------

  String _evaluateCssString(
    List<dom.Element> roots,
    String cssExpr, {
    required bool asHtmlText,
  }) {
    if (roots.isEmpty || cssExpr.isEmpty) {
      return '';
    }
    final atIdx = cssExpr.lastIndexOf('@');
    if (atIdx > 0) {
      final selector = cssExpr.substring(0, atIdx).trim();
      final extractor = cssExpr.substring(atIdx + 1).trim();
      final matched = _queryCssAll(roots, selector);
      return _extractFromElements(matched, extractor, asHtmlText: asHtmlText);
    }
    final matched = _queryCssAll(roots, cssExpr);
    return _extractFromElements(matched, 'text', asHtmlText: asHtmlText);
  }

  // ---------------------------------------------------------------------------
  // Basic XPath evaluation (covers real shuyuan XPath patterns)
  // ---------------------------------------------------------------------------

  List<dom.Element> _evaluateXPathElements(
    List<dom.Element> roots,
    String xpath,
  ) {
    final css = _xpathToCss(xpath);
    if (css == null || css.isEmpty) {
      return const [];
    }
    return _queryCssAll(roots, css);
  }

  String _evaluateXPathString(
    List<dom.Element> roots,
    String xpath, {
    required bool asHtmlText,
  }) {
    var expr = xpath.trim();
    if (expr.isEmpty || roots.isEmpty) {
      return '';
    }

    // Handle `//@attr` directly on root elements or descendants.
    final bareAttr = RegExp(r'^\.?//@([a-zA-Z0-9_-]+)$').firstMatch(expr);
    if (bareAttr != null) {
      final attr = bareAttr.group(1)!;
      for (final r in roots) {
        final direct = r.attributes[attr]?.trim();
        if (direct != null && direct.isNotEmpty) {
          return direct;
        }
        final child = r.querySelector('[$attr]');
        final val = child?.attributes[attr]?.trim();
        if (val != null && val.isNotEmpty) {
          return val;
        }
      }
      return '';
    }

    var extractor = 'text';
    final attrMatch = RegExp(r'/@([a-zA-Z0-9_-]+)$').firstMatch(expr);
    if (attrMatch != null) {
      extractor = attrMatch.group(1)!;
      expr = expr.substring(0, attrMatch.start);
    } else if (expr.endsWith('/text()')) {
      extractor = asHtmlText ? 'text' : 'textNodes';
      expr = expr.substring(0, expr.length - 7);
    } else if (expr.endsWith('/html()')) {
      extractor = 'html';
      expr = expr.substring(0, expr.length - 7);
    }

    final css = _xpathToCss(expr);
    if (css == null || css.isEmpty) {
      return '';
    }
    final matched = _queryCssAll(roots, css);
    return _extractFromElements(matched, extractor, asHtmlText: asHtmlText);
  }

  /// Translates common Legado XPath expressions (e.g.
  /// `//meta[@property="og:novel:author"]`, `//*[@class="chapter"]/a`,
  /// `//div[@id='content']`, `//dt//span`) into CSS selectors.
  static String? _xpathToCss(String xpath) {
    var expr = xpath.trim();
    if (expr.startsWith('.//')) {
      expr = expr.substring(3);
    } else if (expr.startsWith('//')) {
      expr = expr.substring(2);
    } else if (expr.startsWith('/')) {
      expr = expr.substring(1);
    }
    if (expr.isEmpty) {
      return null;
    }

    // Replace `//` with descendant combinator and `/` with child combinator.
    // Split cautiously outside brackets.
    final tokens = <String>[];
    final combinators = <String>[];
    final buf = StringBuffer();
    var bracketDepth = 0;
    for (var i = 0; i < expr.length; i++) {
      final ch = expr[i];
      if (ch == '[') {
        bracketDepth++;
        buf.write(ch);
      } else if (ch == ']') {
        bracketDepth = (bracketDepth - 1).clamp(0, 99);
        buf.write(ch);
      } else if (ch == '/' && bracketDepth == 0) {
        tokens.add(buf.toString().trim());
        buf.clear();
        if (i + 1 < expr.length && expr[i + 1] == '/') {
          combinators.add(' ');
          i++;
        } else {
          combinators.add(' > ');
        }
      } else {
        buf.write(ch);
      }
    }
    if (buf.isNotEmpty) {
      tokens.add(buf.toString().trim());
    }

    final cssParts = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      final converted = _xpathSegmentToCss(tokens[i]);
      if (converted == null) {
        return null;
      }
      if (i > 0) {
        cssParts.add(combinators[i - 1]);
      }
      cssParts.add(converted);
    }
    return cssParts.join();
  }

  static String? _xpathSegmentToCss(String segment) {
    if (segment.isEmpty) {
      return null;
    }
    final match = RegExp(r'^([a-zA-Z0-9_*]+)(.*)$').firstMatch(segment);
    if (match == null) {
      return null;
    }
    var tag = match.group(1)!;
    final predicates = match.group(2)!.trim();
    if (predicates.isEmpty) {
      return tag;
    }

    final out = StringBuffer(tag == '*' ? '' : tag);
    for (final predMatch in RegExp(r'\[([^\]]+)\]').allMatches(predicates)) {
      final pred = predMatch.group(1)!.trim();
      // `not(@class='blue')`
      final notAttr = RegExp(r'''^not\(@([a-zA-Z0-9_-]+)=['"]([^'"]+)['"]\)$''')
          .firstMatch(pred);
      if (notAttr != null) {
        out.write(':not([${notAttr.group(1)}="${notAttr.group(2)}"])');
        continue;
      }
      // `@attr="value"`
      final eqAttr = RegExp(r'''^@([a-zA-Z0-9_-]+)=['"]([^'"]+)['"]$''')
          .firstMatch(pred);
      if (eqAttr != null) {
        final attr = eqAttr.group(1)!;
        final val = eqAttr.group(2)!;
        out.write('[$attr="$val"]');
        continue;
      }
      // `contains(@attr, 'value')`
      final containsAttr = RegExp(
        r'''^contains\(@([a-zA-Z0-9_-]+)\s*,\s*['"]([^'"]+)['"]\)$''',
      ).firstMatch(pred);
      if (containsAttr != null) {
        out.write('[${containsAttr.group(1)}*="${containsAttr.group(2)}"]');
        continue;
      }
      // Numeric position `[1]` -> `:nth-of-type(1)`
      final pos = int.tryParse(pred);
      if (pos != null && pos >= 1) {
        out.write(':nth-of-type($pos)');
        continue;
      }
    }

    final result = out.toString();
    return result.isEmpty ? '*' : result;
  }

  // ---------------------------------------------------------------------------
  // JSONPath evaluation
  // ---------------------------------------------------------------------------

  List<Object> _evaluateJsonList(Object root, String expr) {
    final value = _resolveJsonPath(root, expr);
    if (value == null) {
      return const [];
    }
    if (value is List) {
      return value.whereType<Object>().toList();
    }
    return [value];
  }

  String _evaluateJsonString(Object root, String expr) {
    final value = _resolveJsonPath(root, expr);
    if (value == null) {
      return '';
    }
    if (value is String) {
      return value;
    }
    if (value is List) {
      return value
          .map((e) => e?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .join('\n');
    }
    return value.toString();
  }

  Object? _resolveJsonPath(Object root, String expr) {
    Object? current = root;
    if (current is dom.Document) {
      try {
        current = jsonDecode(current.body?.text ?? current.outerHtml);
      } catch (_) {
        return null;
      }
    }

    var path = expr.trim();
    if (path.startsWith(r'$.')) {
      path = path.substring(2);
    } else if (path.startsWith(r'$')) {
      path = path.substring(1);
    }
    if (path.isEmpty) {
      return current;
    }

    final segments = RegExp(r'[^.\[\]]+')
        .allMatches(path)
        .map((m) => m.group(0)!.replaceAll("'", '').replaceAll('"', ''))
        .toList();

    for (final seg in segments) {
      if (current == null) {
        return null;
      }
      if (seg == '*') {
        if (current is List) {
          continue;
        }
        if (current is Map) {
          current = current.values.toList();
          continue;
        }
      }
      if (current is Map) {
        current = current[seg];
      } else if (current is List) {
        final idx = int.tryParse(seg);
        if (idx != null) {
          final resolved = idx < 0 ? current.length + idx : idx;
          current = (resolved >= 0 && resolved < current.length)
              ? current[resolved]
              : null;
        } else {
          // Project field across list of maps.
          final projected = <Object>[];
          for (final item in current) {
            if (item is Map && item[seg] != null) {
              projected.add(item[seg] as Object);
            }
          }
          current = projected;
        }
      } else {
        return null;
      }
    }
    return current;
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static List<dom.Element> _asElements(Object root) {
    if (root is dom.Element) {
      return [root];
    }
    if (root is dom.Document) {
      final docEl = root.documentElement;
      if (docEl != null) {
        return [docEl];
      }
      return root.children;
    }
    if (root is String) {
      final doc = html_parser.parse(root);
      return doc.documentElement != null ? [doc.documentElement!] : const [];
    }
    return const [];
  }

  static String _stringifyRoot(Object root, {required bool asHtmlText}) {
    if (root is dom.Element) {
      return asHtmlText ? htmlToPlainText(root.innerHtml) : root.text;
    }
    if (root is dom.Document) {
      return asHtmlText
          ? htmlToPlainText(root.body?.innerHtml ?? root.outerHtml)
          : (root.body?.text ?? '');
    }
    return root.toString();
  }

  static List<dom.Element> _queryCssAll(
    List<dom.Element> roots,
    String selector,
  ) {
    final clean = selector.trim();
    if (clean.isEmpty) {
      return const [];
    }
    final out = <dom.Element>[];
    for (final root in roots) {
      try {
        out.addAll(root.querySelectorAll(clean));
      } catch (_) {
        // Ignore unsupported CSS pseudo-selectors cleanly.
      }
    }
    return out;
  }

  static String _escapeCssIdent(String raw) {
    return raw.replaceAll(RegExp(r'([^a-zA-Z0-9_-])'), r'\$1');
  }

  static bool _containsTopLevel(String rule, String op) {
    return _splitTopLevel(rule, op).length > 1;
  }

  static List<String> _splitTopLevel(String rule, String op) {
    // Do not split inside `##regex` sections, quotes, or brackets.
    final regexIdx = rule.indexOf('##');
    final head = regexIdx >= 0 ? rule.substring(0, regexIdx) : rule;
    final tail = regexIdx >= 0 ? rule.substring(regexIdx) : '';

    final parts = <String>[];
    final buf = StringBuffer();
    var bracketDepth = 0;
    var braceDepth = 0;
    String? quote;

    for (var i = 0; i < head.length; i++) {
      final ch = head[i];
      if (quote != null) {
        buf.write(ch);
        if (ch == quote && (i == 0 || head[i - 1] != r'\')) {
          quote = null;
        }
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
        buf.write(ch);
        continue;
      }
      if (ch == '[') {
        bracketDepth++;
      } else if (ch == ']') {
        bracketDepth = (bracketDepth - 1).clamp(0, 99);
      } else if (ch == '{') {
        braceDepth++;
      } else if (ch == '}') {
        braceDepth = (braceDepth - 1).clamp(0, 99);
      }

      if (bracketDepth == 0 && braceDepth == 0 && head.startsWith(op, i)) {
        parts.add(buf.toString().trim());
        buf.clear();
        i += op.length - 1;
        continue;
      }
      buf.write(ch);
    }
    parts.add((buf.toString() + tail).trim());
    return parts.where((p) => p.isNotEmpty).toList();
  }

  static ({
    String rulePart,
    List<({String pattern, String replacement, bool replaceFirst})> regexSpecs,
  })
  _splitRegexTail(String rule) {
    final idx = rule.indexOf('##');
    if (idx < 0) {
      return (rulePart: rule, regexSpecs: const []);
    }
    final rulePart = rule.substring(0, idx);
    final rawTail = rule.substring(idx + 2);
    // Split on `##` while preserving `###` (replaceFirst marker).
    final replaceFirst = rawTail.endsWith('###');
    final cleanTail = replaceFirst
        ? rawTail.substring(0, rawTail.length - 3)
        : rawTail;
    final segments = cleanTail.split('##');
    final pattern = segments.isNotEmpty ? segments[0] : '';
    final replacement = segments.length >= 2 ? segments[1] : '';
    return (
      rulePart: rulePart,
      regexSpecs: [
        (
          pattern: pattern,
          replacement: replacement,
          replaceFirst: replaceFirst,
        ),
      ],
    );
  }
}

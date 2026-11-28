import 'package:meta/meta.dart';

import 'web_book_cleaning.dart';

/// Result of validating an AI-organized chapter chunk against fidelity and
/// anti-hallucination guardrails.
@immutable
class ChunkValidationResult {
  const ChunkValidationResult({
    required this.accepted,
    required this.text,
    this.rejectionReason,
  });

  final bool accepted;
  final String text;
  final String? rejectionReason;
}

/// Pure-Dart deterministic book text cleaner, fluency line-break repairer,
/// paragraph-aware chunker, and AI-cleaning fidelity guard.
///
/// Designed for 「書本整理」:
/// - Removes ads, site URLs, watermarks, begging/promotion notices, navigation
///   remnants, garbled HTML entities, and zero-width characters.
/// - Repairs broken mid-sentence hard line wraps to ensure smooth reading flow
///   while preserving real paragraph and dialogue boundaries.
/// - Guards AI output so it can never truncate, summarize, add commentary, or
///   hallucinate new plot lines.
class BookTextOrganizer {
  const BookTextOrganizer._();

  static const int defaultMaxChunkChars = 2800;

  static final RegExp _zeroWidthChars = RegExp(
    r'[\u200B-\u200F\u202A-\u202E\u2060\uFEFF\u00AD]',
  );

  static final List<RegExp> _extraPromoLinePatterns = [
    RegExp(
      r'(?:https?://|www\.|m\.)[a-zA-Z0-9\-]+\.[a-zA-Z]{2,}',
      caseSensitive: false,
    ),
    RegExp(
      r'\b(?:w\s*w\s*w|h\s*t\s*t\s*p)\s*[\.。:：]\s*[a-z0-9\s]+[\.。]\s*(?:c\s*o\s*m|n\s*e\s*t|c\s*n|o\s*r\s*g|c\s*c|l\s*a|t\s*o\s*p|x\s*y\s*z)',
      caseSensitive: false,
    ),
    RegExp(r'求(?:月票|推[薦荐]票|收藏|[訂订][閱阅]|打[賞赏]|花花|[鮮鲜]花|[評评][價价]票|[紅红]票)'),
    RegExp(
      r'(?:書|书)友群|QQ群|微信公[眾众][號号]|加群|[歡欢]迎加入|[點擊击]上方|[長长]按[關关]注',
      caseSensitive: false,
    ),
    RegExp(
      r'(?:筆|笔)趣[閣阁]|[飄飘]天文[學学]|[頂顶][點点]小[說说]|八一中文[網网]|起[點点]中文[網网]首[發发]|縱橫中文[網网]|全本小[說说][網网]|手[機机]版[閱阅][讀读][網网]址',
    ),
    RegExp(
      r'本章[還还]未完|本小[說说]首[發发]|免[費费][閱阅][讀读]全文|最新章[節节]請[訪访][問问]|[記记]住[網网]址|域名[為为]|手[機机][閱阅][讀读]更方便',
    ),
    RegExp(
      r'^[\(\[（【《].{0,24}(?:廣告|广告|推[薦荐]|求票|首[發发]|更新|無彈窗|无弹窗).{0,24}[\)\]）】》]$',
    ),
    RegExp(r'^-{2,}\s*(?:廣告|广告|本章完|未完待[續续]|推[薦荐]|PS|作者有[話话][說说]).*$'),
    RegExp(r'^={3,}$|^-{4,}$|^\*{4,}$|^~{4,}$'),
  ];

  static final RegExp _terminalPunctuation = RegExp(
    r'[。！？…!?."”’』」\)）》】—─：:；;]$',
  );

  static final RegExp _dialogueOrSectionStarter = RegExp(
    r'^(?:[「『“"\(（【《]|第[零一二三四五六七八九十百千萬万\d]+[章回節节卷部集]|(?:一|二|三|四|五|六|七|八|九|十|\d+)[、\.．\s]|PS[:：]|作者)',
  );

  static final List<RegExp> _metaCommentaryPrefixes = [
    RegExp(r'^(?:好的|當然|当然|以下是|這裏是|这里是|整理[後后]|清理[後后]|修改[說说]明|[註注]意|已[為为您]您)'),
    RegExp(
      r'^(?:here is|here are|sure[,!:]|certainly[,!:]|below is|cleaned text|note:)',
      caseSensitive: false,
    ),
  ];

  /// Deterministically cleans [rawContent] without altering genuine prose:
  /// decodes stray HTML entities, strips zero-width watermarks & ad/URL lines,
  /// removes duplicated chapter heading at top, and repairs broken mid-sentence
  /// hard line wraps for smooth reading fluency.
  static String cleanDeterministically(
    String rawContent, {
    String? chapterTitle,
  }) {
    var text = rawContent
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_zeroWidthChars, '');

    if (text.trim().isEmpty) {
      return '';
    }

    text = _decodeStrayHtmlEntities(text);

    // First run existing deterministic web noise stripper.
    text = WebBookCleaning.stripCommonWebNoiseLines(text);

    // Strip extended ad/URL/watermark/solicitation lines while protecting long
    // literary paragraphs (> 140 chars are never treated as standalone ad lines).
    final rawParagraphs = text
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    final filteredParagraphs = <String>[];
    for (final para in rawParagraphs) {
      final keptLines = <String>[];
      for (final rawLine in para.split('\n')) {
        final cleanedLine = _normalizeInlineSpacing(rawLine);
        if (cleanedLine.isEmpty) {
          continue;
        }
        if (_isExtendedAdOrNoiseLine(cleanedLine)) {
          continue;
        }
        keptLines.add(cleanedLine);
      }
      if (keptLines.isNotEmpty) {
        final repaired = repairBrokenLineBreaks(keptLines.join('\n'));
        filteredParagraphs.addAll(
          repaired
              .split(RegExp(r'\n{2,}'))
              .map((p) => p.trim())
              .where((p) => p.isNotEmpty),
        );
      }
    }

    // Remove duplicated chapter title at the very start of body text.
    if (filteredParagraphs.length > 1 &&
        chapterTitle != null &&
        chapterTitle.trim().isNotEmpty) {
      final normalizedTitle = _normalizeForTitleCompare(chapterTitle);
      final normalizedFirst = _normalizeForTitleCompare(
        filteredParagraphs.first,
      );
      if (normalizedTitle.isNotEmpty && normalizedFirst == normalizedTitle) {
        filteredParagraphs.removeAt(0);
      }
    }

    if (filteredParagraphs.isEmpty) {
      return rawContent.trim();
    }

    return filteredParagraphs.join('\n\n').trim();
  }

  /// Joins broken mid-sentence hard line wraps inside a single paragraph block
  /// while keeping real paragraph boundaries, dialogue starts, and short
  /// verse/poetic lines intact.
  static String repairBrokenLineBreaks(String paragraphBlock) {
    final lines = paragraphBlock
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length <= 1) {
      return lines.isEmpty ? '' : lines.first;
    }

    final merged = <String>[lines.first];
    for (var i = 1; i < lines.length; i++) {
      final prev = merged.last;
      final next = lines[i];

      if (_shouldJoinBrokenLines(prev, next)) {
        final needsSpace =
            _endsWithAsciiWord(prev) && _startsWithAsciiWord(next);
        merged[merged.length - 1] = needsSpace ? '$prev $next' : '$prev$next';
      } else {
        merged.add(next);
      }
    }

    return merged.join('\n\n');
  }

  static bool _shouldJoinBrokenLines(String prev, String next) {
    // Keep sentence-ending punctuation as a true paragraph break.
    if (_terminalPunctuation.hasMatch(prev)) {
      return false;
    }
    // Keep dialogue openers and section headings on their own paragraphs.
    if (_dialogueOrSectionStarter.hasMatch(next)) {
      return false;
    }
    // Keep short poem / couplet / title lines unbroken unless the previous line
    // clearly wrapped mid-clause (>= 16 chars or ends with a comma/pause).
    final endsWithMidClause = RegExp(r'[，,、]$').hasMatch(prev);
    if (!endsWithMidClause && prev.length < 16) {
      return false;
    }
    return true;
  }

  static bool _endsWithAsciiWord(String s) =>
      s.isNotEmpty && RegExp(r'[A-Za-z0-9]$').hasMatch(s);

  static bool _startsWithAsciiWord(String s) =>
      s.isNotEmpty && RegExp(r'^[A-Za-z0-9]').hasMatch(s);

  /// Splits [text] into bounded chunks along paragraph (`\n\n`) boundaries so
  /// each AI request stays well within context/output limits.
  static List<String> splitIntoChunks(
    String text, {
    int maxChunkChars = defaultMaxChunkChars,
  }) {
    final normalized = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .trim();
    if (normalized.isEmpty) {
      return const [];
    }
    if (normalized.length <= maxChunkChars) {
      return [normalized];
    }

    final paragraphs = normalized
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    final chunks = <String>[];
    final buffer = StringBuffer();

    void flush() {
      final current = buffer.toString().trim();
      if (current.isNotEmpty) {
        chunks.add(current);
      }
      buffer.clear();
    }

    for (final para in paragraphs) {
      if (para.length > maxChunkChars) {
        flush();
        chunks.addAll(_splitOversizedParagraph(para, maxChunkChars));
        continue;
      }
      final projected = buffer.isEmpty
          ? para.length
          : buffer.length + 2 + para.length;
      if (projected > maxChunkChars) {
        flush();
      }
      if (buffer.isNotEmpty) {
        buffer.write('\n\n');
      }
      buffer.write(para);
    }
    flush();

    return chunks;
  }

  static List<String> _splitOversizedParagraph(
    String paragraph,
    int maxChunkChars,
  ) {
    final pieces = <String>[];
    var start = 0;
    while (start < paragraph.length) {
      final remaining = paragraph.length - start;
      if (remaining <= maxChunkChars) {
        pieces.add(paragraph.substring(start).trim());
        break;
      }
      var splitAt = start + maxChunkChars;
      // Prefer splitting on sentence punctuation near the end of the window.
      final window = paragraph.substring(start, splitAt);
      final lastBreak = window.lastIndexOf(RegExp(r'[。！？!?；;]\s*'));
      if (lastBreak > maxChunkChars ~/ 2) {
        splitAt = start + lastBreak + 1;
      }
      pieces.add(paragraph.substring(start, splitAt).trim());
      start = splitAt;
    }
    return pieces.where((p) => p.isNotEmpty).toList();
  }

  /// Validates an AI-cleaned chunk against [deterministicInput] to ensure the
  /// model did not truncate, summarize, hallucinate, or emit meta-commentary.
  static ChunkValidationResult validateAiCleanedChunk({
    required String deterministicInput,
    required String aiOutput,
  }) {
    var cleaned = aiOutput
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_zeroWidthChars, '')
        .trim();

    // Unwrap accidental markdown code fences.
    final fenceMatch = RegExp(
      r'^```(?:text|markdown|txt)?\s*\n([\s\S]*?)\n```$',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (fenceMatch != null) {
      cleaned = (fenceMatch.group(1) ?? '').trim();
    }

    if (cleaned.isEmpty) {
      return ChunkValidationResult(
        accepted: false,
        text: deterministicInput,
        rejectionReason: 'empty_output',
      );
    }

    final firstLine = cleaned.split('\n').first.trim();
    for (final prefix in _metaCommentaryPrefixes) {
      if (prefix.hasMatch(firstLine) &&
          !prefix.hasMatch(deterministicInput.trim())) {
        return ChunkValidationResult(
          accepted: false,
          text: deterministicInput,
          rejectionReason: 'meta_commentary',
        );
      }
    }

    final inputCore = _countSubstantiveChars(deterministicInput);
    final outputCore = _countSubstantiveChars(cleaned);

    if (inputCore >= 40) {
      final ratio = outputCore / inputCore;
      // Allow up to 28% drop on short/ad-heavy chunks, 22% on long prose chunks.
      final minRatio = inputCore >= 300 ? 0.78 : 0.72;
      if (ratio < minRatio) {
        return ChunkValidationResult(
          accepted: false,
          text: deterministicInput,
          rejectionReason: 'over_truncated',
        );
      }
      if (ratio > 1.08) {
        return ChunkValidationResult(
          accepted: false,
          text: deterministicInput,
          rejectionReason: 'expanded_or_hallucinated',
        );
      }
    }

    return ChunkValidationResult(accepted: true, text: cleaned);
  }

  static int _countSubstantiveChars(String text) {
    return RegExp(r'[\u3400-\u9FFF\uF900-\uFAFFa-zA-Z0-9]')
        .allMatches(text)
        .length;
  }

  static bool _isExtendedAdOrNoiseLine(String line) {
    if (line.length > 140) {
      return false;
    }
    for (final pattern in _extraPromoLinePatterns) {
      if (pattern.hasMatch(line)) {
        return true;
      }
    }
    return false;
  }

  static String _normalizeInlineSpacing(String line) {
    // Convert ideographic leading spaces & tabs to single spaces, then trim.
    var s = line.replaceAll('\u3000', ' ').replaceAll('\t', ' ').trim();
    if (s.isEmpty) {
      return '';
    }
    // Collapse multiple consecutive spaces inside a line.
    s = s.replaceAll(RegExp(r' {2,}'), ' ');
    return s;
  }

  static String _decodeStrayHtmlEntities(String input) {
    var text = input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#160;', ' ')
        .replaceAll('&quot;', '"')
        .replaceAll('&#34;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&')
        .replaceAll('&mdash;', '——')
        .replaceAll('&hellip;', '……')
        .replaceAll('&ldquo;', '“')
        .replaceAll('&rdquo;', '”');

    // Decode remaining numeric entities like &#x3000; or &#12288;.
    text = text.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]{2,6});'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      if (code == null || code < 0x20 || code > 0x10FFFF) {
        return '';
      }
      return String.fromCharCode(code);
    });
    text = text.replaceAllMapped(RegExp(r'&#(\d{2,7});'), (m) {
      final code = int.tryParse(m.group(1)!);
      if (code == null || code < 0x20 || code > 0x10FFFF) {
        return '';
      }
      return String.fromCharCode(code);
    });
    return text;
  }

  static String _normalizeForTitleCompare(String raw) {
    return raw.replaceAll(RegExp(r'[\s\u3000:：\-—_·•「」『』《》【】\[\]()（）]'), '');
  }
}

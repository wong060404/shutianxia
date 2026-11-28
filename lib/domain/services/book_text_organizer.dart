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

/// Result of applying a diff-only AI paragraph patch to a chapter.
@immutable
class ParagraphPatchOutcome {
  const ParagraphPatchOutcome({
    required this.text,
    required this.deletedCount,
    required this.editedCount,
    required this.rejectedCount,
  });

  final String text;
  final int deletedCount;
  final int editedCount;
  final int rejectedCount;

  bool get changed => deletedCount > 0 || editedCount > 0;
}

/// Pure-Dart deterministic book text cleaner, cross-chapter boilerplate
/// detector, suspicious-paragraph triage engine, fluency line-break repairer,
/// paragraph-aware chunker, and AI-cleaning fidelity guard.
///
/// Designed for ultra-low-token 「書本整理」:
/// 1. Cross-chapter recurring watermark/boilerplate auto-detection (0 tokens).
/// 2. Inline & line-level ad/URL/watermark scrubbing + broken wrap repair (0 tokens).
/// 3. High-precision suspicious paragraph triage so AI only inspects a tiny
///    fraction of paragraphs and returns compact JSON diffs (95%+ token savings).
/// 4. Strict fidelity guards so AI can never truncate, summarize, add
///    commentary, or hallucinate new plot lines.
class BookTextOrganizer {
  const BookTextOrganizer._();

  /// Larger chunk size for optional full-text deep rewrite mode to reduce
  /// redundant system-prompt overhead across chunks.
  static const int defaultMaxChunkChars = 4800;

  /// Hard upper bound for a single paragraph eligible for AI deletion.
  static const int maxDeletableParagraphChars = 220;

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
    RegExp(
      r'求(?:保底)?(?:月票|推[薦荐]票|推[薦荐]|收藏|[訂订][閱阅]|首[訂订]|全[訂订]|追[讀读]|打[賞赏]|花花|[鮮鲜]花|[評评][價价]票|[紅红]票|[銀银]票)',
    ),
    RegExp(
      r'(?:書|书)友群|QQ群|Q群|微信公[眾众][號号]|加群|[歡欢]迎加入|[點擊击]上方|[長长]按[關关]注|[關关]注公[眾众][號号]',
      caseSensitive: false,
    ),
    RegExp(
      r'(?:筆|笔)趣[閣阁]|[飄飘]天文[學学]|[頂顶][點点]小[說说]|八一中文[網网]|起[點点]中文[網网]首[發发]|縱橫中文[網网]|全本小[說说][網网]|手[機机]版[閱阅][讀读][網网]址|[無无][彈弹]窗小[說说][網网]|小[說说][閱阅][讀读][網网]',
    ),
    RegExp(
      r'本章[還还]未完|本小[說说]首[發发]|免[費费][閱阅][讀读]全文|最新章[節节]請[訪访][問问]|[記记]住[網网]址|[記记]住本站|域名[為为]|手[機机][閱阅][讀读]更方便|最快更新|看最全|請大家搜索',
    ),
    RegExp(r'(?:感[謝谢]|多[謝谢]).{0,24}(?:打[賞赏]|月票|盟主|推[薦荐]票|[訂订][閱阅]|支持)'),
    RegExp(
      r'(?:防[盜盗]章|先更[後后]改|[這这]章[還还]在[碼码]字|稍[後后]替[換换]正文|章[節节][報报][錯错]|加入[書书][籤签]|返回目[錄录]|上一章|下一章|推一本[書书]|新[書书]已[發发]|新[書书]求支持)',
    ),
    RegExp(
      r'^[\(\[（【《].{0,32}(?:廣告|广告|推[薦荐]|求票|首[發发]|更新|無彈窗|无弹窗|免費閱讀|免费阅读|手機閱讀|手机阅读|本章未完).{0,32}[\)\]）】》]$',
    ),
    RegExp(
      r'^-{2,}\s*(?:廣告|广告|本章完|未完待[續续]|推[薦荐]|PS|P\.S\.|作者有[話话][說说]|作者的[話话]).*$',
      caseSensitive: false,
    ),
    RegExp(r'^(?:PS|P\.S\.|作者有[話话][說说]|作者的[話话])\s*[:：]', caseSensitive: false),
    RegExp(r'^={3,}$|^-{4,}$|^\*{4,}$|^~{4,}$|^_{4,}$'),
  ];

  /// Inline site watermarks/URLs wrapped in brackets or standalone URLs that
  /// can be surgically removed without deleting surrounding literary prose.
  static final List<RegExp> _inlineWatermarkPatterns = [
    RegExp(
      r'[\(\[（【]\s*(?:[^\)】\]）]{0,20}(?:https?://|www\.|m\.|\.com|\.net|\.cn|\.org|\.cc|\.la|\.top|\.xyz|筆趣閣|笔趣阁|無彈窗|无弹窗|首發|首发|免費閱讀|免费阅读|手機閱讀|手机阅读|本章未完|請翻頁|请翻页|小說網|小说网|中文網|中文网)[^\)】\]）]{0,36})\s*[\)\]）】]',
      caseSensitive: false,
    ),
    RegExp(
      r'(?:https?://|www\.|m\.)[a-zA-Z0-9\-]+(?:\.[a-zA-Z0-9\-]+)+(?:/[^\s，。！？；：、）】\]\)]*)?',
      caseSensitive: false,
    ),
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

  /// Subtle ad/meta/watermark cues used by [selectSuspiciousParagraphIndices]
  /// to decide which short/medium paragraphs actually warrant AI inspection.
  static final RegExp _suspiciousContentCue = RegExp(
    r'(?:https?|www\.|\.com|\.cn|\.net|\.org|\.cc|\.la|\.top|\.xyz|'
    r'[a-zA-Z]{4,}|\d{6,}|'
    r'廣告|广告|推[廣广]|推[薦荐]|收藏|[訂订][閱阅]|打[賞赏]|月票|[紅红]票|[鮮鲜]花|[銀银]票|'
    r'[書书]友|[讀读]者|作者|老[爺爷]|大佬|[親亲][們们]|'
    r'更新|加更|首[發发]|[網网]站|[網网]址|域名|[書书]架|[書书][籤签]|[書书]屋|[書书][閣阁]|[書书]城|[書书]吧|文[學学]|小[說说]|[閱阅][讀读]|[讀读][書书]|免[費费]|正版|[盜盗]版|防[盜盗]|侵[權权]|[聯联][繫系]|'
    r'公[眾众][號号]|微信|微博|客[戶户]端|下[載载]|[轉转][碼码]|[彈弹]窗|[報报][錯错]|反[饋馈]|[評评][論论][區区]|留言|催更|[請请]假|卡文|[碼码]字|存稿|'
    r'新[書书]|完本|感言|番外|上章|下章|目[錄录]|本章|點[這这]裡|点[这這]里|[點擊击]|[掃扫][碼码]|[優优]惠|[領领]取|福利|[紅红]包|加群|群[號号]|'
    r'APP|VIP|QQ|PS|P\.S\.)',
    caseSensitive: false,
  );

  /// Subtle chapter-boundary cues (first 2 / last 3 paragraphs) that catch
  /// conversational author notes like "今天狀態不好，明天補更，晚安各位！".
  static final RegExp _edgeAuthorNoteCue = RegExp(
    r'(?:各位|大家|明天|今晚|晚安|感[謝谢]|支持|好評|好评|投票|點[贊讚]|点赞|打卡|[書书][單单]|章[節节]|補更|补更|[狀態态]|不好意思|抱歉|通知|公告|活動|活动)',
  );

  static final RegExp _garbleOrSymbolClutter = RegExp(
    r'[\uFFFD★☆◆■●※▲▼→←◇□△▽▪▫]|[*=~_|/\\]{3,}|[<>\[\]]{2,}',
  );

  /// Scans [chapterTexts] across a book to automatically detect recurring
  /// non-dialogue boilerplate / site watermarks / repeated promo footers that
  /// appear verbatim (ignoring numbers & punctuation) across >= 3 chapters.
  ///
  /// Runs 100% locally at 0 AI tokens!
  static Set<String> detectRecurringBoilerplate(List<String> chapterTexts) {
    if (chapterTexts.length < 3) {
      return const <String>{};
    }

    final chapterFreq = <String, int>{};
    for (final raw in chapterTexts) {
      final normalized = raw
          .replaceAll('\r\n', '\n')
          .replaceAll('\r', '\n')
          .replaceAll(_zeroWidthChars, '');
      final lines = normalized
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      final seenInChapter = <String>{};
      for (var i = 0; i < lines.length; i++) {
        final trimmed = lines[i];
        if (trimmed.length > 130) {
          continue;
        }
        final isEdge = i < 5 || i >= lines.length - 5;
        final hasPromoSignal =
            _suspiciousContentCue.hasMatch(trimmed) ||
            _edgeAuthorNoteCue.hasMatch(trimmed);
        if (!isEdge && !hasPromoSignal) {
          continue;
        }
        // Protect genuine story dialogue from ever being flagged as boilerplate
        // unless it explicitly contains a URL/promo signal.
        if (_looksLikeDialogue(trimmed) && !hasPromoSignal) {
          continue;
        }
        final fp = _boilerplateFingerprint(trimmed);
        if (fp.length < 6 || fp.length > 90) {
          continue;
        }
        if (seenInChapter.add(fp)) {
          chapterFreq[fp] = (chapterFreq[fp] ?? 0) + 1;
        }
      }
    }

    const minChapters = 3;
    final recurring = <String>{};
    chapterFreq.forEach((fp, count) {
      if (count >= minChapters) {
        recurring.add(fp);
      }
    });
    return recurring;
  }

  /// Deterministically cleans [rawContent] without altering genuine prose:
  /// decodes stray HTML entities, normalizes fullwidth obfuscated URLs, strips
  /// zero-width watermarks, recurring cross-chapter boilerplate & ad/URL lines,
  /// scrubs inline bracketed site watermarks, removes duplicated chapter
  /// heading at top, and repairs broken mid-sentence line wraps.
  static String cleanDeterministically(
    String rawContent, {
    String? chapterTitle,
    Set<String> recurringBoilerplate = const <String>{},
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

    // Strip extended ad/URL/watermark/solicitation/recurring lines while
    // protecting long literary paragraphs (> 150 chars are never dropped
    // wholesale, only inline-scrubbed).
    final rawParagraphs = text
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    final filteredParagraphs = <String>[];
    for (final para in rawParagraphs) {
      final keptLines = <String>[];
      for (final rawLine in para.split('\n')) {
        var cleanedLine = _normalizeInlineSpacing(rawLine);
        if (cleanedLine.isEmpty) {
          continue;
        }
        if (recurringBoilerplate.isNotEmpty &&
            cleanedLine.length <= 130 &&
            recurringBoilerplate.contains(
              _boilerplateFingerprint(cleanedLine),
            )) {
          continue;
        }
        if (_isWholePromoNoiseLine(cleanedLine)) {
          continue;
        }
        cleanedLine = _scrubInlineWatermarks(cleanedLine);
        cleanedLine = _normalizePunctuationAnomalies(cleanedLine);
        if (cleanedLine.isEmpty ||
            _countSubstantiveChars(cleanedLine) < 2 ||
            _isExtendedAdOrNoiseLine(cleanedLine)) {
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

    final mergedParagraphs = _mergeBrokenParagraphWraps(filteredParagraphs);

    // Remove duplicated chapter title at the very start of body text.
    if (mergedParagraphs.length > 1 &&
        chapterTitle != null &&
        chapterTitle.trim().isNotEmpty) {
      final normalizedTitle = _normalizeForTitleCompare(chapterTitle);
      final normalizedFirst = _normalizeForTitleCompare(mergedParagraphs.first);
      if (normalizedTitle.isNotEmpty && normalizedFirst == normalizedTitle) {
        mergedParagraphs.removeAt(0);
      }
    }

    if (mergedParagraphs.isEmpty) {
      return rawContent.trim();
    }

    return mergedParagraphs.join('\n\n').trim();
  }

  /// Splits normalized text into non-empty trimmed paragraphs.
  static List<String> splitParagraphs(String text) {
    return text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
  }

  /// Selects ONLY the 0-based paragraph indices in [paragraphs] that carry
  /// plausible ad, watermark, author-note, garble, or broken-fragment signals.
  ///
  /// Clean literary prose paragraphs are skipped completely (0 AI tokens!).
  static List<int> selectSuspiciousParagraphIndices(List<String> paragraphs) {
    if (paragraphs.isEmpty) {
      return const <int>[];
    }

    final indices = <int>[];
    final total = paragraphs.length;

    for (var i = 0; i < total; i++) {
      final p = paragraphs[i].trim();
      if (p.isEmpty) {
        continue;
      }

      final hasDirectCue =
          _suspiciousContentCue.hasMatch(p) ||
          _garbleOrSymbolClutter.hasMatch(p);

      // Long clean narrative paragraphs (> 220 chars) without explicit
      // promo/garble signals are never sent to AI.
      if (p.length > maxDeletableParagraphChars) {
        if (hasDirectCue && p.length <= 420) {
          indices.add(i);
        }
        continue;
      }

      if (hasDirectCue) {
        indices.add(i);
        continue;
      }

      // Check chapter boundaries (first 2 and last 3 paragraphs) for subtle
      // conversational author notes or stray non-sentence fragments (never
      // flag normal character dialogue!).
      final isEdge = i < 2 || i >= total - 3;
      if (isEdge &&
          p.length <= 160 &&
          !_looksLikeDialogue(p) &&
          _edgeAuthorNoteCue.hasMatch(p)) {
        indices.add(i);
        continue;
      }

      // Very short non-dialogue line without sentence-ending punctuation
      // (possible stray site label or broken OCR fragment).
      if (p.length <= 28 &&
          !_terminalPunctuation.hasMatch(p) &&
          !_looksLikeDialogue(p) &&
          !_dialogueOrSectionStarter.hasMatch(p)) {
        indices.add(i);
      }
    }

    return indices;
  }

  /// Applies validated diff-only AI patches ([deleteIndices] and
  /// [editedParagraphs]) back to [paragraphs] with strict anti-truncation and
  /// anti-hallucination safety guards.
  static ParagraphPatchOutcome applyParagraphPatches({
    required List<String> paragraphs,
    required Set<int> deleteIndices,
    required Map<int, String> editedParagraphs,
  }) {
    if (paragraphs.isEmpty) {
      return const ParagraphPatchOutcome(
        text: '',
        deletedCount: 0,
        editedCount: 0,
        rejectedCount: 0,
      );
    }

    final totalCore = paragraphs.fold<int>(
      0,
      (sum, p) => sum + _countSubstantiveChars(p),
    );

    // Filter out any unsafe deletion (> 220 chars).
    final candidateDeletes = <int>{
      for (final idx in deleteIndices)
        if (idx >= 0 &&
            idx < paragraphs.length &&
            paragraphs[idx].length <= maxDeletableParagraphChars)
          idx,
    };

    var rejectedCount = deleteIndices.length - candidateDeletes.length;

    // Guard against wiping out a huge chunk of a chapter (> 38% of total text
    // when the chapter has >= 3 paragraphs and >= 25 core chars).
    if (paragraphs.length >= 3 &&
        totalCore >= 25 &&
        candidateDeletes.isNotEmpty) {
      final deletedCore = candidateDeletes.fold<int>(
        0,
        (sum, idx) => sum + _countSubstantiveChars(paragraphs[idx]),
      );
      if (deletedCore / totalCore > 0.38 ||
          candidateDeletes.length >= paragraphs.length) {
        rejectedCount += candidateDeletes.length;
        candidateDeletes.clear();
      }
    } else if (candidateDeletes.length >= paragraphs.length) {
      rejectedCount += candidateDeletes.length;
      candidateDeletes.clear();
    }

    final resultParagraphs = <String>[];
    var deletedCount = 0;
    var editedCount = 0;

    for (var i = 0; i < paragraphs.length; i++) {
      if (candidateDeletes.contains(i)) {
        deletedCount++;
        continue;
      }
      final original = paragraphs[i];
      final proposed = editedParagraphs[i];
      if (proposed != null) {
        final validated = validateAiEditedParagraph(
          original: original,
          edited: proposed,
        );
        if (validated.accepted) {
          if (validated.text != original) {
            editedCount++;
          }
          resultParagraphs.add(validated.text);
        } else {
          rejectedCount++;
          resultParagraphs.add(original);
        }
      } else {
        resultParagraphs.add(original);
      }
    }

    if (resultParagraphs.isEmpty) {
      return ParagraphPatchOutcome(
        text: paragraphs.join('\n\n'),
        deletedCount: 0,
        editedCount: 0,
        rejectedCount: rejectedCount + 1,
      );
    }

    final merged = _mergeBrokenParagraphWraps(resultParagraphs);
    return ParagraphPatchOutcome(
      text: merged.join('\n\n').trim(),
      deletedCount: deletedCount,
      editedCount: editedCount,
      rejectedCount: rejectedCount,
    );
  }

  /// Validates a single AI-edited paragraph (surgical inline ad/garble cleanup)
  /// so the model can never hallucinate extra prose, inject commentary, or
  /// over-truncate legitimate narrative.
  static ChunkValidationResult validateAiEditedParagraph({
    required String original,
    required String edited,
  }) {
    final cleaned = edited
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_zeroWidthChars, '')
        .trim();

    if (cleaned.isEmpty) {
      return ChunkValidationResult(
        accepted: false,
        text: original,
        rejectionReason: 'empty_output',
      );
    }

    final firstLine = cleaned.split('\n').first.trim();
    for (final prefix in _metaCommentaryPrefixes) {
      if (prefix.hasMatch(firstLine) && !prefix.hasMatch(original.trim())) {
        return ChunkValidationResult(
          accepted: false,
          text: original,
          rejectionReason: 'meta_commentary',
        );
      }
    }

    final origCore = _countSubstantiveChars(original);
    final editCore = _countSubstantiveChars(cleaned);
    if (origCore >= 12) {
      // Surgical inline ad removal may drop up to 65% of a short ad-polluted
      // paragraph, but must never expand significantly beyond original length.
      if (editCore > (origCore * 1.12).ceil() + 8) {
        return ChunkValidationResult(
          accepted: false,
          text: original,
          rejectionReason: 'expanded_or_hallucinated',
        );
      }
      if (origCore >= 80 && editCore / origCore < 0.45) {
        return ChunkValidationResult(
          accepted: false,
          text: original,
          rejectionReason: 'over_truncated',
        );
      }
    }

    return ChunkValidationResult(accepted: true, text: cleaned);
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

  /// Repairs obvious mid-sentence breaks separated by blank lines (`\n\n`),
  /// e.g. when a scraper inserted an ad line in the middle of a sentence and
  /// deleting that ad left two fragments separated by `\n\n`.
  static List<String> _mergeBrokenParagraphWraps(List<String> paragraphs) {
    if (paragraphs.length <= 1) {
      return List<String>.from(paragraphs);
    }
    final merged = <String>[paragraphs.first];
    for (var i = 1; i < paragraphs.length; i++) {
      final prev = merged.last;
      final next = paragraphs[i];
      if (_shouldJoinBlankSeparatedParagraphs(prev, next)) {
        final needsSpace =
            _endsWithAsciiWord(prev) && _startsWithAsciiWord(next);
        merged[merged.length - 1] = needsSpace ? '$prev $next' : '$prev$next';
      } else {
        merged.add(next);
      }
    }
    return merged;
  }

  static bool _shouldJoinBlankSeparatedParagraphs(String prev, String next) {
    if (_dialogueOrSectionStarter.hasMatch(next)) {
      return false;
    }
    // Clear mid-clause comma/pause at end of paragraph.
    if (RegExp(r'[，、,]$').hasMatch(prev)) {
      return true;
    }
    // Unclosed Chinese quotation mark in `prev` that closes in `next`.
    if (_hasUnclosedQuote(prev, '「', '」') && next.contains('」')) {
      return true;
    }
    if (_hasUnclosedQuote(prev, '“', '”') && next.contains('”')) {
      return true;
    }
    if (_hasUnclosedQuote(prev, '『', '』') && next.contains('』')) {
      return true;
    }
    return false;
  }

  static bool _hasUnclosedQuote(String s, String open, String close) {
    final opens = open.allMatches(s).length;
    final closes = close.allMatches(s).length;
    return opens > closes;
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

  static bool _looksLikeDialogue(String s) =>
      RegExp(r'^[「『“"]').hasMatch(s.trimLeft());

  /// Splits [text] into bounded chunks along paragraph (`\n\n`) boundaries so
  /// each optional full-text AI request stays well within context/output limits.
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

  /// Matches whole-line promo/solicitation/navigation boilerplate (indices 2+)
  /// before inline URL scrubbing runs, so genuine prose sentences that merely
  /// embed an inline `(www.site.com)` watermark are scrubbed instead of dropped.
  static bool _isWholePromoNoiseLine(String line) {
    if (line.length > 150) {
      return false;
    }
    final normalized = _normalizeFullwidthAscii(line);
    for (var i = 2; i < _extraPromoLinePatterns.length; i++) {
      if (_extraPromoLinePatterns[i].hasMatch(normalized)) {
        return true;
      }
    }
    return false;
  }

  static bool _isExtendedAdOrNoiseLine(String line) {
    if (line.length > 150) {
      return false;
    }
    final normalized = _normalizeFullwidthAscii(line);
    for (final pattern in _extraPromoLinePatterns) {
      if (pattern.hasMatch(normalized)) {
        return true;
      }
    }
    return false;
  }

  static String _scrubInlineWatermarks(String line) {
    var out = _normalizeFullwidthAsciiUrlsOnly(line);
    for (final pattern in _inlineWatermarkPatterns) {
      out = out.replaceAll(pattern, '');
    }
    return out.replaceAll(RegExp(r' {2,}'), ' ').trim();
  }

  static String _normalizePunctuationAnomalies(String line) {
    var out = line;
    // Normalize 3+ consecutive Chinese periods (`。。。`) into standard ellipsis.
    out = out.replaceAll(RegExp(r'。{3,}'), '……');
    // Collapse accidental duplicate commas (`，，` -> `，`).
    out = out.replaceAll(RegExp(r'，{2,}'), '，');
    return out.trim();
  }

  static String _normalizeFullwidthAscii(String input) {
    final buffer = StringBuffer();
    for (final code in input.codeUnits) {
      if (code >= 0xFF01 && code <= 0xFF5E) {
        buffer.writeCharCode(code - 0xFEE0);
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  /// Normalizes fullwidth Latin letters/digits/dots only when they appear as
  /// obfuscated fullwidth domains like `ｗｗｗ．ｂｉｑｕｇｅ．ｃｏｍ`.
  static String _normalizeFullwidthAsciiUrlsOnly(String input) {
    return input.replaceAllMapped(
      RegExp(
        r'[\uFF21-\uFF3A\uFF41-\uFF5A\uFF10-\uFF19\uFF0E\uFF0F\uFF1A]{6,}',
      ),
      (m) => _normalizeFullwidthAscii(m.group(0)!),
    );
  }

  static String _boilerplateFingerprint(String line) {
    return _normalizeFullwidthAscii(line).toLowerCase().replaceAll(
      RegExp(r'[\s\u3000\d\-—_·•「」『』《》【】\[\]()（）:：,，.。!！?？~^*=|/\\]'),
      '',
    );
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

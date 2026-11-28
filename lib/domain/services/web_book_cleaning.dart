/// Pure Dart deterministic web-text noise filter and extractive AI paragraph
/// pruning utilities.
///
/// Architectural invariant: these functions ONLY drop whole boilerplate/ad
/// lines or AI-flagged paragraph indices — they NEVER rewrite or synthesize
/// literary prose.
class WebBookCleaning {
  const WebBookCleaning._();

  /// Maximum fraction of paragraphs an AI ad-filter pass is permitted to drop
  /// from a single chapter, preventing accidental erasure of actual prose.
  static const double maxAiDropFraction = 0.45;

  static final List<RegExp> _exactNoiseLinePatterns = [
    RegExp(
      r'^(?:上一[頁页章回節节]|下一[頁页章回節节]|返回目[錄录]|目[錄录]|書[籤签]|加入書[架架籤签]|投推[薦荐]票|報錯|章[節节]錯誤|舉報|收藏本站|回到頂部|返回首[頁页])$',
    ),
    RegExp(
      r'^(?:prev(?:ious)?\s*(?:page|chapter)?|next\s*(?:page|chapter)?|table of contents|back to top|home|bookmark|share)$',
      caseSensitive: false,
    ),
    RegExp(r'^\[(?:編輯|编辑|維基文庫|维基文库|註|注|\d+)\]$'),
  ];

  static final List<RegExp> _boilerplatePromoPatterns = [
    RegExp(r'(?:請|请)?[記记]住本站域名|永久域名|最新章[節节][無无][彈弹]窗|[無无][廣广]告免[費费][閱阅][讀读]'),
    RegExp(r'本章未完[，,]?\s*(?:請|请)?[點点][擊击]下一[頁页]'),
    RegExp(r'[手]?[機机]用[戶户][請请][訪访][問问]|天才一秒[記记]住|最快更新最新章[節节]'),
    RegExp(r'[請请]收藏本站|喜[歡欢].*[請请]大家收藏'),
    RegExp(r'本作品在全世界都[屬属][於于]公有[領领]域'),
    RegExp(r'此[頁页]面最[後后][編编][輯辑][於于]|取自[「“]https?://'),
    RegExp(r'[維维]基文[庫库][，,]自由的[圖图][書书][館馆]'),
    RegExp(r'姊妹[計计][劃划]|下[載载][為为]\s*EPUB'),
  ];

  /// Deterministically strips unmistakable web navigation chrome and promo/ad
  /// lines while keeping every literary paragraph verbatim.
  static String stripCommonWebNoiseLines(String rawText) {
    final normalized = rawText
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .trim();
    if (normalized.isEmpty) {
      return '';
    }

    final rawParagraphs = normalized
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    final kept = <String>[];
    for (final paragraph in rawParagraphs) {
      final keptLines = <String>[];
      for (final line in paragraph.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) {
          continue;
        }
        if (_isNoiseLine(trimmed)) {
          continue;
        }
        keptLines.add(trimmed);
      }
      if (keptLines.isNotEmpty) {
        kept.add(keptLines.join('\n'));
      }
    }

    if (kept.isEmpty) {
      return normalized;
    }
    return kept.join('\n\n');
  }

  static bool _isNoiseLine(String line) {
    // Never treat long prose paragraphs (> 140 chars) as simple nav/ad lines.
    if (line.length > 140) {
      return false;
    }
    for (final pattern in _exactNoiseLinePatterns) {
      if (pattern.hasMatch(line)) {
        return true;
      }
    }
    for (final pattern in _boilerplatePromoPatterns) {
      if (pattern.hasMatch(line)) {
        return true;
      }
    }
    // Navigation bar chains such as "上一章 | 目錄 | 下一章"
    if (line.length <= 40 &&
        RegExp(
          r'(?:上一[頁页章回]|下一[頁页章回]|目[錄录]).*[|｜/·].*(?:上一[頁页章回]|下一[頁页章回]|目[錄录])',
        ).hasMatch(line)) {
      return true;
    }
    return false;
  }

  /// Splits normalized text into non-empty paragraphs for extractive AI
  /// ad-paragraph inspection.
  static List<String> splitParagraphs(String text) {
    return text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
  }

  /// Applies AI-flagged [dropIndices] purely by removing matching paragraphs
  /// without mutating surviving text.
  ///
  /// Safety guard: refuses to drop more than [maxAiDropFraction] of total
  /// paragraphs (or leave zero paragraphs) so an erratic AI output can never
  /// wipe out genuine chapter text.
  static String applyExtractiveDropIndices(
    List<String> paragraphs,
    Set<int> dropIndices,
  ) {
    if (paragraphs.isEmpty) {
      return '';
    }
    if (dropIndices.isEmpty) {
      return paragraphs.join('\n\n');
    }

    final validDrops = dropIndices
        .where((i) => i >= 0 && i < paragraphs.length)
        .toSet();
    if (validDrops.isEmpty) {
      return paragraphs.join('\n\n');
    }

    final maxAllowedDrops = (paragraphs.length * maxAiDropFraction).floor();
    if (validDrops.length > maxAllowedDrops ||
        validDrops.length >= paragraphs.length) {
      // Too aggressive -> keep original paragraphs intact for safety.
      return paragraphs.join('\n\n');
    }

    final kept = <String>[
      for (var i = 0; i < paragraphs.length; i++)
        if (!validDrops.contains(i)) paragraphs[i],
    ];
    return kept.isEmpty ? paragraphs.join('\n\n') : kept.join('\n\n');
  }
}

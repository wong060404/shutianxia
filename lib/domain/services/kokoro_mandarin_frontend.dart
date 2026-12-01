import 'dart:io';

import 'mandarin_tone_sandhi_engine.dart';

/// Interface for a context-aware Mandarin polyphone disambiguator (implemented
/// by `G2pWOnnxDisambiguator` using bundled `g2pW` INT8 ONNX in production,
/// and mockable in pure-Dart unit tests).
abstract interface class MandarinPolyphoneDisambiguator {
  /// Predicts tone-numbered Mandarin pinyin (e.g. `hang2`, `zhang3`, `chong2`)
  /// keyed by character index in [clause] for polyphonic characters.
  ///
  /// When [candidateIndices] is provided, only those positions need neural
  /// disambiguation (positions already resolved by multi-character lexicon
  /// phrases can be skipped for a 10x-30x speedup on mobile CPUs).
  Map<int, String> disambiguateClause(
    String clause, {
    Set<int>? candidateIndices,
  });

  void dispose();
}

/// Complete Mandarin G2P, neural/rule polyphone disambiguation, tone sandhi,
/// and Kokoro v1.1 (`misaki` `ZH_MAP`) phoneme-token frontend.
///
/// Produces `List<List<String>>` sentence token arrays ready for
/// `sherpa_onnx`'s `OfflineTtsGenerationConfig(tokens: ...)`, bypassing
/// `sherpa-onnx`'s static lexicon-only lookup so context-dependent Mandarin
/// tone sandhi (`一些` -> `yi4 xie1`, `不是` -> `bu2 shi4`, `你好` -> `ni2 hao3`)
/// and polyphone disambiguation work accurately on Kokoro v1.1.
class KokoroMandarinFrontend {
  KokoroMandarinFrontend({
    required this._zhLexicon,
    this._enLexicon = const {},
    this._validTokens = const {},
    this._disambiguator,
  }) {
    var maxLen = 1;
    for (final key in _zhLexicon.keys) {
      if (key.length > maxLen && key.length <= 8) {
        maxLen = key.length;
      }
    }
    _maxZhWordLen = maxLen;
  }

  /// Loads [KokoroMandarinFrontend] from on-disk Kokoro v1.1 model files.
  factory KokoroMandarinFrontend.fromFiles({
    required String lexiconPaths,
    required String tokensPath,
    MandarinPolyphoneDisambiguator? disambiguator,
  }) {
    final zhLexicon = <String, List<String>>{};
    final enLexicon = <String, List<String>>{};
    for (final rawPath in lexiconPaths.split(',')) {
      final path = rawPath.trim();
      if (path.isEmpty) {
        continue;
      }
      final file = File(path);
      if (!file.existsSync()) {
        continue;
      }
      final lowerName = path.toLowerCase();
      final isEn = lowerName.endsWith('lexicon-us-en.txt') ||
          lowerName.endsWith('lexicon-gb-en.txt');
      final target = isEn ? enLexicon : zhLexicon;
      _parseLexiconContent(file.readAsStringSync(), target, lowercaseKey: isEn);
    }

    final validTokens = <String>{};
    final tokensFile = File(tokensPath);
    if (tokensFile.existsSync()) {
      _parseTokensContent(tokensFile.readAsStringSync(), validTokens);
    }

    return KokoroMandarinFrontend(
      zhLexicon: zhLexicon,
      enLexicon: enLexicon,
      validTokens: validTokens,
      disambiguator: disambiguator,
    );
  }

  /// Creates [KokoroMandarinFrontend] from in-memory lexicon/tokens strings
  /// (ideal for deterministic unit tests).
  factory KokoroMandarinFrontend.fromStrings({
    required String zhLexiconContent,
    String enLexiconContent = '',
    String tokensContent = '',
    MandarinPolyphoneDisambiguator? disambiguator,
  }) {
    final zhLexicon = <String, List<String>>{};
    final enLexicon = <String, List<String>>{};
    final validTokens = <String>{};
    _parseLexiconContent(zhLexiconContent, zhLexicon, lowercaseKey: false);
    if (enLexiconContent.isNotEmpty) {
      _parseLexiconContent(enLexiconContent, enLexicon, lowercaseKey: true);
    }
    if (tokensContent.isNotEmpty) {
      _parseTokensContent(tokensContent, validTokens);
    }
    return KokoroMandarinFrontend(
      zhLexicon: zhLexicon,
      enLexicon: enLexicon,
      validTokens: validTokens,
      disambiguator: disambiguator,
    );
  }

  final Map<String, List<String>> _zhLexicon;
  final Map<String, List<String>> _enLexicon;
  final Set<String> _validTokens;
  final MandarinPolyphoneDisambiguator? _disambiguator;
  late final int _maxZhWordLen;

  /// Exact `ZH_MAP` from `hexgrad/misaki` (`misaki/zh_frontend.py`) used by
  /// `kokoro-int8-multi-lang-v1_1`.
  static const Map<String, String> zhInitialMap = {
    'b': 'ㄅ',
    'p': 'ㄆ',
    'm': 'ㄇ',
    'f': 'ㄈ',
    'd': 'ㄉ',
    't': 'ㄊ',
    'n': 'ㄋ',
    'l': 'ㄌ',
    'g': 'ㄍ',
    'k': 'ㄎ',
    'h': 'ㄏ',
    'j': 'ㄐ',
    'q': 'ㄑ',
    'x': 'ㄒ',
    'zh': 'ㄓ',
    'ch': 'ㄔ',
    'sh': 'ㄕ',
    'r': 'ㄖ',
    'z': 'ㄗ',
    'c': 'ㄘ',
    's': 'ㄙ',
  };

  static const Map<String, String> zhFinalMap = {
    'a': 'ㄚ',
    'o': 'ㄛ',
    'e': 'ㄜ',
    'ie': 'ㄝ',
    'ai': 'ㄞ',
    'ei': 'ㄟ',
    'ao': 'ㄠ',
    'ou': 'ㄡ',
    'an': 'ㄢ',
    'en': 'ㄣ',
    'ang': 'ㄤ',
    'eng': 'ㄥ',
    'er': 'ㄦ',
    'i': 'ㄧ',
    'u': 'ㄨ',
    'v': 'ㄩ',
    'ii': 'ㄭ',
    'iii': '十',
    've': '月',
    'ia': '压',
    'ian': '言',
    'iang': '阳',
    'iao': '要',
    'in': '阴',
    'ing': '应',
    'iong': '用',
    'iou': '又',
    'ong': '中',
    'ua': '穵',
    'uai': '外',
    'uan': '万',
    'uang': '王',
    'uei': '为',
    'uen': '文',
    'ueng': '瓮',
    'uo': '我',
    'van': '元',
    'vn': '云',
  };

  static final Map<String, String> _reverseInitialMap = {
    for (final e in zhInitialMap.entries) e.value: e.key,
  };

  static final Map<String, String> _reverseFinalMap = {
    for (final e in zhFinalMap.entries) e.value: e.key,
  };

  static const List<String> _orderedInitials = [
    'zh',
    'ch',
    'sh',
    'b',
    'p',
    'm',
    'f',
    'd',
    't',
    'n',
    'l',
    'g',
    'k',
    'h',
    'j',
    'q',
    'x',
    'r',
    'z',
    'c',
    's',
  ];

  static const Map<String, String> _punctMap = {
    '，': ',',
    '、': '/',
    '：': ',',
    '。': '.',
    '！': '!',
    '？': '?',
    '；': ';',
    '…': ',',
    '—': ',',
    ',': ',',
    '.': '.',
    '!': '!',
    '?': '?',
    ';': ';',
    ':': ':',
  };

  static const Set<String> _sentenceBreakPunct = {'.', '!', '?', ';'};

  /// Converts normalized Mandarin text into per-sentence Kokoro v1.1 token
  /// lists suitable for `OfflineTtsGenerationConfig.tokens`.
  List<List<String>> textToTokens(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const [];
    }

    final sentences = <List<String>>[];
    var currentSentence = <String>[];

    final runes = trimmed.runes.toList(growable: false);
    final n = runes.length;
    var i = 0;

    while (i < n) {
      final cp = runes[i];
      final ch = String.fromCharCode(cp);

      // 1. Contiguous CJK clause -> segment, disambiguate, apply sandhi, map.
      if (_isCjk(cp)) {
        final start = i;
        while (i < n && _isCjk(runes[i])) {
          i++;
        }
        final clause = String.fromCharCodes(runes, start, i);
        final clauseTokens = _processCjkClause(clause);
        currentSentence.addAll(clauseTokens);
        continue;
      }

      // 2. Punctuation -> map to Kokoro punctuation token.
      final mappedPunct = _punctMap[ch];
      if (mappedPunct != null) {
        if (currentSentence.isNotEmpty) {
          _appendValidToken(currentSentence, mappedPunct);
          if (_sentenceBreakPunct.contains(mappedPunct)) {
            sentences.add(currentSentence);
            currentSentence = <String>[];
          }
        }
        i++;
        continue;
      }

      // 3. ASCII English word -> lookup in lexicon-us-en.txt if available.
      if (_isAsciiLetter(cp)) {
        final start = i;
        while (i < n &&
            (_isAsciiLetter(runes[i]) || runes[i] == 0x27 /* ' */)) {
          i++;
        }
        final word = String.fromCharCodes(runes, start, i).toLowerCase();
        final enPhones = _enLexicon[word];
        if (enPhones != null && enPhones.isNotEmpty) {
          if (currentSentence.isNotEmpty && currentSentence.last != ' ') {
            _appendValidToken(currentSentence, ' ');
          }
          for (final tok in enPhones) {
            _appendValidToken(currentSentence, tok);
          }
          _appendValidToken(currentSentence, ' ');
        }
        continue;
      }

      // 4. Arabic digits fallback (read digit-by-digit in Mandarin).
      if (cp >= 0x30 && cp <= 0x39) {
        const digitPinyins = [
          ('ling', 2),
          ('yi', 1),
          ('er', 4),
          ('san', 1),
          ('si', 4),
          ('wu', 3),
          ('liu', 4),
          ('qi', 1),
          ('ba', 1),
          ('jiu', 3),
        ];
        final (base, tone) = digitPinyins[cp - 0x30];
        for (final tok in pinyinToKokoroTokens(base, tone)) {
          _appendValidToken(currentSentence, tok);
        }
        i++;
        continue;
      }

      i++;
    }

    if (currentSentence.isNotEmpty) {
      sentences.add(currentSentence);
    }

    return sentences
        .where((s) => s.any((t) => t != ' ' && !_punctMap.containsValue(t)))
        .toList(growable: false);
  }

  /// Processes a contiguous Chinese clause and returns the resolved
  /// post-sandhi [MandarinSyllable] list (exposed for unit testing).
  List<MandarinSyllable> resolveClauseSyllables(String clause) {
    if (clause.isEmpty) {
      return const [];
    }

    // 1. Greedy longest-match word segmentation using Kokoro's zh lexicon
    //    plus our fallback polyphone phrase dictionary.
    final words = _segmentClause(clause);

    // 2. Neural g2pW disambiguation ONLY for unresolved single-character
    //    positions (skipping characters already resolved by multi-char lexicon
    //    phrases for a 10x-30x mobile CPU speedup).
    final unresolvedSingleCharIndices = <int>{};
    var scanOffset = 0;
    for (final word in words) {
      if (word.length == 1) {
        unresolvedSingleCharIndices.add(scanOffset);
      }
      scanOffset += word.length;
    }
    final neuralPredictions = unresolvedSingleCharIndices.isEmpty
        ? const <int, String>{}
        : (_disambiguator?.disambiguateClause(
                clause,
                candidateIndices: unresolvedSingleCharIndices,
              ) ??
              const <int, String>{});

    // 3. Build initial MandarinSyllable list with word-boundary metadata.
    final rawSyllables = <MandarinSyllable>[];
    var charOffset = 0;
    for (var wIdx = 0; wIdx < words.length; wIdx++) {
      final word = words[wIdx];
      final wordLen = word.length;
      final wordLexPhones = _zhLexicon[word];
      final parsedWordSyllables = wordLexPhones != null
          ? kokoroTokensToSyllables(wordLexPhones)
          : null;
      final wordMatchesLen =
          parsedWordSyllables != null && parsedWordSyllables.length == wordLen;

      for (var k = 0; k < wordLen; k++) {
        final ch = word[k];
        final neuralRaw = neuralPredictions[charOffset];
        if (neuralRaw != null) {
          final parsed = MandarinToneSandhiEngine.splitPinyinAndTone(neuralRaw);
          if (parsed != null) {
            rawSyllables.add(
              MandarinSyllable(
                char: ch,
                pinyinBase: parsed.base,
                tone: parsed.tone,
                wordIndex: wIdx,
                indexInWord: k,
                wordLength: wordLen,
                isFromNeuralDisambiguator: true,
              ),
            );
            charOffset++;
            continue;
          }
        }

        if (wordMatchesLen) {
          final syl = parsedWordSyllables[k];
          rawSyllables.add(
            MandarinSyllable(
              char: ch,
              pinyinBase: syl.base,
              tone: syl.tone,
              wordIndex: wIdx,
              indexInWord: k,
              wordLength: wordLen,
            ),
          );
        } else {
          final singlePhones = _zhLexicon[ch];
          final parsedSingle = singlePhones != null
              ? kokoroTokensToSyllables(singlePhones)
              : null;
          if (parsedSingle != null && parsedSingle.isNotEmpty) {
            rawSyllables.add(
              MandarinSyllable(
                char: ch,
                pinyinBase: parsedSingle.first.base,
                tone: parsedSingle.first.tone,
                wordIndex: wIdx,
                indexInWord: k,
                wordLength: wordLen,
              ),
            );
          } else {
            // Unrecognized character: keep placeholder so alignment stays exact.
            rawSyllables.add(
              MandarinSyllable(
                char: ch,
                pinyinBase: '',
                tone: 5,
                wordIndex: wIdx,
                indexInWord: k,
                wordLength: wordLen,
              ),
            );
          }
        }
        charOffset++;
      }
    }

    // 4. Apply Mandarin context tone sandhi + fallback polyphone rules.
    return MandarinToneSandhiEngine.applyClauseSandhi(rawSyllables);
  }

  List<String> _processCjkClause(String clause) {
    final syllables = resolveClauseSyllables(clause);
    final tokens = <String>[];
    int? prevWordIndex;
    var prevWordLength = 1;
    for (final syl in syllables) {
      if (syl.pinyinBase.isEmpty) {
        continue;
      }
      final mapped = pinyinToKokoroTokens(syl.pinyinBase, syl.tone);
      if (mapped.isEmpty) {
        continue;
      }
      if (prevWordIndex != null &&
          syl.wordIndex != prevWordIndex &&
          (prevWordLength > 1 || syl.wordLength > 1)) {
        _appendValidToken(tokens, '/');
      }
      for (final tok in mapped) {
        _appendValidToken(tokens, tok);
      }
      prevWordIndex = syl.wordIndex;
      prevWordLength = syl.wordLength;
    }
    return tokens;
  }

  List<String> _segmentClause(String clause) {
    final words = <String>[];
    final n = clause.length;
    var i = 0;
    while (i < n) {
      var matchedLen = 1;
      final maxTry = (n - i) < _maxZhWordLen ? (n - i) : _maxZhWordLen;
      for (var len = maxTry; len >= 2; len--) {
        final sub = clause.substring(i, i + len);
        if (_zhLexicon.containsKey(sub) ||
            MandarinToneSandhiEngine.fallbackPolyphonePhrases.containsKey(
              sub,
            )) {
          matchedLen = len;
          break;
        }
      }
      words.add(clause.substring(i, i + matchedLen));
      i += matchedLen;
    }
    return words;
  }

  void _appendValidToken(List<String> out, String token) {
    if (_validTokens.isEmpty || _validTokens.contains(token)) {
      out.add(token);
    }
  }

  /// Converts standard Mandarin pinyin (base + tone `1..5`) into the exact
  /// Kokoro v1.1 (`misaki` `ZH_MAP`) token sequence.
  static List<String> pinyinToKokoroTokens(String pinyinBase, int tone) {
    var py = pinyinBase.trim().toLowerCase().replaceAll('ü', 'v');
    if (py.isEmpty) {
      return const [];
    }
    final safeTone = tone.clamp(1, 5);
    final toneStr = '$safeTone';

    // Handle standalone syllabic nasals (`n`, `ng`, `m`, `hm`, `hng`).
    if (py == 'n' || py == 'ng') {
      return ['ㄣ', toneStr];
    }
    if (py == 'm' || py == 'hm') {
      return ['ㄇ', 'ㄜ', toneStr];
    }

    // Handle standalone `er` / `r`.
    if (py == 'er' || py == 'r') {
      return ['ㄦ', toneStr];
    }

    // Handle zero-initial `y-` and `w-` spellings per Pinyin orthography.
    if (py.startsWith('y')) {
      final rest = py.substring(1);
      final mappedFinal = switch (rest) {
        'i' => 'i',
        'in' => 'in',
        'ing' => 'ing',
        'u' => 'v',
        'ue' => 've',
        'uan' => 'van',
        'un' => 'vn',
        'a' => 'ia',
        'e' => 'ie',
        'ao' => 'iao',
        'ou' => 'iou',
        'an' => 'ian',
        'ang' => 'iang',
        'ong' => 'iong',
        _ => rest,
      };
      final finalTok = zhFinalMap[mappedFinal];
      if (finalTok != null) {
        return [finalTok, toneStr];
      }
    }

    if (py.startsWith('w')) {
      final rest = py.substring(1);
      final mappedFinal = switch (rest) {
        'u' => 'u',
        'a' => 'ua',
        'o' => 'uo',
        'ai' => 'uai',
        'ei' => 'uei',
        'an' => 'uan',
        'en' => 'uen',
        'ang' => 'uang',
        'eng' => 'ueng',
        _ => rest,
      };
      final finalTok = zhFinalMap[mappedFinal];
      if (finalTok != null) {
        return [finalTok, toneStr];
      }
    }

    // Split initial + final.
    String initial = '';
    String finalPart = py;
    for (final cand in _orderedInitials) {
      if (py.startsWith(cand)) {
        initial = cand;
        finalPart = py.substring(cand.length);
        break;
      }
    }

    // Apply misaki/pypinyin phonological normalization rules.
    if (finalPart == 'i') {
      if (initial == 'z' || initial == 'c' || initial == 's') {
        finalPart = 'ii';
      } else if (initial == 'zh' ||
          initial == 'ch' ||
          initial == 'sh' ||
          initial == 'r') {
        finalPart = 'iii';
      }
    } else if (initial == 'j' || initial == 'q' || initial == 'x') {
      finalPart = switch (finalPart) {
        'u' => 'v',
        'ue' => 've',
        'uan' => 'van',
        'un' => 'vn',
        _ => finalPart,
      };
    } else {
      finalPart = switch (finalPart) {
        'iu' => 'iou',
        'ui' => 'uei',
        'un' => 'uen',
        'ue' => 've',
        've' => 've',
        _ => finalPart,
      };
    }

    final finalTok = zhFinalMap[finalPart];
    if (finalTok == null) {
      return const [];
    }
    if (initial.isEmpty) {
      return [finalTok, toneStr];
    }
    final initialTok = zhInitialMap[initial];
    if (initialTok == null) {
      return [finalTok, toneStr];
    }
    return [initialTok, finalTok, toneStr];
  }

  /// Parses Kokoro v1.1 token sequences from `lexicon-zh.txt` back into
  /// `(pinyinBase, tone)` pairs so Kokoro's existing lexicon can serve as the
  /// base pronunciation dictionary without duplicating word tables.
  static List<({String base, int tone})> kokoroTokensToSyllables(
    List<String> tokens,
  ) {
    final result = <({String base, int tone})>[];
    String? pendingInitial;
    String? pendingFinal;

    void flush(int tone) {
      if (pendingFinal == null && pendingInitial == null) {
        return;
      }
      final base = _reconstructPinyinBase(pendingInitial, pendingFinal);
      if (base.isNotEmpty) {
        result.add((base: base, tone: tone));
      }
      pendingInitial = null;
      pendingFinal = null;
    }

    for (final raw in tokens) {
      // Kokoro lexicon tokens may be space-separated or glued symbols.
      for (final rune in raw.runes) {
        final sym = String.fromCharCode(rune);
        if (sym == '/' || sym == ' ' || sym == 'R') {
          continue;
        }
        if (rune >= 0x31 && rune <= 0x35) {
          flush(rune - 0x30);
          continue;
        }
        final init = _reverseInitialMap[sym];
        if (init != null) {
          if (pendingFinal != null) {
            flush(5);
          }
          pendingInitial = init;
          continue;
        }
        final fin = _reverseFinalMap[sym];
        if (fin != null) {
          if (pendingFinal != null) {
            flush(5);
          }
          pendingFinal = fin;
          continue;
        }
      }
    }
    if (pendingFinal != null || pendingInitial != null) {
      flush(5);
    }
    return result;
  }

  static String _reconstructPinyinBase(String? initial, String? fin) {
    if (fin == null) {
      return initial ?? '';
    }
    if (initial == null || initial.isEmpty) {
      return switch (fin) {
        'i' => 'yi',
        'in' => 'yin',
        'ing' => 'ying',
        'ia' => 'ya',
        'ie' => 'ye',
        'iao' => 'yao',
        'iou' => 'you',
        'ian' => 'yan',
        'iang' => 'yang',
        'iong' => 'yong',
        'u' => 'wu',
        'ua' => 'wa',
        'uo' => 'wo',
        'uai' => 'wai',
        'uei' => 'wei',
        'uan' => 'wan',
        'uen' => 'wen',
        'uang' => 'wang',
        'ueng' => 'weng',
        'v' => 'yu',
        've' => 'yue',
        'van' => 'yuan',
        'vn' => 'yun',
        'ii' => 'yi',
        'iii' => 'yi',
        _ => fin,
      };
    }
    final normalizedFin = switch (fin) {
      'ii' || 'iii' => 'i',
      'iou' => 'iu',
      'uei' => 'ui',
      'uen' => 'un',
      'v' when initial == 'j' || initial == 'q' || initial == 'x' => 'u',
      've' when initial == 'j' || initial == 'q' || initial == 'x' => 'ue',
      'van' => 'uan',
      'vn' => 'un',
      _ => fin,
    };
    return '$initial$normalizedFin';
  }

  static void _parseLexiconContent(
    String content,
    Map<String, List<String>> target, {
    required bool lowercaseKey,
  }) {
    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) {
        continue;
      }
      final firstSpace = line.indexOf(' ');
      if (firstSpace <= 0) {
        continue;
      }
      final rawKey = line.substring(0, firstSpace).trim();
      final key = lowercaseKey ? rawKey.toLowerCase() : rawKey;
      final rest = line.substring(firstSpace + 1).trim();
      if (key.isEmpty || rest.isEmpty) {
        continue;
      }
      final tokens = rest
          .split(RegExp(r'\s+'))
          .where((t) => t.isNotEmpty)
          .toList(growable: false);
      if (tokens.isNotEmpty) {
        target.putIfAbsent(key, () => tokens);
      }
    }
  }

  static void _parseTokensContent(String content, Set<String> target) {
    for (final rawLine in content.split('\n')) {
      if (rawLine.isEmpty) {
        continue;
      }
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final parts = trimmed.split(RegExp(r'\s+'));
      if (parts.length == 1) {
        // Space token line: " 16"
        target.add(' ');
      } else if (parts.isNotEmpty) {
        target.add(parts.first);
      }
    }
  }

  static bool _isCjk(int cp) {
    return (cp >= 0x4E00 && cp <= 0x9FFF) ||
        (cp >= 0x3400 && cp <= 0x4DBF) ||
        (cp >= 0xF900 && cp <= 0xFAFF);
  }

  static bool _isAsciiLetter(int cp) {
    return (cp >= 0x41 && cp <= 0x5A) || (cp >= 0x61 && cp <= 0x7A);
  }

  void dispose() {
    _disambiguator?.dispose();
  }
}

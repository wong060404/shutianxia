import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../../domain/services/kokoro_mandarin_frontend.dart';
import 'bundled_g2pw_model_manager.dart';
import 'ort_ffi_bindings.dart';

/// Offline neural Mandarin polyphone disambiguator powered by a bundled `g2pW`
/// INT8 ONNX model running via [OrtFfiApi] inside the Kokoro worker Isolate.
///
/// Matches the official `GitYCC/g2pW` ONNX tensor contract:
/// - Inputs: `input_ids`, `token_type_ids`, `attention_mask`, `phoneme_mask`,
///   `char_ids`, `position_ids`
/// - Output: `probs` (`[batch_size, num_labels]` float32)
class G2pWOnnxDisambiguator implements MandarinPolyphoneDisambiguator {
  G2pWOnnxDisambiguator._({
    required this._session,
    required Map<String, int> vocab,
    required this._labels,
    required this._charToId,
    required this._charToPhonemeIds,
    required this._bopomofoToPinyin,
    required this._s2tDict,
  }) : _vocab = vocab,
       _clsId = vocab['[CLS]'] ?? 101,
       _sepId = vocab['[SEP]'] ?? 102,
       _unkId = vocab['[UNK]'] ?? 100;

  /// Characters whose pronunciation is governed by deterministic phonological
  /// sandhi rules in `MandarinToneSandhiEngine` rather than lexical polyphony.
  static const Set<String> _sandhiGovernedChars = {'一', '不'};

  static const int _maxSeqLen = 64;

  final OrtFfiSession _session;
  final Map<String, int> _vocab;
  final List<String> _labels;
  final Map<String, int> _charToId;
  final Map<String, List<int>> _charToPhonemeIds;
  final Map<String, String> _bopomofoToPinyin;
  final Map<String, String> _s2tDict;
  final int _clsId;
  final int _sepId;
  final int _unkId;

  /// Attempts to open a `g2pW` INT8 ONNX session from [paths].
  /// Returns `null` if ONNX Runtime FFI is unavailable or model files are
  /// invalid, allowing [KokoroMandarinFrontend] to fall back cleanly to
  /// deterministic lexicon + rule disambiguation.
  static G2pWOnnxDisambiguator? tryOpen(
    BundledG2pWModelPaths paths, {
    int numThreads = 2,
  }) {
    final api = OrtFfiApi.tryLoad();
    if (api == null) {
      return null;
    }

    OrtFfiSession? session;
    try {
      final vocab = parseVocab(File(paths.vocabPath).readAsStringSync());
      final poly = parsePolyphonicChars(
        File(paths.polyphonicCharsPath).readAsStringSync(),
      );
      if (vocab.isEmpty || poly.labels.isEmpty || poly.charToId.isEmpty) {
        return null;
      }

      final bopomofoMap = <String, String>{};
      if (paths.bopomofoToPinyinPath != null) {
        final raw = jsonDecode(
          File(paths.bopomofoToPinyinPath!).readAsStringSync(),
        );
        if (raw is Map) {
          for (final entry in raw.entries) {
            bopomofoMap[entry.key.toString()] = entry.value.toString();
          }
        }
      }

      final s2tDict = <String, String>{};
      if (paths.s2tDictPath != null) {
        final content = File(paths.s2tDictPath!).readAsStringSync();
        for (final line in content.split('\n')) {
          final parts = line.trim().split('\t');
          if (parts.length >= 2 &&
              parts[0].isNotEmpty &&
              parts[1].isNotEmpty) {
            s2tDict[parts[0]] = parts[1];
          }
        }
      }

      session = api.createSession(paths.modelPath, numThreads: numThreads);
      return G2pWOnnxDisambiguator._(
        session: session,
        vocab: vocab,
        labels: poly.labels,
        charToId: poly.charToId,
        charToPhonemeIds: poly.charToPhonemeIds,
        bopomofoToPinyin: bopomofoMap,
        s2tDict: s2tDict,
      );
    } catch (_) {
      session?.dispose();
      return null;
    }
  }

  static const int _maxQueriesPerClause = 6;

  @override
  Map<int, String> disambiguateClause(
    String clause, {
    Set<int>? candidateIndices,
  }) {
    if (clause.isEmpty || _session.isDisposed) {
      return const {};
    }
    if (candidateIndices != null && candidateIndices.isEmpty) {
      return const {};
    }

    // Apply optional S2T char-preserving mapping when using Traditional-trained
    // g2pW checkpoints (length is guaranteed 1:1 with `clause`).
    final modelChars = List<String>.generate(clause.length, (i) {
      final ch = clause[i];
      return _s2tDict[ch] ?? ch;
    }, growable: false);

    // Collect polyphonic character positions in this clause (skipping positions
    // already resolved by multi-char lexicon entries and sandhi-governed 一/不).
    final queryIndices = <int>[];
    for (var i = 0; i < modelChars.length; i++) {
      if (candidateIndices != null && !candidateIndices.contains(i)) {
        continue;
      }
      final origChar = clause[i];
      if (_sandhiGovernedChars.contains(origChar)) {
        continue;
      }
      final ch = modelChars[i];
      if (_charToId.containsKey(ch)) {
        queryIndices.add(i);
        if (queryIndices.length >= _maxQueriesPerClause) {
          break;
        }
      }
    }
    if (queryIndices.isEmpty) {
      return const {};
    }

    // Truncate long clauses safely to BERT's window while keeping alignment.
    final effectiveLen = modelChars.length > (_maxSeqLen - 2)
        ? (_maxSeqLen - 2)
        : modelChars.length;
    final activeQueries = queryIndices
        .where((idx) => idx < effectiveLen)
        .toList(growable: false);
    if (activeQueries.isEmpty) {
      return const {};
    }

    final seqLen = effectiveLen + 2; // [CLS] + chars + [SEP]
    final batchSize = activeQueries.length;
    final numLabels = _labels.length;

    final baseTokenIds = Int64List(seqLen);
    baseTokenIds[0] = _clsId;
    for (var i = 0; i < effectiveLen; i++) {
      baseTokenIds[i + 1] = _vocab[modelChars[i]] ?? _unkId;
    }
    baseTokenIds[seqLen - 1] = _sepId;

    final inputIds = Int64List(batchSize * seqLen);
    final tokenTypeIds = Int64List(batchSize * seqLen); // all zeros
    final attentionMask = Int64List(batchSize * seqLen);
    final phonemeMask = Float32List(batchSize * numLabels);
    final charIds = Int64List(batchSize);
    final positionIds = Int64List(batchSize);

    for (var b = 0; b < batchSize; b++) {
      final qIdx = activeQueries[b];
      final ch = modelChars[qIdx];
      final rowOffset = b * seqLen;
      inputIds.setRange(rowOffset, rowOffset + seqLen, baseTokenIds);
      for (var t = 0; t < seqLen; t++) {
        attentionMask[rowOffset + t] = 1;
      }
      charIds[b] = _charToId[ch]!;
      positionIds[b] = qIdx + 1; // +1 for [CLS]

      final maskOffset = b * numLabels;
      final candidateIds = _charToPhonemeIds[ch] ?? const <int>[];
      for (final pid in candidateIds) {
        phonemeMask[maskOffset + pid] = 1.0;
      }
    }

    try {
      final probs = _session.runFloatOutput(
        inputs: [
          OrtInputTensor.int64(
            name: 'input_ids',
            shape: [batchSize, seqLen],
            data: inputIds,
          ),
          OrtInputTensor.int64(
            name: 'token_type_ids',
            shape: [batchSize, seqLen],
            data: tokenTypeIds,
          ),
          OrtInputTensor.int64(
            name: 'attention_mask',
            shape: [batchSize, seqLen],
            data: attentionMask,
          ),
          OrtInputTensor.float32(
            name: 'phoneme_mask',
            shape: [batchSize, numLabels],
            data: phonemeMask,
          ),
          OrtInputTensor.int64(
            name: 'char_ids',
            shape: [batchSize],
            data: charIds,
          ),
          OrtInputTensor.int64(
            name: 'position_ids',
            shape: [batchSize],
            data: positionIds,
          ),
        ],
        outputName: 'probs',
        outputElementCount: batchSize * numLabels,
      );

      final result = <int, String>{};
      for (var b = 0; b < batchSize; b++) {
        final qIdx = activeQueries[b];
        final rowStart = b * numLabels;
        var bestIdx = 0;
        var bestVal = double.negativeInfinity;
        for (var j = 0; j < numLabels; j++) {
          final v = probs[rowStart + j];
          if (v > bestVal) {
            bestVal = v;
            bestIdx = j;
          }
        }
        final rawLabel = _labels[bestIdx];
        final pinyin = convertLabelToPinyin(rawLabel, _bopomofoToPinyin);
        if (pinyin != null && pinyin.isNotEmpty) {
          result[qIdx] = pinyin;
        }
      }
      return result;
    } catch (_) {
      // Never fail TTS synthesis if neural disambiguation encounters a runtime
      // error; fall back cleanly to deterministic lexicon + rules.
      return const {};
    }
  }

  /// Parses a BERT `vocab.txt` into token -> ID mapping.
  @visibleForTesting
  static Map<String, int> parseVocab(String content) {
    final map = <String, int>{};
    var idx = 0;
    for (final rawLine in content.split('\n')) {
      final token = rawLine.replaceAll('\r', '');
      if (token.isEmpty) {
        continue;
      }
      map[token] = idx++;
    }
    return map;
  }

  /// Parses `POLYPHONIC_CHARS.txt` (`<char>\t<label>`) following `g2pW`'s
  /// deterministic alphabetical ordering for `labels` and `chars`.
  @visibleForTesting
  static ({
    List<String> labels,
    Map<String, int> charToId,
    Map<String, List<int>> charToPhonemeIds,
  })
  parsePolyphonicChars(String content) {
    final labelSet = <String>{};
    final charToRawPhonemes = <String, Set<String>>{};

    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        continue;
      }
      final parts = line.split('\t');
      if (parts.length < 2) {
        continue;
      }
      final ch = parts[0].trim();
      final ph = parts[1].trim();
      if (ch.isEmpty || ph.isEmpty) {
        continue;
      }
      labelSet.add(ph);
      charToRawPhonemes.putIfAbsent(ch, () => <String>{}).add(ph);
    }

    final labels = labelSet.toList()..sort();
    final labelToId = <String, int>{
      for (var i = 0; i < labels.length; i++) labels[i]: i,
    };

    final chars = charToRawPhonemes.keys.toList()..sort();
    final charToId = <String, int>{
      for (var i = 0; i < chars.length; i++) chars[i]: i,
    };

    final charToPhonemeIds = <String, List<int>>{};
    for (final ch in chars) {
      final ids = charToRawPhonemes[ch]!
          .map((ph) => labelToId[ph]!)
          .toList(growable: false)
        ..sort();
      charToPhonemeIds[ch] = ids;
    }

    return (
      labels: labels,
      charToId: charToId,
      charToPhonemeIds: charToPhonemeIds,
    );
  }

  /// Converts a `g2pW` predicted label (either Bopomofo like `ㄏㄤ2` or
  /// already-pinyin like `hang2`) into tone-numbered Mandarin pinyin (`hang2`).
  @visibleForTesting
  static String? convertLabelToPinyin(
    String rawLabel,
    Map<String, String> bopomofoToPinyin,
  ) {
    var label = rawLabel.trim();
    if (label.isEmpty) {
      return null;
    }
    // Support `use_char_phoneme` format "<char> <phoneme>" if encountered.
    final spaceIdx = label.indexOf(' ');
    if (spaceIdx > 0) {
      label = label.substring(spaceIdx + 1).trim();
    }
    if (label.isEmpty) {
      return null;
    }
    // Already ASCII pinyin + tone (e.g. `hang2`, `zhang3`, `de5`).
    if (RegExp(r'^[a-zA-Züv]+[1-5]$').hasMatch(label)) {
      return label.toLowerCase().replaceAll('ü', 'v');
    }
    final lastChar = label[label.length - 1];
    if (lastChar.codeUnitAt(0) >= 0x31 && lastChar.codeUnitAt(0) <= 0x35) {
      final baseBopomofo = label.substring(0, label.length - 1);
      final pyBase = bopomofoToPinyin[baseBopomofo];
      if (pyBase != null && pyBase.isNotEmpty) {
        return '${pyBase.toLowerCase().replaceAll('ü', 'v')}$lastChar';
      }
    }
    return null;
  }

  @override
  void dispose() {
    _session.dispose();
  }
}

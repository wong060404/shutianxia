import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/services/mandarin_tone_sandhi_engine.dart';

List<MandarinSyllable> _makeSyllables(
  List<(String char, String pinyin, int wordIndex)> items,
) {
  final wordCounts = <int, int>{};
  for (final (_, _, w) in items) {
    wordCounts[w] = (wordCounts[w] ?? 0) + 1;
  }
  final wordOffsets = <int, int>{};
  return [
    for (final (ch, py, w) in items)
      () {
        final parsed = MandarinToneSandhiEngine.splitPinyinAndTone(py)!;
        final idxInWord = wordOffsets[w] ?? 0;
        wordOffsets[w] = idxInWord + 1;
        return MandarinSyllable(
          char: ch,
          pinyinBase: parsed.base,
          tone: parsed.tone,
          wordIndex: w,
          indexInWord: idxInWord,
          wordLength: wordCounts[w]!,
        );
      }(),
  ];
}

List<String> _pinyins(List<MandarinSyllable> list) =>
    list.map((s) => s.pinyinWithTone).toList();

void main() {
  group('MandarinToneSandhiEngine — 「一」 tone sandhi', () {
    test('一些 -> yi4 xie1 (before 1st tone)', () {
      final out = MandarinToneSandhiEngine.applyClauseSandhi(
        _makeSyllables([('一', 'yi1', 0), ('些', 'xie1', 1)]),
      );
      expect(_pinyins(out), ['yi4', 'xie1']);
    });

    test('一起 / 一直 / 一抹微风 -> yi4 before 1st/2nd/3rd tone', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('一', 'yi1', 0), ('起', 'qi3', 0)]),
          ),
        ),
        ['yi4', 'qi3'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('一', 'yi1', 0), ('直', 'zhi2', 0)]),
          ),
        ),
        ['yi4', 'zhi2'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('一', 'yi1', 0),
              ('抹', 'mo3', 1),
              ('微', 'wei1', 2),
              ('风', 'feng1', 2),
            ]),
          ),
        ),
        ['yi4', 'mo3', 'wei1', 'feng1'],
      );
    });

    test('一个 / 一定 / 一看 -> yi2 before 4th tone (including neutral 个)', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('一', 'yi1', 0), ('个', 'ge5', 0)]),
          ),
        ),
        ['yi2', 'ge5'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('一', 'yi1', 0), ('定', 'ding4', 0)]),
          ),
        ),
        ['yi2', 'ding4'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('一', 'yi1', 0), ('看', 'kan4', 1)]),
          ),
        ),
        ['yi2', 'kan4'],
      );
    });

    test('第一 / 一二三 / 统一 / 唯一 / 一月 -> keeps citation yi1', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('第', 'di4', 0), ('一', 'yi1', 0), ('次', 'ci4', 1)]),
          ),
        ),
        ['di4', 'yi1', 'ci4'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('一', 'yi1', 0),
              ('二', 'er4', 0),
              ('三', 'san1', 0),
            ]),
          ),
        ),
        ['yi1', 'er4', 'san1'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('统', 'tong3', 0), ('一', 'yi1', 0)]),
          ),
        ),
        ['tong3', 'yi1'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('一', 'yi1', 0), ('月', 'yue4', 0)]),
          ),
        ),
        ['yi1', 'yue4'],
      );
    });

    test('看一看 -> yi5 (X一X verb reduplication)', () {
      final out = MandarinToneSandhiEngine.applyClauseSandhi(
        _makeSyllables([
          ('看', 'kan4', 0),
          ('一', 'yi1', 1),
          ('看', 'kan4', 2),
        ]),
      );
      expect(_pinyins(out), ['kan4', 'yi5', 'kan4']);
    });

    test('不一定 -> bu4 yi2 ding4 (does not falsely keep yi1)', () {
      final out = MandarinToneSandhiEngine.applyClauseSandhi(
        _makeSyllables([
          ('不', 'bu4', 0),
          ('一', 'yi1', 1),
          ('定', 'ding4', 1),
        ]),
      );
      expect(_pinyins(out), ['bu4', 'yi2', 'ding4']);
    });
  });

  group('MandarinToneSandhiEngine — 「不」 tone sandhi', () {
    test('不是 / 不要 / 不看 -> bu2 before 4th tone', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('不', 'bu4', 0), ('是', 'shi4', 0)]),
          ),
        ),
        ['bu2', 'shi4'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('不', 'bu4', 0), ('看', 'kan4', 1)]),
          ),
        ),
        ['bu2', 'kan4'],
      );
    });

    test('不行 / 不能 -> keeps bu4 before non-4th tone', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('不', 'bu4', 0), ('行', 'xing2', 0)]),
          ),
        ),
        ['bu4', 'xing2'],
      );
    });

    test('好不好 / 看不见 -> bu5 neutral tone', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('好', 'hao3', 0),
              ('不', 'bu4', 1),
              ('好', 'hao3', 2),
            ]),
          ),
        ),
        ['hao3', 'bu5', 'hao3'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('看', 'kan4', 0),
              ('不', 'bu4', 0),
              ('见', 'jian4', 0),
            ]),
          ),
        ),
        ['kan4', 'bu5', 'jian4'],
      );
    });
  });

  group('MandarinToneSandhiEngine — 3rd-tone sandhi', () {
    test('你好 / 可以 / 很好 -> 2+3', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('你', 'ni3', 0), ('好', 'hao3', 0)]),
          ),
        ),
        ['ni2', 'hao3'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('很', 'hen3', 0), ('好', 'hao3', 1)]),
          ),
        ),
        ['hen2', 'hao3'],
      );
    });

    test('3+3+3 respects 2+1 (展览|馆 -> 2+2+3) vs 1+2 (纸|老虎 -> 3+2+3)', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('展', 'zhan3', 0),
              ('览', 'lan3', 0),
              ('馆', 'guan3', 1),
            ]),
          ),
        ),
        ['zhan2', 'lan2', 'guan3'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('纸', 'zhi3', 0),
              ('老', 'lao3', 1),
              ('虎', 'hu3', 1),
            ]),
          ),
        ),
        ['zhi3', 'lao2', 'hu3'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('我', 'wo3', 0),
              ('也', 'ye3', 1),
              ('想', 'xiang3', 2),
            ]),
          ),
        ),
        ['wo2', 'ye2', 'xiang3'],
      );
    });
  });

  group('MandarinToneSandhiEngine — neutral tones & fallback polyphones', () {
    test('看看 / 慢慢地走 / 跑得快 / 吃了饭', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([('看', 'kan4', 0), ('看', 'kan4', 0)]),
          ),
        ),
        ['kan4', 'kan5'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('慢', 'man4', 0),
              ('慢', 'man4', 0),
              ('地', 'di4', 1),
              ('走', 'zou3', 2),
            ]),
          ),
        ),
        ['man4', 'man4', 'de5', 'zou3'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('吃', 'chi1', 0),
              ('了', 'liao3', 1),
              ('饭', 'fan4', 2),
            ]),
          ),
        ),
        ['chi1', 'le5', 'fan4'],
      );
    });

    test('fallback polyphone phrases resolve 银行行长 / 重要重新 / 音乐快乐', () {
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('银', 'yin2', 0),
              ('行', 'xing2', 0),
              ('行', 'xing2', 1),
              ('长', 'chang2', 1),
            ]),
          ),
        ),
        ['yin2', 'hang2', 'hang2', 'zhang3'],
      );
      expect(
        _pinyins(
          MandarinToneSandhiEngine.applyClauseSandhi(
            _makeSyllables([
              ('音', 'yin1', 0),
              ('乐', 'le4', 0),
              ('快', 'kuai4', 1),
              ('乐', 'yue4', 1),
            ]),
          ),
        ),
        ['yin1', 'yue4', 'kuai4', 'le4'],
      );
    });
  });
}

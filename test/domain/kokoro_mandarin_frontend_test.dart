import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/data/audio/g2pw_onnx_disambiguator.dart';
import 'package:shutianxia/domain/services/kokoro_mandarin_frontend.dart';

class _FakeDisambiguator implements MandarinPolyphoneDisambiguator {
  _FakeDisambiguator(this.overrides);

  final Map<int, String> overrides;
  bool disposed = false;

  @override
  Map<int, String> disambiguateClause(
    String clause, {
    Set<int>? candidateIndices,
  }) => overrides;

  @override
  void dispose() {
    disposed = true;
  }
}

void main() {
  const sampleZhLexicon = '''
一 ㄧ 1
些 ㄒ ㄝ 1
个 ㄍ ㄜ 4
不 ㄅ ㄨ 4
是 ㄕ 十 4
你 ㄋ ㄧ 3
好 ㄏ ㄠ 3
银 阴 2
行 ㄒ 应 2
长 ㄔ ㄤ 2
看 ㄎ ㄢ 4
书 ㄕ ㄨ 1
''';

  const sampleEnLexicon = '''
ai eɪ aɪ
''';

  group('KokoroMandarinFrontend', () {
    test('maps standard pinyin accurately to Kokoro v1.1 ZH_MAP tokens', () {
      expect(KokoroMandarinFrontend.pinyinToKokoroTokens('yi', 4), ['ㄧ', '4']);
      expect(KokoroMandarinFrontend.pinyinToKokoroTokens('xie', 1), [
        'ㄒ',
        'ㄝ',
        '1',
      ]);
      expect(KokoroMandarinFrontend.pinyinToKokoroTokens('shi', 4), [
        'ㄕ',
        '十',
        '4',
      ]);
      expect(KokoroMandarinFrontend.pinyinToKokoroTokens('zi', 4), [
        'ㄗ',
        'ㄭ',
        '4',
      ]);
      expect(KokoroMandarinFrontend.pinyinToKokoroTokens('juan', 3), [
        'ㄐ',
        '元',
        '3',
      ]);
      expect(KokoroMandarinFrontend.pinyinToKokoroTokens('lv', 4), [
        'ㄌ',
        'ㄩ',
        '4',
      ]);
      expect(KokoroMandarinFrontend.pinyinToKokoroTokens('liu', 2), [
        'ㄌ',
        '又',
        '2',
      ]);
      expect(KokoroMandarinFrontend.pinyinToKokoroTokens('yin', 2), [
        '阴',
        '2',
      ]);
    });

    test('fixes 一些 to yi4 xie1 even when Kokoro lexicon only has single-char 一=yi1', () {
      final frontend = KokoroMandarinFrontend.fromStrings(
        zhLexiconContent: sampleZhLexicon,
      );

      final sentences = frontend.textToTokens('一些书，不是一个。你好！');
      expect(sentences.length, 2);

      // Sentence 1: 一些书，不是一个。
      // 一(yi4) 些(xie1) 书(shu1) , 不(bu2) 是(shi4) 一(yi2) 个(ge4) .
      expect(sentences[0], [
        'ㄧ',
        '4',
        'ㄒ',
        'ㄝ',
        '1',
        'ㄕ',
        'ㄨ',
        '1',
        ',',
        'ㄅ',
        'ㄨ',
        '2',
        'ㄕ',
        '十',
        '4',
        'ㄧ',
        '2',
        'ㄍ',
        'ㄜ',
        '4',
        '.',
      ]);

      // Sentence 2: 你好！ -> ni2 hao3 !
      expect(sentences[1], ['ㄋ', 'ㄧ', '2', 'ㄏ', 'ㄠ', '3', '!']);
    });

    test('emits / between multi-char words without splitting inside words or 一些', () {
      const multiWordLexicon = '''
一 ㄧ 1
些 ㄒ ㄝ 1
银 阴 2
行 ㄒ 应 2
银行 阴 2 ㄏ ㄤ 2
行长 ㄏ ㄤ 2 ㄓ ㄤ 3
''';
      final frontend = KokoroMandarinFrontend.fromStrings(
        zhLexiconContent: multiWordLexicon,
      );
      final tokens = frontend.textToTokens('一些银行行长').first;
      // 一些 (no / inside) / 银行 (no / inside) / 行长 (no / inside)
      expect(tokens, [
        'ㄧ',
        '4',
        'ㄒ',
        'ㄝ',
        '1',
        '/',
        '阴',
        '2',
        'ㄏ',
        'ㄤ',
        '2',
        '/',
        'ㄏ',
        'ㄤ',
        '2',
        'ㄓ',
        'ㄤ',
        '3',
      ]);
    });

    test('applies neural g2pW disambiguator predictions before tone sandhi', () {
      final fake = _FakeDisambiguator({
        1: 'hang2', // 行 in 银行行长
        2: 'hang2', // 行 in 银行行长
        3: 'zhang3', // 长 in 银行行长
      });
      final frontend = KokoroMandarinFrontend.fromStrings(
        zhLexiconContent: sampleZhLexicon,
        disambiguator: fake,
      );

      final syllables = frontend.resolveClauseSyllables('银行行长');
      expect(
        syllables.map((s) => s.pinyinWithTone).toList(),
        ['yin2', 'hang2', 'hang2', 'zhang3'],
      );

      frontend.dispose();
      expect(fake.disposed, isTrue);
    });

    test('supports mixed Chinese + English via lexicon-us-en.txt', () {
      final frontend = KokoroMandarinFrontend.fromStrings(
        zhLexiconContent: sampleZhLexicon,
        enLexiconContent: sampleEnLexicon,
      );
      final sentences = frontend.textToTokens('看AI书');
      expect(sentences.length, 1);
      expect(sentences.first, [
        'ㄎ',
        'ㄢ',
        '4',
        ' ',
        'eɪ',
        'aɪ',
        ' ',
        'ㄕ',
        'ㄨ',
        '1',
      ]);
    });

    test('G2pWOnnxDisambiguator parses vocab, POLYPHONIC_CHARS, and Bopomofo labels', () {
      final vocab = G2pWOnnxDisambiguator.parseVocab(
        '[PAD]\n[UNK]\n[CLS]\n[SEP]\n银\n行\n',
      );
      expect(vocab['[CLS]'], 2);
      expect(vocab['行'], 5);

      final poly = G2pWOnnxDisambiguator.parsePolyphonicChars(
        '行\tㄏㄤ2\n行\tㄒㄧㄥ2\n长\tㄔㄤ2\n长\tㄓㄤ3\n',
      );
      expect(poly.labels.length, 4);
      expect(poly.charToId.keys.toSet(), {'行', '长'});
      expect(poly.charToPhonemeIds['行']!.length, 2);

      expect(
        G2pWOnnxDisambiguator.convertLabelToPinyin('ㄏㄤ2', {'ㄏㄤ': 'hang'}),
        'hang2',
      );
      expect(
        G2pWOnnxDisambiguator.convertLabelToPinyin('zhang3', const {}),
        'zhang3',
      );
      expect(
        G2pWOnnxDisambiguator.convertLabelToPinyin('长 zhang3', const {}),
        'zhang3',
      );
    });
  });
}

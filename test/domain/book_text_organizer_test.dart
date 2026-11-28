import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/services/book_text_organizer.dart';

void main() {
  group('BookTextOrganizer', () {
    test('strips ads, URLs, watermarks, begging lines, and HTML entities', () {
      const raw = '''
第一章 紅塵初見
天才一秒記住本站地址：www.biquge.com 無彈窗免費閱讀！
少年站在長安城門外&nbsp;，&ldquo;風起雲湧&rdquo;。
求月票！求推薦票！求收藏！加書友群 123456789
本章未完，請點擊下一頁繼續閱讀
他緩緩拔出長劍\u200B，目光如炬。
''';

      final cleaned = BookTextOrganizer.cleanDeterministically(
        raw,
        chapterTitle: '第一章 紅塵初見',
      );

      expect(cleaned, isNot(contains('天才一秒記住')));
      expect(cleaned, isNot(contains('www.biquge.com')));
      expect(cleaned, isNot(contains('求月票')));
      expect(cleaned, isNot(contains('本章未完')));
      expect(cleaned, isNot(contains('&nbsp;')));
      expect(cleaned, isNot(contains('\u200B')));
      // Duplicate heading at line 1 removed while prose survives verbatim.
      expect(cleaned.startsWith('第一章 紅塵初見'), isFalse);
      expect(cleaned, contains('少年站在長安城門外 ，“風起雲湧”。'));
      expect(cleaned, contains('他緩緩拔出長劍，目光如炬。'));
    });

    test(
      'repairs broken mid-sentence line wraps while preserving dialogue',
      () {
        const raw =
            '清風拂過古寺屋簷，庭院裡的銀杏葉隨風飄落，\n'
            '在青石板上鋪成一片金黃。\n'
            '「你終於來了。」老僧低聲道。\n'
            '「師父久等了。」弟子合十行禮。';

        final repaired = BookTextOrganizer.repairBrokenLineBreaks(raw);

        expect(repaired, contains('清風拂過古寺屋簷，庭院裡的銀杏葉隨風飄落，在青石板上鋪成一片金黃。'));
        expect(repaired, contains('「你終於來了。」老僧低聲道。\n\n「師父久等了。」弟子合十行禮。'));
      },
    );

    test('splits long chapters into paragraph-bounded chunks', () {
      final para = '這是一段用來測試分段與切片機制的中文長段落。' * 40;
      final chapter = List.filled(6, para).join('\n\n');

      final chunks = BookTextOrganizer.splitIntoChunks(
        chapter,
        maxChunkChars: 2000,
      );

      expect(chunks.length, greaterThanOrEqualTo(3));
      for (final chunk in chunks) {
        expect(chunk.length, lessThanOrEqualTo(2000));
      }
      expect(chunks.join('\n\n'), chapter);
    });

    test(
      'fidelity guard accepts valid clean output and rejects bad outputs',
      () {
        const input =
            '夜色漸深，長安街頭燈火稀疏。\n\n'
            '他推開木門，聽見屋內傳來輕微的翻書聲，心中頓時安穩了幾分。\n\n'
            '桌上的茶已經涼了，但字跡依然清晰可辨。';

        // Valid clean output (minor punctuation/ad cleanup).
        final ok = BookTextOrganizer.validateAiCleanedChunk(
          deterministicInput: input,
          aiOutput: input,
        );
        expect(ok.accepted, isTrue);

        // Meta-commentary prefix rejected.
        final meta = BookTextOrganizer.validateAiCleanedChunk(
          deterministicInput: input,
          aiOutput: '以下是整理後的正文內容：\n\n$input',
        );
        expect(meta.accepted, isFalse);
        expect(meta.rejectionReason, 'meta_commentary');
        expect(meta.text, input);

        // Over-truncated summary rejected.
        final truncated = BookTextOrganizer.validateAiCleanedChunk(
          deterministicInput: input,
          aiOutput: '夜色漸深，他推開木門。',
        );
        expect(truncated.accepted, isFalse);
        expect(truncated.rejectionReason, 'over_truncated');
        expect(truncated.text, input);

        // Hallucinated expansion rejected.
        final expanded = BookTextOrganizer.validateAiCleanedChunk(
          deterministicInput: input,
          aiOutput: '$input\n\n忽然窗外飛來一條巨龍，整個長安城頓時震動不已，百姓紛紛走出家門仰望天空。',
        );
        expect(expanded.accepted, isFalse);
        expect(expanded.rejectionReason, 'expanded_or_hallucinated');
        expect(expanded.text, input);
      },
    );
  });

  group('Chapter originalContent backup & restore', () {
    test(
      'preserves originalContent across multiple cleanings & JSON round-trip',
      () {
        const ch = Chapter(id: 'ch_1', title: '第一章', content: '原文\n廣告行');
        expect(ch.hasOrganizedContent, isFalse);

        final once = ch.withOrganizedContent('原文');
        expect(once.hasOrganizedContent, isTrue);
        expect(once.originalContent, '原文\n廣告行');
        expect(once.content, '原文');

        // Second organization must keep the very first originalContent.
        final twice = once.withOrganizedContent('原文。');
        expect(twice.originalContent, '原文\n廣告行');
        expect(twice.content, '原文。');

        // Title override preserves originalContent.
        final renamed = twice.withAiTitle('第一章 序幕');
        expect(renamed.originalContent, '原文\n廣告行');

        // JSON round-trip.
        final decoded = Chapter.fromJson(renamed.toJson());
        expect(decoded.originalContent, '原文\n廣告行');
        expect(decoded.content, '原文。');
        expect(decoded.hasOrganizedContent, isTrue);

        // Restore returns verbatim original.
        final restored = decoded.restoreOriginalContent();
        expect(restored.hasOrganizedContent, isFalse);
        expect(restored.originalContent, isNull);
        expect(restored.content, '原文\n廣告行');

        // Old JSON without originalContent still loads cleanly.
        final legacy = Chapter.fromJson(const {
          'id': 'ch_2',
          'title': '第二章',
          'content': '舊資料正文',
        });
        expect(legacy.originalContent, isNull);
        expect(legacy.hasOrganizedContent, isFalse);
      },
    );
  });
}

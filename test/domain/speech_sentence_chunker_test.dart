import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/audio_models.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/services/rule_dialogue_analyzer.dart';
import 'package:shutianxia/domain/services/speech_sentence_chunker.dart';

void main() {
  group('SpeechSentenceChunker', () {
    test(
      'preserves exact char offsets across multi-role narration and dialogue',
      () async {
        const content = '夜色低垂。\n「你是誰？」林墨問道。「我是路過之人。」老者緩緩點頭，轉身走入風雪之中。';
        const chapter = Chapter(id: 'ch1', title: '第一章', content: content);
        const analyzer = RuleDialogueAnalyzer();
        final script = await analyzer.analyze(
          chapter: chapter,
          cast: AudiobookCast.defaultCast(),
        );

        final segments = SpeechSentenceChunker.buildSegments(
          chapter: chapter,
          script: script,
        );

        expect(segments.length, greaterThanOrEqualTo(4));
        for (var i = 0; i < segments.length; i++) {
          final seg = segments[i];
          expect(
            content.substring(seg.startCharOffset, seg.endCharOffset).trim(),
            seg.text,
          );
          if (i > 0) {
            expect(
              seg.startCharOffset,
              greaterThanOrEqualTo(segments[i - 1].endCharOffset),
            );
          }
        }
        expect(segments.any((s) => s.isDialogue), isTrue);
        expect(segments.any((s) => !s.isDialogue), isTrue);
      },
    );

    test(
      'splits overly long narration at commas within maxSegmentChars cap',
      () {
        final longLine = List.filled(12, '風起青萍之末，長安城外古道綿延千里，馬蹄聲碎').join('，');
        final chapter = Chapter(
          id: 'ch_long',
          title: '長段章節',
          content: longLine,
        );
        final script = ChapterAudioScript(
          chapterId: chapter.id,
          spans: [
            DialogueSpan(
              startCharOffset: 0,
              endCharOffset: longLine.length,
              speakerRoleId: 'narrator',
              isDialogue: false,
            ),
          ],
        );

        final segments = SpeechSentenceChunker.buildSegments(
          chapter: chapter,
          script: script,
          maxSegmentChars: 90,
        );

        expect(segments.length, greaterThan(2));
        for (final seg in segments) {
          expect(seg.text.length, lessThanOrEqualTo(90));
          expect(
            longLine.substring(seg.startCharOffset, seg.endCharOffset).trim(),
            seg.text,
          );
        }
      },
    );

    test('singleVoiceOnly forces every segment onto narratorRoleId', () async {
      const content = '林墨說：「劍來！」天地變色。';
      const chapter = Chapter(id: 'ch_sv', title: '單人旁白', content: content);
      const analyzer = RuleDialogueAnalyzer();
      final script = await analyzer.analyze(
        chapter: chapter,
        cast: AudiobookCast.defaultCast(),
      );

      final segments = SpeechSentenceChunker.buildSegments(
        chapter: chapter,
        script: script,
        singleVoiceOnly: true,
        narratorRoleId: 'narrator_custom',
      );

      expect(segments, isNotEmpty);
      expect(
        segments.every(
          (s) => s.speakerRoleId == 'narrator_custom' && !s.isDialogue,
        ),
        isTrue,
      );
    });

    test('segmentIndexForOffset locates exact or nearest upcoming segment', () {
      const segments = [
        SpeechSegment(
          segmentIndex: 0,
          startCharOffset: 0,
          endCharOffset: 10,
          text: '第一句測試。',
          speakerRoleId: 'narrator',
          isDialogue: false,
        ),
        SpeechSegment(
          segmentIndex: 1,
          startCharOffset: 15,
          endCharOffset: 30,
          text: '第二句測試。',
          speakerRoleId: 'dialogue_default',
          isDialogue: true,
        ),
      ];

      expect(SpeechSentenceChunker.segmentIndexForOffset(segments, 0), 0);
      expect(SpeechSentenceChunker.segmentIndexForOffset(segments, 5), 0);
      expect(SpeechSentenceChunker.segmentIndexForOffset(segments, 12), 1);
      expect(SpeechSentenceChunker.segmentIndexForOffset(segments, 25), 1);
      expect(SpeechSentenceChunker.segmentIndexForOffset(segments, 99), 1);
      expect(SpeechSentenceChunker.segmentIndexForOffset(const [], 5), -1);
    });

    test('batches tiny consecutive same-paragraph sentences into fluent chunks while respecting newlines', () async {
      const content = '天色已晚。風聲漸緊。他停下腳步。\n遠處傳來一聲長嘯。';
      const chapter = Chapter(id: 'ch_merge', title: '連貫測試', content: content);
      const analyzer = RuleDialogueAnalyzer();
      final script = await analyzer.analyze(
        chapter: chapter,
        cast: AudiobookCast.defaultCast(),
      );

      final segments = SpeechSentenceChunker.buildSegments(
        chapter: chapter,
        script: script,
      );

      expect(segments, hasLength(2));
      expect(segments[0].text, '天色已晚。風聲漸緊。他停下腳步。');
      expect(segments[1].text, '遠處傳來一聲長嘯。');
      expect(segments[0].endsParagraph, isTrue);
      expect(segments[1].endsParagraph, isTrue);
    });

    test('never merges contrasting dialogue emotions and preserves ellipsis/title metadata', () async {
      const content = '第一章 風雨欲來\n「住手！你真的要這樣做嗎？我以為……」';
      const chapter = Chapter(
        id: 'ch_emo',
        title: '第一章 風雨欲來',
        content: content,
      );
      const analyzer = RuleDialogueAnalyzer();
      final script = await analyzer.analyze(
        chapter: chapter,
        cast: AudiobookCast.defaultCast(),
      );

      final segments = SpeechSentenceChunker.buildSegments(
        chapter: chapter,
        script: script,
      );

      expect(segments.first.isChapterTitle, isTrue);
      expect(segments.first.endsParagraph, isTrue);

      final dialogueSegs = segments.where((s) => s.isDialogue).toList();
      expect(dialogueSegs.length, greaterThanOrEqualTo(3));
      expect(dialogueSegs[0].text, contains('住手！'));
      expect(dialogueSegs[0].emotion, SpeechEmotion.excited);
      expect(dialogueSegs[1].text, contains('這樣做嗎？'));
      expect(dialogueSegs[1].emotion, SpeechEmotion.question);
      expect(dialogueSegs[2].text, contains('……'));
      expect(dialogueSegs[2].emotion, SpeechEmotion.tense);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/audio_models.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/services/emotion_cue_analyzer.dart';
import 'package:shutianxia/domain/services/rule_dialogue_analyzer.dart';

void main() {
  group('EmotionCueAnalyzer', () {
    test('detects 40+ Traditional and Simplified literary speech-verb and punctuation cues', () {
      const cases =
          <({String pre, String quote, String post, SpeechEmotion expected})>[
            // Angry (Traditional & Simplified)
            (
              pre: '他怒喝：',
              quote: '「給我滾出去！」',
              post: '',
              expected: SpeechEmotion.angry,
            ),
            (
              pre: '将军怒道：',
              quote: '“尔敢造反！”',
              post: '',
              expected: SpeechEmotion.angry,
            ),
            (
              pre: '',
              quote: '「混帳東西！」',
              post: '他拍案大怒。',
              expected: SpeechEmotion.angry,
            ),
            (
              pre: '長老厲聲道：',
              quote: '「放肆！」',
              post: '',
              expected: SpeechEmotion.angry,
            ),
            (
              pre: '他厉声喝道：',
              quote: '“住手！”',
              post: '',
              expected: SpeechEmotion.angry,
            ),
            (
              pre: '少年咬牙道：',
              quote: '「此仇必報。」',
              post: '',
              expected: SpeechEmotion.angry,
            ),
            (
              pre: '',
              quote: '「你找死！」',
              post: '黑衣人暴喝一聲。',
              expected: SpeechEmotion.angry,
            ),
            (
              pre: '他吼道：',
              quote: '「快退下！」',
              post: '',
              expected: SpeechEmotion.angry,
            ),
            (
              pre: '族长怒斥：',
              quote: '“胡说八道！”',
              post: '',
              expected: SpeechEmotion.angry,
            ),
            (
              pre: '她憤然說：',
              quote: '「絕不原諒。」',
              post: '',
              expected: SpeechEmotion.angry,
            ),

            // Cold (Traditional & Simplified)
            (
              pre: '他冷笑道：',
              quote: '「就憑你？」',
              post: '',
              expected: SpeechEmotion.cold,
            ),
            (
              pre: '师尊冷冷道：',
              quote: '“不必多言。”',
              post: '',
              expected: SpeechEmotion.cold,
            ),
            (
              pre: '少女淡淡道：',
              quote: '「隨你便吧。」',
              post: '',
              expected: SpeechEmotion.cold,
            ),
            (
              pre: '他漠然說道：',
              quote: '「與我無關。」',
              post: '',
              expected: SpeechEmotion.cold,
            ),
            (
              pre: '',
              quote: '「哼，可笑。」',
              post: '他不屑地冷哼一聲。',
              expected: SpeechEmotion.cold,
            ),
            (
              pre: '黑影寒声道：',
              quote: '“死人无需知道。”',
              post: '',
              expected: SpeechEmotion.cold,
            ),
            (
              pre: '他嗤笑道：',
              quote: '「天真。」',
              post: '',
              expected: SpeechEmotion.cold,
            ),

            // Whisper (Traditional & Simplified)
            (
              pre: '她輕聲問：',
              quote: '「你還在嗎？」',
              post: '',
              expected: SpeechEmotion.whisper,
            ),
            (
              pre: '他低声说道：',
              quote: '“别出声。”',
              post: '',
              expected: SpeechEmotion.whisper,
            ),
            (
              pre: '少年悄聲道：',
              quote: '「前面有人。」',
              post: '',
              expected: SpeechEmotion.whisper,
            ),
            (
              pre: '',
              quote: '「小心點。」',
              post: '她在他耳邊耳語。',
              expected: SpeechEmotion.whisper,
            ),
            (
              pre: '老者喃喃道：',
              quote: '「終於來了。」',
              post: '',
              expected: SpeechEmotion.whisper,
            ),
            (
              pre: '她压低声音：',
              quote: '“计划有变。”',
              post: '',
              expected: SpeechEmotion.whisper,
            ),
            (
              pre: '他小声道：',
              quote: '“快跟我走。”',
              post: '',
              expected: SpeechEmotion.whisper,
            ),

            // Sad (Traditional & Simplified)
            (
              pre: '她哽咽道：',
              quote: '「對不起……」',
              post: '',
              expected: SpeechEmotion.sad,
            ),
            (
              pre: '老人嘆息道：',
              quote: '「時不我予啊。」',
              post: '',
              expected: SpeechEmotion.sad,
            ),
            (
              pre: '少女泣道：',
              quote: '「不要離開我。」',
              post: '',
              expected: SpeechEmotion.sad,
            ),
            (
              pre: '',
              quote: '「罷了，罷了。」',
              post: '他長嘆一聲。',
              expected: SpeechEmotion.sad,
            ),
            (
              pre: '母亲含泪道：',
              quote: '“一定要活着回来。”',
              post: '',
              expected: SpeechEmotion.sad,
            ),
            (
              pre: '他沙哑着说：',
              quote: '“都已经结束了。”',
              post: '',
              expected: SpeechEmotion.sad,
            ),
            (
              pre: '她黯然道：',
              quote: '「原來如此。」',
              post: '',
              expected: SpeechEmotion.sad,
            ),

            // Laugh (Traditional & Simplified)
            (
              pre: '他笑道：',
              quote: '「這有何難？」',
              post: '',
              expected: SpeechEmotion.laugh,
            ),
            (
              pre: '少女笑嘻嘻道：',
              quote: '「師兄你看！」',
              post: '',
              expected: SpeechEmotion.laugh,
            ),
            (
              pre: '掌柜大笑道：',
              quote: '“欢迎光临！”',
              post: '',
              expected: SpeechEmotion.laugh,
            ),
            (
              pre: '她輕笑一聲：',
              quote: '「真拿你沒辦法。」',
              post: '',
              expected: SpeechEmotion.laugh,
            ),
            (
              pre: '',
              quote: '「哈哈哈，痛快！」',
              post: '他舉杯暢飲。',
              expected: SpeechEmotion.laugh,
            ),
            (
              pre: '她微笑说道：',
              quote: '“请坐吧。”',
              post: '',
              expected: SpeechEmotion.laugh,
            ),

            // Surprised (Traditional & Simplified)
            (
              pre: '她驚呼道：',
              quote: '「竟然是你！」',
              post: '',
              expected: SpeechEmotion.surprised,
            ),
            (
              pre: '少年失声道：',
              quote: '“怎么可能！”',
              post: '',
              expected: SpeechEmotion.surprised,
            ),
            (
              pre: '他愕然道：',
              quote: '「這把劍竟然還在。」',
              post: '',
              expected: SpeechEmotion.surprised,
            ),
            (
              pre: '众人震惊道：',
              quote: '“剑气化形！”',
              post: '',
              expected: SpeechEmotion.surprised,
            ),

            // Tense (Traditional & Simplified)
            (
              pre: '她急道：',
              quote: '「快點關門！」',
              post: '',
              expected: SpeechEmotion.tense,
            ),
            (
              pre: '小厮颤声道：',
              quote: '“大人饶命。”',
              post: '',
              expected: SpeechEmotion.tense,
            ),
            (
              pre: '他連忙催促：',
              quote: '「來不及了。」',
              post: '',
              expected: SpeechEmotion.tense,
            ),

            // Punctuation-only fallbacks
            (
              pre: '他說：',
              quote: '「你怎麼會在這裡！？」',
              post: '',
              expected: SpeechEmotion.surprised,
            ),
            (
              pre: '她說：',
              quote: '「太好了！！」',
              post: '',
              expected: SpeechEmotion.excited,
            ),
            (
              pre: '他問：',
              quote: '「明天去哪裡？」',
              post: '',
              expected: SpeechEmotion.question,
            ),
            (
              pre: '她說：',
              quote: '「我也不知道……」',
              post: '',
              expected: SpeechEmotion.tense,
            ),
            (
              pre: '他說：',
              quote: '「此事非同小可——」',
              post: '',
              expected: SpeechEmotion.tense,
            ),
            (
              pre: '他喊：',
              quote: '「衝啊！」',
              post: '',
              expected: SpeechEmotion.excited,
            ),
            (
              pre: '他說：',
              quote: '「今日天氣不錯。」',
              post: '',
              expected: SpeechEmotion.neutral,
            ),
          ];

      expect(cases.length, greaterThanOrEqualTo(45));
      for (final c in cases) {
        final result = EmotionCueAnalyzer.analyzeDialogue(
          dialogueText: c.quote,
          precedingContext: c.pre,
          followingContext: c.post,
        );
        expect(
          result.emotion,
          c.expected,
          reason:
              'Failed on pre="${c.pre}" quote="${c.quote}" post="${c.post}"',
        );
      }
    });

    test('never bleeds emotion cues across paragraph boundaries and keeps narration neutral', () async {
      const content = '他氣得拍案大怒。\n「今日天氣尚可。」少女平靜地說。';
      const chapter = Chapter(id: 'ch_iso', title: '隔離測試', content: content);
      const splitter = RuleDialogueAnalyzer();
      final raw = await splitter.analyze(
        chapter: chapter,
        cast: AudiobookCast.defaultCast(),
      );
      final annotated = EmotionCueAnalyzer.annotateScript(
        chapter: chapter,
        script: raw,
      );

      // Narration stays neutral (emotionTag == null).
      expect(annotated.spans[0].isDialogue, isFalse);
      expect(annotated.spans[0].emotionTag, isNull);
      // Dialogue on the next line must NOT inherit "拍案大怒" from previous paragraph.
      expect(annotated.spans[1].isDialogue, isTrue);
      expect(annotated.spans[1].emotionTag, isNull);
    });

    test('preserves explicit AI emotionTag instead of overwriting it', () {
      const content = '他笑道：「沒事。」';
      const chapter = Chapter(id: 'ch_ai', title: 'AI 優先', content: content);
      final script = ChapterAudioScript(
        chapterId: chapter.id,
        analyzedByAi: true,
        spans: [
          DialogueSpan(
            startCharOffset: 0,
            endCharOffset: 4,
            speakerRoleId: 'narrator',
            isDialogue: false,
          ),
          DialogueSpan(
            startCharOffset: 4,
            endCharOffset: content.length,
            speakerRoleId: 'char_1',
            isDialogue: true,
            emotionTag: 'sad',
          ),
        ],
      );

      final annotated = EmotionCueAnalyzer.annotateScript(
        chapter: chapter,
        script: script,
      );
      expect(annotated.spans[1].emotionTag, 'sad');
    });
  });
}

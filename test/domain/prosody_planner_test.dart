import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/audio_models.dart';
import 'package:shutianxia/domain/services/prosody_planner.dart';

void main() {
  const narrator = VoiceRole(
    id: 'narrator',
    name: '旁白',
    type: VoiceRoleType.narrator,
    gender: VoiceGender.neutral,
  );
  const maleChar = VoiceRole(
    id: 'male_1',
    name: '林墨',
    type: VoiceRoleType.character,
    gender: VoiceGender.male,
  );
  const femaleChar = VoiceRole(
    id: 'female_1',
    name: '蘇晚',
    type: VoiceRoleType.character,
    gender: VoiceGender.female,
  );
  const elderChar = VoiceRole(
    id: 'elder_1',
    name: '玄機長者',
    type: VoiceRoleType.character,
    gender: VoiceGender.male,
    tone: '慈祥長者',
  );
  const childChar = VoiceRole(
    id: 'child_1',
    name: '小女孩',
    type: VoiceRoleType.character,
    gender: VoiceGender.female,
    tone: '童聲',
  );

  group('ProsodyPlanner', () {
    test('returns strictly neutral profile when dramaMode is false', () {
      const seg = SpeechSegment(
        segmentIndex: 1,
        startCharOffset: 10,
        endCharOffset: 20,
        speakerRoleId: 'male_1',
        isDialogue: true,
        text: '「給我住手！」',
        emotion: SpeechEmotion.angry,
        intensity: 1.0,
        endsParagraph: true,
      );

      final profile = ProsodyPlanner.plan(
        segment: seg,
        role: maleChar,
        dramaMode: false,
      );

      expect(profile, ProsodyProfile.neutral);
      expect(profile.rateMul, 1.0);
      expect(profile.pitchCents, 0.0);
      expect(profile.leadPauseMs, 0);
      expect(profile.trailPauseMs, 0);
      expect(profile.gainDb, 0.0);
    });

    test(
      'shapes distinct cadence, pitch, and loudness for dramatic emotions',
      () {
        ProsodyProfile planFor(SpeechEmotion e, {String text = '「測試台詞。」'}) =>
            ProsodyPlanner.plan(
              segment: SpeechSegment(
                segmentIndex: 0,
                startCharOffset: 0,
                endCharOffset: text.length,
                speakerRoleId: 'char',
                isDialogue: true,
                text: text,
                emotion: e,
                intensity: 1.0,
              ),
              role: const VoiceRole(
                id: 'char',
                name: '角色',
                type: VoiceRoleType.character,
                gender: VoiceGender.unspecified,
              ),
              dramaMode: true,
              isMultiSpeakerModel: true,
            );

        final angry = planFor(SpeechEmotion.angry);
        final sad = planFor(SpeechEmotion.sad);
        final whisper = planFor(SpeechEmotion.whisper);
        final question = planFor(SpeechEmotion.question);
        final cold = planFor(SpeechEmotion.cold);
        final laugh = planFor(SpeechEmotion.laugh);
        final neutralNarration = ProsodyPlanner.plan(
          segment: const SpeechSegment(
            segmentIndex: 0,
            startCharOffset: 0,
            endCharOffset: 5,
            speakerRoleId: 'narrator',
            isDialogue: false,
            text: '天色已晚。',
          ),
          role: narrator,
          dramaMode: true,
        );

        expect(neutralNarration.pitchCents, 0.0);
        expect(neutralNarration.rateMul, 1.0);
        expect(angry.rateMul, greaterThan(1.08));
        expect(angry.pitchCents, greaterThan(0));
        expect(angry.gainDb, greaterThan(neutralNarration.gainDb));
        expect(angry.gainDb, lessThanOrEqualTo(0.0));
        expect(angry.silenceScale, lessThan(0.15));

        expect(sad.rateMul, lessThan(0.90));
        expect(sad.pitchCents, lessThan(0));
        expect(sad.trailPauseMs, greaterThanOrEqualTo(420));
        expect(sad.silenceScale, greaterThan(0.24));

        expect(whisper.rateMul, lessThan(0.95));
        expect(whisper.gainDb, lessThanOrEqualTo(-4.0));

        expect(question.pitchCents, greaterThan(35));
        expect(cold.pitchCents, lessThan(-35));
        expect(laugh.rateMul, greaterThan(1.03));
        expect(laugh.pitchCents, greaterThan(40));
      },
    );

    test('differentiates character pitch on single-speaker models within ±180 cents cap and caps multi-speaker models at ±90 cents', () {
      const baseSeg = SpeechSegment(
        segmentIndex: 1,
        startCharOffset: 10,
        endCharOffset: 20,
        speakerRoleId: 'char',
        isDialogue: true,
        text: '「原來如此。」',
        emotion: SpeechEmotion.neutral,
      );

      final maleSingle = ProsodyPlanner.plan(
        segment: baseSeg,
        role: maleChar,
        dramaMode: true,
        isMultiSpeakerModel: false,
      );
      final femaleSingle = ProsodyPlanner.plan(
        segment: baseSeg,
        role: femaleChar,
        dramaMode: true,
        isMultiSpeakerModel: false,
      );
      final elderSingle = ProsodyPlanner.plan(
        segment: baseSeg,
        role: elderChar,
        dramaMode: true,
        isMultiSpeakerModel: false,
      );
      final childSingle = ProsodyPlanner.plan(
        segment: baseSeg.copyWith(
          emotion: SpeechEmotion.surprised,
          intensity: 1.0,
        ),
        role: childChar,
        dramaMode: true,
        isMultiSpeakerModel: false,
      );

      expect(maleSingle.pitchCents, lessThan(-60));
      expect(femaleSingle.pitchCents, greaterThan(80));
      expect(elderSingle.pitchCents, lessThan(-80));
      expect(elderSingle.rateMul, lessThan(0.95));
      expect(childSingle.pitchCents, lessThanOrEqualTo(140.0));
      expect(childSingle.pitchCents, greaterThan(110.0));

      // Multi-speaker model (Kokoro) caps pitch shift tightly at ±80c.
      final surprisedMulti = ProsodyPlanner.plan(
        segment: baseSeg.copyWith(
          emotion: SpeechEmotion.surprised,
          intensity: 1.0,
        ),
        role: femaleChar,
        dramaMode: true,
        isMultiSpeakerModel: true,
      );
      expect(surprisedMulti.pitchCents, lessThanOrEqualTo(80.0));
      expect(surprisedMulti.pitchCents, greaterThan(0.0));
    });

    test('schedules breathing, paragraph, chapter-title, and ellipsis pauses accurately', () {
      const titleSeg = SpeechSegment(
        segmentIndex: 0,
        startCharOffset: 0,
        endCharOffset: 6,
        speakerRoleId: 'narrator',
        isDialogue: false,
        text: '第一章 起風',
        endsParagraph: true,
        isChapterTitle: true,
      );
      const narrSeg = SpeechSegment(
        segmentIndex: 1,
        startCharOffset: 7,
        endCharOffset: 15,
        speakerRoleId: 'narrator',
        isDialogue: false,
        text: '夜色低垂，風雪漸緊。',
        endsParagraph: true,
      );
      const dialogueSeg = SpeechSegment(
        segmentIndex: 2,
        startCharOffset: 16,
        endCharOffset: 24,
        speakerRoleId: 'female_1',
        isDialogue: true,
        text: '「你還在嗎……」',
        emotion: SpeechEmotion.tense,
        intensity: 0.75,
      );

      final titleProfile = ProsodyPlanner.plan(
        segment: titleSeg,
        role: narrator,
        dramaMode: true,
      );
      final narrProfile = ProsodyPlanner.plan(
        segment: narrSeg,
        role: narrator,
        previousSegment: titleSeg,
        dramaMode: true,
      );
      final dialogueProfile = ProsodyPlanner.plan(
        segment: dialogueSeg,
        role: femaleChar,
        previousSegment: narrSeg,
        dramaMode: true,
      );

      expect(titleProfile.trailPauseMs, greaterThanOrEqualTo(1000));
      expect(narrProfile.trailPauseMs, greaterThanOrEqualTo(650));
      expect(narrProfile.leadPauseMs, 0);
      expect(dialogueProfile.leadPauseMs, 120);
      expect(dialogueProfile.trailPauseMs, greaterThanOrEqualTo(420));
    });

    test('builds rich Cloud TTS instructions tailored by dialect, role, and emotion', () {
      final angryMandarin = ProsodyPlanner.buildCloudInstructions(
        role: maleChar,
        emotion: SpeechEmotion.angry,
        speechLanguage: AudioSpeechLanguage.mandarin,
        dramaMode: true,
      );
      expect(angryMandarin, contains('林墨'));
      expect(angryMandarin, contains('憤怒'));

      final whisperCantonese = ProsodyPlanner.buildCloudInstructions(
        role: femaleChar,
        emotion: SpeechEmotion.whisper,
        speechLanguage: AudioSpeechLanguage.cantonese,
        dramaMode: true,
      );
      expect(whisperCantonese, contains('廣東話'));
      expect(whisperCantonese, contains('輕聲'));

      final flatMandarin = ProsodyPlanner.buildCloudInstructions(
        role: narrator,
        emotion: SpeechEmotion.angry,
        speechLanguage: AudioSpeechLanguage.mandarin,
        dramaMode: false,
      );
      expect(flatMandarin, isNull);
    });
  });
}

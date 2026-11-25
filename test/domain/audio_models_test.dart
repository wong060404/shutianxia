import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/audio_models.dart';

void main() {
  group('Multi-role audiobook domain models', () {
    test('DialogueSpan extracts exact verbatim substring without mutating', () {
      const content = '他笑著說：「今日天氣真好。」隨即轉身離開。';
      final span = DialogueSpan(
        startCharOffset: 5,
        endCharOffset: 14,
        speakerRoleId: 'role-a',
        isDialogue: true,
        emotionTag: 'cheerful',
      );

      expect(span.extractText(content), '「今日天氣真好。」');
      expect(span.containsOffset(5), isTrue);
      expect(span.containsOffset(13), isTrue);
      expect(span.containsOffset(14), isFalse);
      expect(DialogueSpan.fromJson(span.toJson()), span);
    });

    test('DialogueSpan rejects invalid offset ranges', () {
      expect(
        () => DialogueSpan(
          startCharOffset: -1,
          endCharOffset: 3,
          speakerRoleId: 'narrator',
        ),
        throwsRangeError,
      );
      expect(
        () => DialogueSpan(
          startCharOffset: 8,
          endCharOffset: 4,
          speakerRoleId: 'narrator',
        ),
        throwsRangeError,
      );
    });

    test('AudiobookCast resolves known roles and falls back to narrator', () {
      final base = AudiobookCast.defaultCast();
      final updated = base.upsertRole(
        const VoiceRole(
          id: 'heroine',
          name: '林黛玉',
          type: VoiceRoleType.character,
          gender: VoiceGender.female,
          tone: '清冷',
        ),
      );

      expect(updated.roleById('heroine').name, '林黛玉');
      expect(updated.roleById('unknown-speaker').id, 'narrator');
      expect(
        AudiobookCast.fromJson(updated.toJson()).roles.length,
        updated.roles.length,
      );
    });

    test('ChapterAudioScript locates span index by charOffset', () {
      final script = ChapterAudioScript(
        chapterId: 'ch-1',
        spans: [
          DialogueSpan(
            startCharOffset: 0,
            endCharOffset: 5,
            speakerRoleId: 'narrator',
          ),
          DialogueSpan(
            startCharOffset: 5,
            endCharOffset: 14,
            speakerRoleId: 'role-a',
            isDialogue: true,
          ),
          DialogueSpan(
            startCharOffset: 14,
            endCharOffset: 21,
            speakerRoleId: 'narrator',
          ),
        ],
      );

      expect(script.spanIndexForOffset(0), 0);
      expect(script.spanIndexForOffset(7), 1);
      expect(script.spanIndexForOffset(20), 2);
      expect(script.spanIndexForOffset(99), 2);
    });
  });
}

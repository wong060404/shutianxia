import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/audio_models.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/models/schema_version.dart';

void main() {
  group('Chapter', () {
    test('backs up originalTitle on AI rename and restores cleanly', () {
      const original = Chapter(
        id: 'ch-1',
        title: '第 1 部分',
        content: '天下大勢，分久必合，合久必分。',
      );

      final renamed = original.withAiTitle('第一回 宴桃園豪傑三結義');
      expect(renamed.title, '第一回 宴桃園豪傑三結義');
      expect(renamed.originalTitle, '第 1 部分');
      expect(renamed.content, original.content);
      expect(renamed.hasAiTitleOverride, isTrue);

      // Second AI rename preserves the very first originalTitle.
      final renamedAgain = renamed.withAiTitle('桃園結義');
      expect(renamedAgain.originalTitle, '第 1 部分');

      final restored = renamedAgain.restoreOriginalTitle();
      expect(restored.title, '第 1 部分');
      expect(restored.originalTitle, isNull);
      expect(restored.hasAiTitleOverride, isFalse);
      expect(restored.content, original.content);
    });

    test('counts CJK characters and English words accurately', () {
      expect(countBookWords('書天下 ShuTianXia 2026'), 5);
      expect(countBookWords('   '), 0);
    });
  });

  group('Book & ReadingProgress', () {
    test('round-trips JSON including schemaVersion and audiobookCast', () {
      final cast = AudiobookCast.defaultCast().upsertRole(
        const VoiceRole(
          id: 'role-hero',
          name: '劉備',
          type: VoiceRoleType.character,
          gender: VoiceGender.male,
          tone: '沉穩',
        ),
      );
      final book = Book(
        id: 'book-1',
        title: '三國演義',
        author: '羅貫中',
        language: 'zh-Hant',
        source: BookSource.gutenberg,
        sourceUrl: 'https://www.gutenberg.org/ebooks/23950',
        sourceKey: 'gutenberg:23950',
        sourceName: 'Project Gutenberg',
        license: LicenseClass.publicDomain,
        licenseNotice: 'Project Gutenberg License full text...',
        contentHash: 'abc123',
        importedAt: DateTime.utc(2026, 11, 25, 12, 0),
        chapters: const [
          Chapter(id: 'ch-1', title: '第一回', content: '話說天下大勢，分久必合。'),
        ],
        audiobookCast: cast,
      );

      final json = book.toJson();
      expect(json['schemaVersion'], currentSchemaVersion);

      final decoded = Book.fromJson(json);
      expect(decoded.id, book.id);
      expect(decoded.sourceKey, 'gutenberg:23950');
      expect(decoded.licenseNotice, 'Project Gutenberg License full text...');
      expect(decoded.audiobookCast?.roles.length, 2);
      expect(decoded.audiobookCast?.roleById('role-hero').name, '劉備');

      final summary = decoded.toSummary(progress: 0.42);
      expect(summary.toJson().containsKey('chapters'), isFalse);
      expect(BookSummary.fromJson(summary.toJson()).progress, 0.42);
    });

    test('rejects empty chapters and future schemaVersion', () {
      expect(
        () => Book.fromJson({
          'schemaVersion': 1,
          'id': 'b-1',
          'title': 'Empty',
          'source': 'localTxt',
          'license': 'userOwned',
          'importedAt': '2026-11-25T00:00:00Z',
          'chapters': <Map<String, dynamic>>[],
        }),
        throwsFormatException,
      );

      expect(
        () => Book.fromJson({
          'schemaVersion': currentSchemaVersion + 5,
          'id': 'b-2',
          'title': 'Future',
          'source': 'localTxt',
          'license': 'userOwned',
          'importedAt': '2026-11-25T00:00:00Z',
          'chapters': [
            {'id': 'ch-1', 'title': '一', 'content': '內容'},
          ],
        }),
        throwsA(isA<SchemaVersionTooNewException>()),
      );
    });

    test('ReadingProgress preserves lastPlaybackMode for read/listen sync', () {
      final progress = ReadingProgress(
        bookId: 'book-1',
        chapterIndex: 2,
        charOffset: 150,
        percent: 0.35,
        lastPlaybackMode: PlaybackMode.listen,
        updatedAt: DateTime.utc(2026, 11, 25, 13, 0),
      );
      final restored = ReadingProgress.fromJson(progress.toJson());
      expect(restored.charOffset, 150);
      expect(restored.lastPlaybackMode, PlaybackMode.listen);
    });
  });
}

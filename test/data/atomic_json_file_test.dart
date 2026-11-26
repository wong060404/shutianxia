import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shutianxia/data/local/atomic_json_file.dart';
import 'package:shutianxia/data/local/write_queue.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('shutianxia_atomic_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('writeJsonAtomic & readJsonFile', () {
    test('handles 40 concurrent rapid writes without corruption or leftover tmp files', () async {
      final target = File(p.join(tempDir.path, 'progress.json'));

      final futures = <Future<void>>[
        for (var i = 1; i <= 40; i++)
          writeJsonAtomic(target, {'step': i, 'label': '第 $i 頁'}),
      ];
      await Future.wait(futures);
      await Future<void>.delayed(Duration.zero);

      final decoded = await readJsonFile(target) as Map<String, dynamic>?;
      expect(decoded, isNotNull);
      // FIFO WriteQueue guarantees the final queued write wins deterministically.
      expect(decoded!['step'], 40);
      expect(decoded['label'], '第 40 頁');

      final leftoverTmp = tempDir
          .listSync()
          .where((entity) => entity.path.endsWith('.tmp'))
          .toList();
      expect(leftoverTmp, isEmpty);
      expect(WriteQueue.activeKeyCount, 0);
    });

    test(
      'offloads large JSON payloads (>200KB) via Isolate round-trip',
      () async {
        final target = File(p.join(tempDir.path, 'large_book.json'));
        final largeText = '書天下經典閱讀測試文字。' * 25000;
        await writeJsonAtomic(target, {
          'id': 'large-1',
          'chapters': [
            {'id': 'ch-1', 'title': '第一章', 'content': largeText},
          ],
        });

        final decoded = await readJsonFile(target) as Map<String, dynamic>?;
        expect(decoded?['id'], 'large-1');
        final chapters = decoded?['chapters'] as List<dynamic>;
        expect((chapters.first as Map<String, dynamic>)['content'], largeText);
      },
    );

    test(
      'returns null on missing or corrupt file when returnNullOnCorrupt=true',
      () async {
        final missing = File(p.join(tempDir.path, 'missing.json'));
        expect(await readJsonFile(missing), isNull);

        final corrupt = File(p.join(tempDir.path, 'corrupt.json'));
        await corrupt.writeAsString('{broken-json');
        expect(await readJsonFile(corrupt, returnNullOnCorrupt: true), isNull);
        expect(() => readJsonFile(corrupt), throwsFormatException);
      },
    );
  });
}

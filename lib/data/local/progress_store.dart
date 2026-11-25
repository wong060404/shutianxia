import '../../domain/models/book.dart';
import '../../domain/models/schema_version.dart';
import 'atomic_json_file.dart';
import 'storage_paths.dart';

/// Persists `progress.json` mapping `bookId -> ReadingProgress` with
/// `schemaVersion: 1` envelope and atomic writes.
class ProgressStore {
  const ProgressStore({required this.paths});

  final StoragePaths paths;

  Future<Map<String, ReadingProgress>> load() async {
    final decoded = await readJsonFile(paths.progressFile);
    if (decoded == null) {
      return <String, ReadingProgress>{};
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid progress.json structure');
    }

    final Map<String, dynamic> entries;
    if (decoded.containsKey('schemaVersion') || decoded.containsKey('items')) {
      validateSchemaVersion(decoded['schemaVersion']);
      entries =
          (decoded['items'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    } else {
      // Legacy v0 bare map `{bookId: {...}}` migration path.
      entries = decoded;
    }

    final result = <String, ReadingProgress>{};
    for (final entry in entries.entries) {
      if (entry.value is Map<String, dynamic>) {
        result[entry.key] = ReadingProgress.fromJson(
          entry.value as Map<String, dynamic>,
        );
      }
    }
    return result;
  }

  Future<void> save(Map<String, ReadingProgress> progressMap) async {
    final payload = {
      'schemaVersion': currentSchemaVersion,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'items': {
        for (final entry in progressMap.entries)
          entry.key: entry.value.toJson(),
      },
    };
    await writeJsonAtomic(paths.progressFile, payload);
  }
}

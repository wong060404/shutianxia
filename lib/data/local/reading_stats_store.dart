import '../../domain/models/reading_stats.dart';
import '../../domain/models/schema_version.dart';
import 'atomic_json_file.dart';
import 'storage_paths.dart';

/// Persists `reading_stats.json` (daily local reading minutes & streaks)
/// using atomic JSON writes under Documents.
class ReadingStatsStore {
  const ReadingStatsStore({required this.paths});

  final StoragePaths paths;

  Future<ReadingStats> load() async {
    final decoded = await readJsonFile(
      paths.readingStatsFile,
      returnNullOnCorrupt: true,
    );
    if (decoded == null || decoded is! Map<String, dynamic>) {
      return ReadingStats.empty;
    }
    if (decoded.containsKey('schemaVersion')) {
      validateSchemaVersion(decoded['schemaVersion']);
    }
    final data = decoded['stats'];
    if (data is Map<String, dynamic>) {
      return ReadingStats.fromJson(data);
    }
    return ReadingStats.empty;
  }

  Future<void> save(ReadingStats stats) async {
    final payload = {
      'schemaVersion': currentSchemaVersion,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'stats': stats.toJson(),
    };
    await writeJsonAtomic(paths.readingStatsFile, payload);
  }
}

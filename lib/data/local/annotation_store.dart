import '../../domain/models/annotation.dart';
import '../../domain/models/schema_version.dart';
import 'atomic_json_file.dart';
import 'storage_paths.dart';

/// Persists `annotations.json` mapping `bookId -> BookAnnotations` (bookmarks
/// and highlights/notes) using atomic JSON writes under Documents.
class AnnotationStore {
  const AnnotationStore({required this.paths});

  final StoragePaths paths;

  Future<Map<String, BookAnnotations>> loadAll() async {
    final decoded = await readJsonFile(
      paths.annotationsFile,
      returnNullOnCorrupt: true,
    );
    if (decoded == null || decoded is! Map<String, dynamic>) {
      return <String, BookAnnotations>{};
    }
    if (decoded.containsKey('schemaVersion')) {
      validateSchemaVersion(decoded['schemaVersion']);
    }
    final items = decoded['items'];
    if (items is! Map<String, dynamic>) {
      return <String, BookAnnotations>{};
    }

    final result = <String, BookAnnotations>{};
    for (final entry in items.entries) {
      if (entry.value is Map<String, dynamic>) {
        final parsed = BookAnnotations.fromJson(
          entry.value as Map<String, dynamic>,
        );
        if (!parsed.isEmpty) {
          result[entry.key] = parsed;
        }
      }
    }
    return result;
  }

  Future<void> saveAll(Map<String, BookAnnotations> annotationsByBook) async {
    final payload = {
      'schemaVersion': currentSchemaVersion,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'items': {
        for (final entry in annotationsByBook.entries)
          if (!entry.value.isEmpty) entry.key: entry.value.toJson(),
      },
    };
    await writeJsonAtomic(paths.annotationsFile, payload);
  }
}

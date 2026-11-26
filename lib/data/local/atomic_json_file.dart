import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:uuid/uuid.dart';

import 'write_queue.dart';

/// Threshold above which JSON encoding/decoding is offloaded to a background
/// Isolate to prevent UI frame jank on large books.
const int _isolateJsonThresholdBytes = 200 * 1024;
const Uuid _uuid = Uuid();

/// Atomically writes [value] as JSON to [file].
///
/// - Serializes overlapping writes to the same [file.path] via [WriteQueue].
/// - Writes to a unique temporary file (`<path>.<uuid>.tmp`) with `flush: true`.
/// - On POSIX platforms (iOS, Android, macOS, Linux), calls `tmp.rename(file.path)`
///   directly so replacement is atomic without ever leaving a missing-file window.
/// - On Windows, performs a `.bak` swap fallback.
Future<void> writeJsonAtomic(
  File file,
  Object? value, {
  bool allowIsolateEncode = true,
}) {
  return WriteQueue.enqueue(file.path, () async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.${_uuid.v4()}.tmp');
    try {
      final encoded = allowIsolateEncode
          ? await _encodeJsonSmart(value)
          : jsonEncode(value);
      await tmp.writeAsString(encoded, flush: true);

      if (Platform.isWindows) {
        final backup = File('${file.path}.bak');
        var movedToBackup = false;
        if (await file.exists()) {
          if (await backup.exists()) {
            await backup.delete();
          }
          await file.rename(backup.path);
          movedToBackup = true;
        }
        try {
          await tmp.rename(file.path);
        } catch (_) {
          if (movedToBackup && await backup.exists() && !await file.exists()) {
            try {
              await backup.rename(file.path);
            } catch (_) {}
          }
          rethrow;
        }
        if (await backup.exists()) {
          await backup.delete();
        }
      } else {
        await tmp.rename(file.path);
      }
    } catch (_) {
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }
      rethrow;
    }
  });
}

/// Reads and decodes JSON from [file].
///
/// Returns `null` when [file] does not exist.
/// Large files (> 200 KB) are decoded on a background Isolate.
Future<Object?> readJsonFile(
  File file, {
  bool returnNullOnCorrupt = false,
}) async {
  if (!await file.exists()) {
    return null;
  }
  try {
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) {
      return null;
    }
    if (raw.length > _isolateJsonThresholdBytes) {
      return await Isolate.run<Object?>(() => jsonDecode(raw));
    }
    return jsonDecode(raw);
  } on FormatException {
    if (returnNullOnCorrupt) {
      return null;
    }
    rethrow;
  } on FileSystemException {
    if (returnNullOnCorrupt) {
      return null;
    }
    rethrow;
  }
}

Future<String> _encodeJsonSmart(Object? value) async {
  // Always offload large map payloads (e.g. full Book objects with chapters)
  // while keeping small metadata writes fast on the current isolate.
  if (value is Map && value.containsKey('chapters')) {
    return Isolate.run<String>(() => jsonEncode(value));
  }
  return jsonEncode(value);
}

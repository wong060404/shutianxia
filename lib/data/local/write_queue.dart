import 'dart:async';

import 'package:meta/meta.dart';

/// Per-file-path serial async write queue.
///
/// Guarantees that rapid overlapping writes (e.g. fast page turns updating
/// `progress.json`) execute strictly in FIFO order and never race on the
/// same target file.
class WriteQueue {
  WriteQueue._();

  static final Map<String, Future<void>> _tails = <String, Future<void>>{};

  @visibleForTesting
  static int get activeKeyCount => _tails.length;

  static Future<T> enqueue<T>(String key, Future<T> Function() action) {
    final previous = _tails[key] ?? Future<void>.value();
    final completer = Completer<T>();

    final next = previous.catchError((Object _) {}).then((_) async {
      try {
        final result = await action();
        completer.complete(result);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    late final Future<void> tail;
    tail = next.whenComplete(() {
      if (identical(_tails[key], tail)) {
        _tails.remove(key);
      }
    });
    _tails[key] = tail;

    return completer.future;
  }
}

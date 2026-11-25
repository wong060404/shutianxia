import 'dart:async';

/// Per-file-path serial async write queue.
///
/// Guarantees that rapid overlapping writes (e.g. fast page turns updating
/// `progress.json`) execute strictly in FIFO order and never race on the
/// same target file.
class WriteQueue {
  WriteQueue._();

  static final Map<String, Future<void>> _tails = <String, Future<void>>{};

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

    _tails[key] = next.whenComplete(() {
      if (identical(_tails[key], next)) {
        _tails.remove(key);
      }
    });

    return completer.future;
  }
}

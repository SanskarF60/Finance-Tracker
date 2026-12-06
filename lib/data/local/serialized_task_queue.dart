import 'dart:async';

/// FIFO serialized execution queue to prevent concurrent storage mutations.
class SerializedTaskQueue {
  Future<void> _tail = Future<void>.value();

  /// Enqueues [action] to run strictly after all previously enqueued actions.
  Future<T> enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();

    _tail = _tail.then((_) async {
      try {
        final result = await action();
        if (!completer.isCompleted) {
          completer.complete(result);
        }
      } catch (error, stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      }
    });

    return completer.future;
  }
}

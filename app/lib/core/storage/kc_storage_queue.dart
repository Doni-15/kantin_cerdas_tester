import 'dart:async';

// Platform channel calls cannot be cancelled. Keep the underlying transaction
// in the queue even after the caller times out, so late writes cannot overtake
// cleanup or a subsequent login.
class KcStorageQueue {
  Future<void>? _tail;

  Future<T> run<T>(
    Future<T> Function() transaction, {
    Duration timeout = const Duration(seconds: 2),
    bool finishCleanup = false,
  }) {
    var expired = false;
    final result = (_tail ?? Future<void>.value()).then((_) {
      if (expired && !finishCleanup) throw TimeoutException('Storage');
      return transaction();
    });
    final next = result.then<void>((_) {}, onError: (Object _) {});
    _tail = next;
    next.then((_) {
      if (identical(_tail, next)) _tail = null;
    });
    return result.timeout(
      timeout,
      onTimeout: () {
        expired = true;
        throw TimeoutException('Storage', timeout);
      },
    );
  }
}

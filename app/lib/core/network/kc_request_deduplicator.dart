import 'package:flutter_riverpod/flutter_riverpod.dart';

class KcRequestDeduplicator {
  final Map<String, Future<Object?>> _inFlight = <String, Future<Object?>>{};
  int get activeCount => _inFlight.length;

  Future<T> run<T>(String key, Future<T> Function() loader) {
    final existing = _inFlight[key];
    if (existing != null) {
      return existing.then((value) => value as T);
    }

    late final Future<T> future;
    future = loader().whenComplete(() {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
      }
    });
    _inFlight[key] = future;
    return future;
  }

  void clear() {
    _inFlight.clear();
  }
}

final kcRequestDeduplicatorProvider = Provider<KcRequestDeduplicator>(
  (ref) => KcRequestDeduplicator(),
);

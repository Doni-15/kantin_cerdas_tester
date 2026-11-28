import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Menyatukan request baca (GET) yang berjalan bersamaan untuk kunci identik
/// dalam epoch & akun yang sama agar tidak mengirim request ganda ke server.
class KcRequestDeduplicator {
  final Map<String, Future<Object?>> _inFlight = <String, Future<Object?>>{};

  int get activeCount => _inFlight.length;

  /// Menjalankan [loader] untuk [key] jika belum ada operasi in-flight yang
  /// identik; jika sudah ada, mengembalikan `Future` yang sedang berjalan.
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

  /// Menghapus seluruh referensi in-flight (dipanggil saat logout / ganti akun).
  void clear() {
    _inFlight.clear();
  }
}

final kcRequestDeduplicatorProvider = Provider<KcRequestDeduplicator>(
  (ref) => KcRequestDeduplicator(),
);

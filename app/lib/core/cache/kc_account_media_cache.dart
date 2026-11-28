import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cache in-memory terbatas berbasis LRU untuk media privat (foto profil,
/// foto kantin, foto menu) dengan isolasi ketat per environment & `accountId`.
///
/// Sesuai keputusan K2:
/// - Memory-only (tidak menyimpan image bytes ke `FlutterSecureStorage`).
/// - Batas jumlah entri, ukuran per entri, dan total byte memori.
/// - Wajib dibersihkan total saat logout atau ganti akun.
class KcAccountMediaCache {
  KcAccountMediaCache({
    this.maxEntries = 40,
    this.maxTotalBytes = 8 * 1024 * 1024,
    this.maxEntryBytes = 2 * 1024 * 1024,
  });

  final int maxEntries;
  final int maxTotalBytes;
  final int maxEntryBytes;

  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  int _totalBytes = 0;

  int get entryCount => _entries.length;
  int get totalBytes => _totalBytes;

  String _composeKey({
    required String envOrigin,
    required String accountId,
    required String resourceKey,
  }) => '${envOrigin.trim()}|${accountId.trim()}|${resourceKey.trim()}';

  Uint8List? get({
    required String envOrigin,
    required String accountId,
    required String resourceKey,
  }) {
    if (accountId.trim().isEmpty || resourceKey.trim().isEmpty) return null;
    final key = _composeKey(
      envOrigin: envOrigin,
      accountId: accountId,
      resourceKey: resourceKey,
    );
    final existing = _entries.remove(key);
    if (existing == null) return null;
    // Pindahkan ke posisi paling baru digunakan (MRU).
    _entries[key] = existing;
    return existing;
  }

  void put({
    required String envOrigin,
    required String accountId,
    required String resourceKey,
    required Uint8List bytes,
  }) {
    if (accountId.trim().isEmpty || resourceKey.trim().isEmpty) return;
    if (bytes.isEmpty || bytes.length > maxEntryBytes) return;

    final key = _composeKey(
      envOrigin: envOrigin,
      accountId: accountId,
      resourceKey: resourceKey,
    );
    final previous = _entries.remove(key);
    if (previous != null) {
      _totalBytes -= previous.length;
    }

    final copy = Uint8List.fromList(bytes);
    _entries[key] = copy;
    _totalBytes += copy.length;
    _evictIfNeeded();
  }

  void remove({
    required String envOrigin,
    required String accountId,
    required String resourceKey,
  }) {
    final key = _composeKey(
      envOrigin: envOrigin,
      accountId: accountId,
      resourceKey: resourceKey,
    );
    final removed = _entries.remove(key);
    if (removed != null) {
      _totalBytes -= removed.length;
    }
  }

  void clearAccount(String accountId) {
    final needle = '|${accountId.trim()}|';
    if (accountId.trim().isEmpty) return;
    final toRemove = _entries.keys.where((k) => k.contains(needle)).toList();
    for (final key in toRemove) {
      final removed = _entries.remove(key);
      if (removed != null) {
        _totalBytes -= removed.length;
      }
    }
  }

  void clearAll() {
    _entries.clear();
    _totalBytes = 0;
  }

  void _evictIfNeeded() {
    while (_entries.isNotEmpty &&
        (_entries.length > maxEntries || _totalBytes > maxTotalBytes)) {
      final oldestKey = _entries.keys.first;
      final removed = _entries.remove(oldestKey);
      if (removed != null) {
        _totalBytes -= removed.length;
      }
    }
  }
}

final kcAccountMediaCacheProvider = Provider<KcAccountMediaCache>(
  (ref) => KcAccountMediaCache(),
);

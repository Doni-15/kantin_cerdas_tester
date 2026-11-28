import 'dart:convert';

import 'kc_storage_queue.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Token sesi autentikasi yang disimpan secara aman di sisi klien.
/// Tidak pernah menyimpan password pengguna.
class KcStoredSession {
  const KcStoredSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  factory KcStoredSession.fromJson(Map<String, Object?> json) {
    final accessToken = (json['access_token'] as String?)?.trim() ?? '';
    final refreshToken = (json['refresh_token'] as String?)?.trim() ?? '';
    final expiresAtRaw = json['expires_at'] as String?;
    final expiresAt = expiresAtRaw == null
        ? null
        : DateTime.tryParse(expiresAtRaw);

    if (accessToken.isEmpty || refreshToken.isEmpty || expiresAt == null) {
      throw const FormatException('Data sesi tersimpan tidak valid.');
    }

    return KcStoredSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt.toUtc(),
    );
  }

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool isExpiredAt(
    DateTime now, {
    Duration skew = const Duration(seconds: 30),
  }) {
    return !expiresAt.isAfter(now.toUtc().add(skew));
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt.toUtc().toIso8601String(),
  };
}

/// Hasil eksplisit operasi pembersihan secure storage saat logout.
///
/// Memastikan kegagalan penghapusan kredensial di Keystore/Keychain perangkat
/// tidak pernah ditelan diam-diam maupun diklaim berhasil.
class KcSessionClearResult {
  const KcSessionClearResult({
    required this.clearedPersistedStorage,
    this.pendingCleanupRecorded = false,
    this.errorMessage,
  });

  final bool clearedPersistedStorage;
  final bool pendingCleanupRecorded;
  final String? errorMessage;
}

/// Kontrak penyimpanan sesi aman (tanpa menyimpannya ke preferensi plaintext).
abstract interface class KcSessionStorage {
  Future<KcStoredSession?> read();
  Future<void> write(KcStoredSession session);
  Future<void> clear();

  /// Menandai bahwa proses logout sedang berjalan sebelum operasi jaringan
  /// selesai, sehingga cold restart setelah kill/crash tidak memulihkan sesi lama.
  Future<bool> markLogoutPending();

  /// Membersihkan sesi lokal & persisted storage dengan pelaporan kegagalan
  /// eksplisit serta mekanisme recovery aman bila Keystore gagal menghapus kunci.
  Future<KcSessionClearResult> clearSafely();
}

/// Penyimpanan sesi aman dalam memori (digunakan pada pengujian dan fallback
/// aman ketika channel Keystore platform tidak tersedia).
class InMemoryKcSessionStorage implements KcSessionStorage {
  KcStoredSession? _session;
  bool _logoutPending = false;

  @override
  Future<KcStoredSession?> read() async {
    if (_logoutPending) {
      _session = null;
      _logoutPending = false;
      return null;
    }
    return _session;
  }

  @override
  Future<void> write(KcStoredSession session) async {
    _logoutPending = false;
    _session = session;
  }

  @override
  Future<void> clear() async {
    await clearSafely();
  }

  @override
  Future<bool> markLogoutPending() async {
    _logoutPending = true;
    _session = null;
    return true;
  }

  @override
  Future<KcSessionClearResult> clearSafely() async {
    _session = null;
    _logoutPending = false;
    return const KcSessionClearResult(clearedPersistedStorage: true);
  }
}

/// Penyimpanan sesi melalui plugin secure storage platform.
class MethodChannelKcSessionStorage implements KcSessionStorage {
  MethodChannelKcSessionStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const String storageKey = 'kc_auth_session_v1';
  static const String logoutTombstoneKey = 'kc_auth_logout_pending_v1';
  static const String _revokedSentinel = '{"revoked":true}';

  static final _queue = KcStorageQueue();
  final _fallback = InMemoryKcSessionStorage();
  bool _blockedLocally = false;

  @override
  Future<KcStoredSession?> read() => _queue.run(_read);

  Future<KcStoredSession?> _read() async {
    if (_blockedLocally) {
      return null;
    }

    try {
      final tombstone = await _storage.read(key: logoutTombstoneKey);
      if (tombstone != null && tombstone.trim().isNotEmpty) {
        // Sesi sebelumnya ditandai untuk logout (atau proses mati di tengah
        // cleanup): paksa pembersihan ulang dan tolak pemulihan sesi.
        await _clear();
        return null;
      }

      final raw = await _storage.read(key: storageKey);
      if (raw == null || raw.trim().isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await _clear();
        return null;
      }
      final map = Map<String, Object?>.from(decoded);
      if (map['revoked'] == true) {
        await _clear();
        return null;
      }
      final session = KcStoredSession.fromJson(map);
      await _fallback.write(session);
      return session;
    } on MissingPluginException {
      return _fallback.read();
    } on FormatException {
      await _clear();
      return null;
    } on PlatformException {
      // Jangan pernah memulihkan sesi dari fallback memori jika Keystore gagal.
      await _fallback.clear();
      return null;
    }
  }

  @override
  Future<void> write(KcStoredSession session) async {
    var abandoned = false;
    try {
      await _queue.run(() async {
        try {
          await _storage.write(key: logoutTombstoneKey, value: '1');
          if (abandoned) return;
          await _storage.write(
            key: storageKey,
            value: jsonEncode(session.toJson()),
          );
          if (abandoned) return;
          await _storage.delete(key: logoutTombstoneKey);
          if (abandoned) {
            await _clear();
            return;
          }
        } on MissingPluginException {
          // Memory-only when no platform plugin exists.
        }
        await _fallback.write(session);
        _blockedLocally = false;
      });
    } catch (_) {
      abandoned = true;
      rethrow;
    }
  }

  @override
  Future<void> clear() async {
    await clearSafely();
  }

  @override
  Future<bool> markLogoutPending() async {
    _blockedLocally = true;
    _fallback.clear();
    try {
      await _queue.run(() {
        _blockedLocally = true;
        _fallback.clear();
        return _storage.write(key: logoutTombstoneKey, value: '1');
      }, finishCleanup: true);
      return true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<KcSessionClearResult> clearSafely() async {
    _blockedLocally = true;
    _fallback.clear();
    try {
      return await _queue.run(_clear, finishCleanup: true);
    } catch (_) {
      return const KcSessionClearResult(clearedPersistedStorage: false);
    }
  }

  Future<KcSessionClearResult> _clear() async {
    _blockedLocally = true;
    await _fallback.clear();
    try {
      await _storage.delete(key: storageKey);
      await _bestEffortDeleteTombstone();
      return const KcSessionClearResult(clearedPersistedStorage: true);
    } on MissingPluginException {
      return const KcSessionClearResult(clearedPersistedStorage: true);
    } catch (_) {
      // Recovery 1: ulangi delete 1 kali untuk gangguan transien Keystore.
      try {
        await _storage.delete(key: storageKey);
        await _bestEffortDeleteTombstone();
        return const KcSessionClearResult(clearedPersistedStorage: true);
      } on MissingPluginException {
        return const KcSessionClearResult(clearedPersistedStorage: true);
      } catch (_) {
        // Recovery 2: timpa kunci sesi dengan sentinel revoked dan catat
        // tombstone agar cold restart tidak pernah memulihkan token lama.
        // Tidak memanggil deleteAll() agar idempotency CheckoutAttemptStore terjaga.
        var overwriteOk = false;
        var tombstoneOk = false;
        try {
          await _storage.write(key: storageKey, value: _revokedSentinel);
          overwriteOk = true;
        } catch (_) {
          overwriteOk = false;
        }
        try {
          await _storage.write(key: logoutTombstoneKey, value: '1');
          tombstoneOk = true;
        } catch (_) {
          tombstoneOk = false;
        }

        final recovered = overwriteOk || tombstoneOk;
        return KcSessionClearResult(
          clearedPersistedStorage: false,
          pendingCleanupRecorded: recovered,
          errorMessage: recovered
              ? 'Sesi di perangkat ini telah diakhiri, tetapi penghapusan penyimpanan aman mengalami kendala. Sesi lama telah diblokir agar tidak dipulihkan kembali.'
              : 'Sesi di perangkat ini telah diakhiri secara lokal, tetapi penyimpanan aman gagal dibersihkan. Hapus data aplikasi bila perangkat digunakan bersama.',
        );
      }
    }
  }

  Future<void> _bestEffortDeleteTombstone() async {
    try {
      await _storage.delete(key: logoutTombstoneKey);
    } catch (_) {
      // Tidak membatalkan status clear kunci utama; tombstone akan bersih saat login berikutnya.
    }
  }
}

final kcSessionStorageProvider = Provider<KcSessionStorage>(
  (ref) => MethodChannelKcSessionStorage(),
);

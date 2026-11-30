import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kantin_cerdas/core/session/kc_session_clear_result.dart';
import 'package:kantin_cerdas/core/session/kc_stored_session.dart';
import 'package:kantin_cerdas/core/storage/kc_in_memory_session_storage.dart';
import 'package:kantin_cerdas/core/session/kc_session_storage_contract.dart';
import 'package:kantin_cerdas/core/storage/kc_storage_queue.dart';

class MethodChannelKcSessionStorage implements KcSessionStorage {
  MethodChannelKcSessionStorage({
    FlutterSecureStorage? storage
  }) : _storage = storage ?? const FlutterSecureStorage();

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

    } 
    on MissingPluginException {
      return _fallback.read();
    } 
    on FormatException {
      await _clear();
      return null;
    } 
    on PlatformException {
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
        } 
        on MissingPluginException {
          // Memory-only when no platform plugin exists.
        }
        await _fallback.write(session);
        _blockedLocally = false;
      });
    } 
    catch (_) {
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

    } 
    on MissingPluginException {
      return true;
    } 
    on PlatformException {
      return false;
    } 
    catch (_) {
      return false;
    }
  }

  @override
  Future<KcSessionClearResult> clearSafely() async {
    _blockedLocally = true;
    _fallback.clear();
    try {
      return await _queue.run(_clear, finishCleanup: true);
    } 
    catch (_) {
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
    } 
    on MissingPluginException {
      return const KcSessionClearResult(clearedPersistedStorage: true);
    } 
    catch (_) {
      try {
        await _storage.delete(key: storageKey);
        await _bestEffortDeleteTombstone();
        return const KcSessionClearResult(clearedPersistedStorage: true);
      } 
      on MissingPluginException {
        return const KcSessionClearResult(clearedPersistedStorage: true);
      } 
      catch (_) {
        var overwriteOk = false;
        var tombstoneOk = false;

        try {
          await _storage.write(key: storageKey, value: _revokedSentinel);
          overwriteOk = true;
        } 
        catch (_) {
          overwriteOk = false;
        }
        try {
          await _storage.write(key: logoutTombstoneKey, value: '1');
          tombstoneOk = true;
        } 
        catch (_) {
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
    } 
    catch (_) {
    }
  }
}
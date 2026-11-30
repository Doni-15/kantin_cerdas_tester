import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:kantin_cerdas/core/storage/kc_storage_queue.dart';
import 'package:kantin_cerdas/features/ai/data/models/ai_chat_message.dart';

/// Kontrak penyimpanan lokal riwayat percakapan Food Assistant per akun.
///
/// Sesuai keputusan K3:
/// - Terisolasi berdasarkan environment backend & `accountId`.
/// - Maksimal 50 pesan, retensi 7 hari, batas ukuran payload dalam byte.
/// - Tidak menyimpan `verifiedQuota`, token autentikasi, atau rahasia apa pun.
/// - Operasi write dan clear diserialisasi agar pending write tidak pernah
///   menghidupkan kembali riwayat setelah logout.
abstract interface class KcAiChatStorage {
  Future<List<AiChatMessage>> readMessages({
    required String envOrigin,
    required String accountId,
  });

  Future<void> writeMessages({
    required String envOrigin,
    required String accountId,
    required List<AiChatMessage> messages,
  });

  Future<void> clearAccount({
    required String envOrigin,
    required String accountId,
  });
}

/// Implementasi penyimpanan memori untuk pengujian deterministik dan fallback aman.
class InMemoryKcAiChatStorage implements KcAiChatStorage {
  final Map<String, List<AiChatMessage>> _store =
      <String, List<AiChatMessage>>{};

  String _key(String envOrigin, String accountId) =>
      '${envOrigin.trim()}|${accountId.trim()}';

  @override
  Future<List<AiChatMessage>> readMessages({
    required String envOrigin,
    required String accountId,
  }) async {
    final saved = _store[_key(envOrigin, accountId)];
    if (saved == null) return const <AiChatMessage>[];
    return _pruneMessages(saved, DateTime.now().toUtc());
  }

  @override
  Future<void> writeMessages({
    required String envOrigin,
    required String accountId,
    required List<AiChatMessage> messages,
  }) async {
    final pruned = _pruneMessages(messages, DateTime.now().toUtc());
    if (pruned.isEmpty) {
      _store.remove(_key(envOrigin, accountId));
      return;
    }
    _store[_key(envOrigin, accountId)] = List<AiChatMessage>.unmodifiable(
      pruned,
    );
  }

  @override
  Future<void> clearAccount({
    required String envOrigin,
    required String accountId,
  }) async {
    _store.remove(_key(envOrigin, accountId));
  }
}

/// Penyimpanan terenkripsi riwayat chat AI per akun melalui `FlutterSecureStorage`.
class SecureKcAiChatStorage implements KcAiChatStorage {
  SecureKcAiChatStorage({
    FlutterSecureStorage? storage,
    DateTime Function()? clock,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _clock = clock ?? _defaultClock;

  static DateTime _defaultClock() => DateTime.now().toUtc();

  static const int schemaVersion = 1;
  static const int maxMessages = 50;
  static const Duration retention = Duration(days: 7);
  static const int maxPayloadBytes = 48 * 1024;

  final FlutterSecureStorage _storage;
  final DateTime Function() _clock;
  static final _queue = KcStorageQueue();
  final _fallback = InMemoryKcAiChatStorage();

  static String storageKeyFor({
    required String envOrigin,
    required String accountId,
  }) {
    final envDigest = sha256
        .convert(utf8.encode(envOrigin.trim().toLowerCase()))
        .toString()
        .substring(0, 12);
    final accountDigest = sha256
        .convert(utf8.encode(accountId.trim()))
        .toString()
        .substring(0, 24);
    return 'kc_ai_chat_v${schemaVersion}_${envDigest}_$accountDigest';
  }

  @override
  Future<List<AiChatMessage>> readMessages({
    required String envOrigin,
    required String accountId,
  }) async {
    if (accountId.trim().isEmpty) return const <AiChatMessage>[];
    final key = storageKeyFor(envOrigin: envOrigin, accountId: accountId);
    try {
      return await _queue.run(() async {
        try {
          final raw = await _storage.read(key: key);
          if (raw == null || raw.trim().isEmpty) {
            return const <AiChatMessage>[];
          }
          final decoded = jsonDecode(raw);
          if (decoded is! Map) {
            await _safeDelete(key);
            return const <AiChatMessage>[];
          }
          final map = Map<String, Object?>.from(decoded);
          if (map['version'] != schemaVersion || map['messages'] is! List) {
            await _safeDelete(key);
            return const <AiChatMessage>[];
          }
          final parsed = <AiChatMessage>[];
          for (final entry in map['messages']! as List) {
            if (entry is Map) {
              final msg = AiChatMessage.tryFromJson(
                Map<String, Object?>.from(entry),
              );
              if (msg != null) parsed.add(msg);
            }
          }
          return _pruneMessages(parsed, _clock());
        } on MissingPluginException {
          return _fallback.readMessages(
            envOrigin: envOrigin,
            accountId: accountId,
          );
        } on FormatException {
          await _safeDelete(key);
          return const <AiChatMessage>[];
        } on PlatformException {
          return const <AiChatMessage>[];
        }
      });
    } catch (_) {
      return const <AiChatMessage>[];
    }
  }

  @override
  Future<void> writeMessages({
    required String envOrigin,
    required String accountId,
    required List<AiChatMessage> messages,
  }) async {
    if (accountId.trim().isEmpty) return;
    final key = storageKeyFor(envOrigin: envOrigin, accountId: accountId);
    final now = _clock();
    final pruned = _pruneMessages(messages, now);
    final encoded = _encodeWithinLimit(pruned, now);
    try {
      await _queue.run(() async {
        try {
          if (encoded == null) {
            await _storage.delete(key: key);
          } else {
            await _storage.write(key: key, value: encoded);
          }
        } on MissingPluginException {
          await _fallback.writeMessages(
            envOrigin: envOrigin,
            accountId: accountId,
            messages: pruned,
          );
        } on PlatformException {
          // Kegagalan storage tidak boleh menyebabkan crash aplikasi.
        }
      });
    } catch (_) {
      // Abaikan kegagalan persistensi lokal non-fatal.
    }
  }

  @override
  Future<void> clearAccount({
    required String envOrigin,
    required String accountId,
  }) async {
    if (accountId.trim().isEmpty) return;
    final key = storageKeyFor(envOrigin: envOrigin, accountId: accountId);
    await _fallback.clearAccount(envOrigin: envOrigin, accountId: accountId);
    try {
      await _queue.run(() async {
        await _fallback.clearAccount(
          envOrigin: envOrigin,
          accountId: accountId,
        );
        await _safeDelete(key);
      }, finishCleanup: true);
    } catch (_) {
      // Best-effort cleanup; jangan crash proses logout.
    }
  }

  Future<void> _safeDelete(String key) async {
    try {
      await _storage.delete(key: key);
    } on MissingPluginException {
      // Memory-only fallback sudah dibersihkan.
    } on PlatformException {
      // Best-effort delete.
    }
  }

  String? _encodeWithinLimit(List<AiChatMessage> messages, DateTime now) {
    if (messages.isEmpty) return null;
    final window = List<AiChatMessage>.of(messages);
    while (window.isNotEmpty) {
      final payload = jsonEncode(<String, Object?>{
        'version': schemaVersion,
        'updated_at': now.toUtc().toIso8601String(),
        'messages': [for (final m in window) m.toJson()],
      });
      if (utf8.encode(payload).length <= maxPayloadBytes) {
        return payload;
      }
      window.removeAt(0);
    }
    return null;
  }
}

List<AiChatMessage> _pruneMessages(
  List<AiChatMessage> messages,
  DateTime nowUtc,
) {
  final cutoff = nowUtc.subtract(SecureKcAiChatStorage.retention);
  final recent = messages
      .where((m) => !m.createdAt.toUtc().isBefore(cutoff))
      .toList();
  if (recent.length <= SecureKcAiChatStorage.maxMessages) {
    return recent;
  }
  return recent.sublist(recent.length - SecureKcAiChatStorage.maxMessages);
}

final kcAiChatStorageProvider = Provider<KcAiChatStorage>(
  (ref) => SecureKcAiChatStorage(),
);

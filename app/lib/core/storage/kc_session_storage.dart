import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Kontrak penyimpanan sesi aman (tanpa menyimpannya ke preferensi plaintext).
abstract interface class KcSessionStorage {
  Future<KcStoredSession?> read();
  Future<void> write(KcStoredSession session);
  Future<void> clear();
}

/// Penyimpanan sesi aman dalam memori (digunakan pada pengujian dan fallback
/// aman ketika channel Keystore platform tidak tersedia).
class InMemoryKcSessionStorage implements KcSessionStorage {
  KcStoredSession? _session;

  @override
  Future<KcStoredSession?> read() async => _session;

  @override
  Future<void> write(KcStoredSession session) async {
    _session = session;
  }

  @override
  Future<void> clear() async {
    _session = null;
  }
}

/// Penyimpanan sesi melalui plugin secure storage platform.
class MethodChannelKcSessionStorage implements KcSessionStorage {
  final _storage = const FlutterSecureStorage();
  static const String storageKey = 'kc_auth_session_v1';

  final _fallback = InMemoryKcSessionStorage();

  @override
  Future<KcStoredSession?> read() async {
    try {
      final raw = await _storage.read(key: storageKey);
      if (raw == null || raw.trim().isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await clear();
        return null;
      }
      final session = KcStoredSession.fromJson(
        Map<String, Object?>.from(decoded),
      );
      await _fallback.write(session);
      return session;
    } on MissingPluginException {
      return _fallback.read();
    } on FormatException {
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(KcStoredSession session) async {
    await _fallback.write(session);
    try {
      await _storage.write(
        key: storageKey,
        value: jsonEncode(session.toJson()),
      );
    } on MissingPluginException {
      // Aman: tetap tersimpan di memori sesi aktif tanpa fallback plaintext.
    }
  }

  @override
  Future<void> clear() async {
    await _fallback.clear();
    try {
      await _storage.delete(key: storageKey);
    } on MissingPluginException {
      // Tidak ada plugin platform aktif.
    }
  }
}

final kcSessionStorageProvider = Provider<KcSessionStorage>(
  (ref) => MethodChannelKcSessionStorage(),
);

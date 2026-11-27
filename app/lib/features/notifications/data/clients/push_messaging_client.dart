import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

/// Status izin notifikasi Android 13+ (`POST_NOTIFICATIONS`) atau ketidaktersediaan runtime.
enum PushPermissionStatus { granted, denied, deniedPermanently, unavailable }

/// Boundary FCM Android non-secret (`REALTIME_PUSH_FINALIZATION.md`).
///
/// Aplikasi berinteraksi eksklusif melalui kontrak ini sehingga ketika
/// `google-services.json` atau runtime Firebase belum tersedia, sistem
/// melakukan degradasi aman (tanpa crash dan tanpa mengganggu alur pesanan/SSE).
abstract interface class PushMessagingClient {
  bool get isAvailable;

  /// Inisialisasi aman; mengembalikan `false` tanpa throw saat `google-services.json` belum ada.
  Future<bool> initializeSafely();

  Future<PushPermissionStatus> requestPermission();

  /// Mengambil token FCM registrasi (minimal 16 karakter) atau `null` jika tidak tersedia.
  Future<String?> getToken();

  Stream<String> get onTokenRefresh;

  Stream<IncomingPushMessage> get onForegroundMessage;

  Stream<IncomingPushMessage> get onMessageOpenedApp;

  Future<IncomingPushMessage?> getInitialMessage();

  Future<void> dispose();
}

/// Implementasi fallback aman non-secret default ketika Firebase/FCM belum
/// terkonfigurasi (`google-services.json` belum dipasang). Tidak pernah crash
/// dan selalu mengembalikan status degradasi aman.
class SafeFallbackPushMessagingClient implements PushMessagingClient {
  const SafeFallbackPushMessagingClient();

  @override
  bool get isAvailable => false;

  @override
  Future<bool> initializeSafely() async => false;

  @override
  Future<PushPermissionStatus> requestPermission() async =>
      PushPermissionStatus.unavailable;

  @override
  Future<String?> getToken() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream<String>.empty();

  @override
  Stream<IncomingPushMessage> get onForegroundMessage =>
      const Stream<IncomingPushMessage>.empty();

  @override
  Stream<IncomingPushMessage> get onMessageOpenedApp =>
      const Stream<IncomingPushMessage>.empty();

  @override
  Future<IncomingPushMessage?> getInitialMessage() async => null;

  @override
  Future<void> dispose() async {}
}

final pushMessagingClientProvider = Provider<PushMessagingClient>((ref) {
  const client = SafeFallbackPushMessagingClient();
  ref.onDispose(() {
    unawaited(client.dispose());
  });
  return client;
});

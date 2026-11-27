import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_messaging_client.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/realtime_sse_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/notifications/data/repositories/notifications_repository.dart';

const Object _sentinel = Object();

class RealtimeSyncState {
  const RealtimeSyncState({
    this.isConnected = false,
    this.lastSeq = 0,
    this.activeUserId,
    this.registeredDeviceId,
    this.registeredToken,
    this.pushAvailable = false,
    this.permissionStatus = PushPermissionStatus.unavailable,
    this.lastRefreshReason,
    this.errorMessage,
  });

  final bool isConnected;
  final int lastSeq;
  final String? activeUserId;
  final String? registeredDeviceId;
  final String? registeredToken;
  final bool pushAvailable;
  final PushPermissionStatus permissionStatus;
  final String? lastRefreshReason;
  final String? errorMessage;

  RealtimeSyncState copyWith({
    bool? isConnected,
    int? lastSeq,
    Object? activeUserId = _sentinel,
    Object? registeredDeviceId = _sentinel,
    Object? registeredToken = _sentinel,
    bool? pushAvailable,
    PushPermissionStatus? permissionStatus,
    Object? lastRefreshReason = _sentinel,
    Object? errorMessage = _sentinel,
  }) {
    return RealtimeSyncState(
      isConnected: isConnected ?? this.isConnected,
      lastSeq: lastSeq ?? this.lastSeq,
      activeUserId: identical(activeUserId, _sentinel)
          ? this.activeUserId
          : activeUserId as String?,
      registeredDeviceId: identical(registeredDeviceId, _sentinel)
          ? this.registeredDeviceId
          : registeredDeviceId as String?,
      registeredToken: identical(registeredToken, _sentinel)
          ? this.registeredToken
          : registeredToken as String?,
      pushAvailable: pushAvailable ?? this.pushAvailable,
      permissionStatus: permissionStatus ?? this.permissionStatus,
      lastRefreshReason: identical(lastRefreshReason, _sentinel)
          ? this.lastRefreshReason
          : lastRefreshReason as String?,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

/// Controller sinkronisasi Realtime SSE (`/v1/notifications/realtime/stream`)
/// & siklus hidup perangkat Push FCM (`R2`: login, token refresh, logout, ganti akun).
class RealtimeOrderSyncController extends Notifier<RealtimeSyncState> {
  StreamSubscription<RealtimeSseEvent>? _sseSub;
  StreamSubscription<String>? _tokenRefreshSub;
  String? _activeBearer;
  bool _hasConnectedOnce = false;

  @override
  RealtimeSyncState build() {
    ref.onDispose(_cancelStreams);
    return const RealtimeSyncState();
  }

  NotificationsRepository get _repo =>
      ref.read(notificationsRepositoryProvider);
  KcSseClient get _sseClient => ref.read(kcSseClientProvider);
  PushMessagingClient get _pushClient => ref.read(pushMessagingClientProvider);

  /// Memulai SSE stream + registrasi FCM untuk sesi Customer/Owner yang aktif.
  /// Admin (`ADMIN-005`) dan profil belum lengkap ditolak secara eksplisit.
  Future<void> startForSession({
    required AuthSessionDto session,
    required String deviceId,
    required Future<void> Function(String reason) onAuthoritativeRefresh,
  }) async {
    final account = session.account;
    if (!account.profileComplete || account.role == KcAccountRole.admin) {
      await _stopAndResetLocal();
      return;
    }

    // Skenario R2 (ganti akun): cabut registrasi akun sebelumnya bila berbeda user.
    if (state.activeUserId != null &&
        state.activeUserId != account.id &&
        _activeBearer != null) {
      await cleanupOnLogout(bearerToken: _activeBearer!);
    } else {
      await _cancelStreams();
    }

    _activeBearer = session.accessToken;
    _hasConnectedOnce = false;
    state = state.copyWith(
      activeUserId: account.id,
      registeredDeviceId: deviceId.trim(),
      errorMessage: null,
    );

    // 1. Inisialisasi & registrasi Push FCM secara aman (degradasi halus tanpa crash).
    await _setupPushRegistration(
      bearerToken: session.accessToken,
      deviceId: deviceId.trim(),
    );

    // 2. Buka SSE stream ke `/v1/notifications/realtime/stream`.
    _openSseStream(
      bearerToken: session.accessToken,
      onAuthoritativeRefresh: onAuthoritativeRefresh,
    );
  }

  /// Pulihkan koneksi SSE setelah jaringan kembali dan paksa refresh REST otoritatif.
  Future<void> reconnectAndRefresh({
    required Future<void> Function(String reason) onAuthoritativeRefresh,
  }) async {
    final bearer = _activeBearer;
    if (bearer == null || bearer.isEmpty || state.activeUserId == null) return;
    await _sseSub?.cancel();
    _sseSub = null;
    await onAuthoritativeRefresh('connection_recovered');
    state = state.copyWith(lastRefreshReason: 'connection_recovered');
    _openSseStream(
      bearerToken: bearer,
      onAuthoritativeRefresh: onAuthoritativeRefresh,
    );
  }

  /// Membersihkan stream, listener token, dan mencabut perangkat di server
  /// (`DELETE /v1/notifications/devices/<deviceId>`) saat logout atau ganti akun (R2).
  Future<void> cleanupOnLogout({String? bearerToken}) async {
    final tokenToUse = bearerToken ?? _activeBearer;
    final deviceId = state.registeredDeviceId;
    await _cancelStreams();

    if (tokenToUse != null &&
        tokenToUse.isNotEmpty &&
        deviceId != null &&
        deviceId.isNotEmpty) {
      try {
        await _repo.revokeDevice(bearerToken: tokenToUse, deviceId: deviceId);
      } on KcApiException {
        // Best-effort saat logout/offline: sesi lokal tetap dibersihkan total.
      }
    }

    _activeBearer = null;
    _hasConnectedOnce = false;
    state = const RealtimeSyncState();
  }

  Future<void> _setupPushRegistration({
    required String bearerToken,
    required String deviceId,
  }) async {
    bool available;
    try {
      available = await _pushClient.initializeSafely();
    } catch (_) {
      available = false;
    }

    if (!available) {
      state = state.copyWith(
        pushAvailable: false,
        permissionStatus: PushPermissionStatus.unavailable,
      );
      return;
    }

    final permission = await _pushClient.requestPermission();
    state = state.copyWith(pushAvailable: true, permissionStatus: permission);
    if (permission != PushPermissionStatus.granted) {
      return;
    }

    final initialToken = await _pushClient.getToken();
    if (initialToken != null && initialToken.trim().length >= 16) {
      await _registerTokenIfChanged(
        bearerToken: bearerToken,
        deviceId: deviceId,
        fcmToken: initialToken.trim(),
      );
    }

    _tokenRefreshSub = _pushClient.onTokenRefresh.listen((refreshedToken) {
      final clean = refreshedToken.trim();
      final currentBearer = _activeBearer;
      if (clean.length < 16 || currentBearer == null) return;
      unawaited(
        _registerTokenIfChanged(
          bearerToken: currentBearer,
          deviceId: deviceId,
          fcmToken: clean,
        ),
      );
    });
  }

  Future<void> _registerTokenIfChanged({
    required String bearerToken,
    required String deviceId,
    required String fcmToken,
  }) async {
    // Deduplikasi token identik agar tidak mengirim POST berulang.
    if (state.registeredToken == fcmToken &&
        state.registeredDeviceId == deviceId) {
      return;
    }
    try {
      await _repo.registerDevice(
        bearerToken: bearerToken,
        deviceId: deviceId,
        fcmToken: fcmToken,
      );
      state = state.copyWith(
        registeredDeviceId: deviceId,
        registeredToken: fcmToken,
      );
    } on KcApiException catch (error) {
      state = state.copyWith(errorMessage: error.safeUserMessage);
    }
  }

  void _openSseStream({
    required String bearerToken,
    required Future<void> Function(String reason) onAuthoritativeRefresh,
  }) {
    final stream = _sseClient.connect(
      bearerToken: bearerToken,
      afterSeq: state.lastSeq,
    );
    _sseSub = stream.listen(
      (event) {
        unawaited(_handleSseEvent(event, onAuthoritativeRefresh));
      },
      onError: (Object error) {
        state = state.copyWith(
          isConnected: false,
          errorMessage: error is KcApiException
              ? error.safeUserMessage
              : 'Koneksi realtime terputus.',
        );
      },
      onDone: () {
        state = state.copyWith(isConnected: false);
      },
    );
  }

  Future<void> _handleSseEvent(
    RealtimeSseEvent event,
    Future<void> Function(String reason) onAuthoritativeRefresh,
  ) async {
    switch (event.type) {
      case RealtimeSseEventType.connected:
        final serverLastSeq = (event.data['last_seq'] as num?)?.toInt();
        final isReconnect = _hasConnectedOnce;
        _hasConnectedOnce = true;
        state = state.copyWith(
          isConnected: true,
          lastSeq: serverLastSeq != null && serverLastSeq > state.lastSeq
              ? serverLastSeq
              : state.lastSeq,
          errorMessage: null,
        );
        if (isReconnect) {
          await onAuthoritativeRefresh('sse_reconnected');
          state = state.copyWith(lastRefreshReason: 'sse_reconnected');
        }
      case RealtimeSseEventType.orderSignal:
        final signal = event.signal;
        final nextSeq = signal != null && signal.seq > state.lastSeq
            ? signal.seq
            : state.lastSeq;
        state = state.copyWith(
          lastSeq: nextSeq,
          lastRefreshReason: 'order_signal',
        );
        // Sinyal SSE hanya wake-up trigger -> selalu refresh REST otoritatif.
        await onAuthoritativeRefresh('order_signal');
      case RealtimeSseEventType.topicRotated:
        state = state.copyWith(lastRefreshReason: 'topic_rotated');
        await onAuthoritativeRefresh('topic_rotated');
      case RealtimeSseEventType.sessionRevoked:
        await _stopAndResetLocal();
    }
  }

  Future<void> _stopAndResetLocal() async {
    await _cancelStreams();
    _activeBearer = null;
    _hasConnectedOnce = false;
    state = const RealtimeSyncState();
  }

  Future<void> _cancelStreams() async {
    await _sseSub?.cancel();
    _sseSub = null;
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
  }
}

final realtimeOrderSyncControllerProvider =
    NotifierProvider<RealtimeOrderSyncController, RealtimeSyncState>(
      RealtimeOrderSyncController.new,
    );

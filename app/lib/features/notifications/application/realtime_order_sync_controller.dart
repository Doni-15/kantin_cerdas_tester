import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/core/session/kc_auth_refresh_bridge.dart';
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
  int _streamGeneration = 0;
  void Function(String reason)? _onSessionRevoked;
  Future<void> Function(String reason)? _refreshOrders;
  int _connectionId = 0;
  bool _triedAuthRefresh = false;
  Timer? _retry;
  int _retrySeconds = 1;
  static const _pushTimeout = Duration(seconds: 5);
  String? _registeringDevice;
  Future<void> _deviceWork = Future.value();

  @override
  RealtimeSyncState build() {
    ref.onDispose(() {
      _streamGeneration++;
      stopStreamsImmediately();
    });
    return const RealtimeSyncState();
  }

  NotificationsRepository get _repo =>
      ref.read(notificationsRepositoryProvider);
  KcSseClient get _sseClient => ref.read(kcSseClientProvider);
  PushMessagingClient get _pushClient => ref.read(pushMessagingClientProvider);
  KcSessionEpoch get _sessionEpoch => ref.read(kcSessionEpochProvider);

  bool _isGenerationActive(int streamGen, int appEpoch) {
    return ref.mounted &&
        streamGen == _streamGeneration &&
        _sessionEpoch.isValid(appEpoch);
  }

  /// Memperbarui bearer token aktif setelah runtime access-token refresh
  /// tanpa membuka koneksi duplikat.
  void updateBearerToken(String nextBearerToken) {
    if (nextBearerToken.trim().isEmpty || state.activeUserId == null) return;
    if (_activeBearer == nextBearerToken.trim()) return;
    _activeBearer = nextBearerToken.trim();
    final refresh = _refreshOrders;
    if (refresh != null) {
      unawaited(reconnectAndRefresh(onAuthoritativeRefresh: refresh));
    }
  }

  /// Menghentikan SSE stream dan listener token secara instan & idempotent
  /// tanpa menunggu operasi jaringan.
  void stopStreamsImmediately() {
    _streamGeneration++;
    _retry?.cancel();
    _retrySeconds = 1;
    _triedAuthRefresh = false;
    final sseSub = _sseSub;
    _sseSub = null;
    if (sseSub != null) {
      unawaited(sseSub.cancel().catchError((Object _) {}));
    }
    final tokenSub = _tokenRefreshSub;
    _tokenRefreshSub = null;
    if (tokenSub != null) {
      unawaited(tokenSub.cancel().catchError((Object _) {}));
    }
    if (ref.mounted && state.isConnected) {
      state = state.copyWith(isConnected: false);
    }
  }

  /// Memulai SSE stream + registrasi FCM untuk sesi Customer/Owner yang aktif.
  /// Admin (`ADMIN-005`) dan profil belum lengkap ditolak secara eksplisit.
  Future<void> startForSession({
    required AuthSessionDto session,
    required String deviceId,
    required Future<void> Function(String reason) onAuthoritativeRefresh,
    void Function(String reason)? onSessionRevoked,
  }) async {
    final account = session.account;
    if (!account.profileComplete || account.role == KcAccountRole.admin) {
      await cleanupOnLogout();
      return;
    }

    final appEpoch = _sessionEpoch.current;
    if (_sessionEpoch.isTerminating) return;

    final cleanup =
        state.activeUserId != null && state.activeUserId != account.id
        ? cleanupOnLogout()
        : null;
    stopStreamsImmediately();
    final gen = _streamGeneration;
    if (cleanup != null) await cleanup;
    if (!_isGenerationActive(gen, appEpoch)) return;
    _refreshOrders = onAuthoritativeRefresh;
    _onSessionRevoked = onSessionRevoked;
    _activeBearer = session.accessToken;
    _hasConnectedOnce = false;
    state = state.copyWith(activeUserId: account.id, errorMessage: null);

    // 2. Buka SSE stream ke `/v1/notifications/realtime/stream`.
    _openSseStream(
      bearerToken: session.accessToken,
      streamGeneration: gen,
      appEpoch: appEpoch,
      onAuthoritativeRefresh: onAuthoritativeRefresh,
    );
    try {
      await _setupPushRegistration(
        bearerToken: session.accessToken,
        deviceId: deviceId.trim(),
        streamGeneration: gen,
        appEpoch: appEpoch,
      );
    } catch (_) {
      if (_isGenerationActive(gen, appEpoch)) {
        state = state.copyWith(
          errorMessage: 'Registrasi notifikasi belum berhasil.',
        );
      }
    }
  }

  /// Pulihkan koneksi SSE setelah jaringan kembali dan paksa refresh REST otoritatif.
  Future<void> reconnectAndRefresh({
    required Future<void> Function(String reason) onAuthoritativeRefresh,
  }) async {
    final bearer = _activeBearer;
    if (bearer == null || bearer.isEmpty || state.activeUserId == null) return;
    if (_sessionEpoch.isTerminating) return;
    final appEpoch = _sessionEpoch.current;
    final gen = _streamGeneration;
    final connection = ++_connectionId;
    _retry?.cancel();
    await _cancelSseOnly();
    if (!_isGenerationActive(gen, appEpoch)) return;

    if (connection != _connectionId) return;
    try {
      await onAuthoritativeRefresh('connection_recovered');
    } catch (_) {
      if (!_isGenerationActive(gen, appEpoch)) return;
      state = state.copyWith(errorMessage: 'Gagal menyinkronkan pesanan.');
    }
    if (connection != _connectionId) return;
    if (!_isGenerationActive(gen, appEpoch)) return;

    _hasConnectedOnce = false;
    state = state.copyWith(lastRefreshReason: 'connection_recovered');
    _openSseStream(
      bearerToken: _activeBearer ?? bearer,
      streamGeneration: gen,
      appEpoch: appEpoch,
      onAuthoritativeRefresh: onAuthoritativeRefresh,
    );
  }

  /// Membersihkan stream, listener token, dan mencabut perangkat di server
  /// (`DELETE /v1/notifications/devices/<deviceId>`) saat logout atau ganti akun (R2).
  ///
  /// Mengembalikan `true` jika tidak ada perangkat terdaftar atau pencabutan
  /// remote berhasil; `false` bila pencabutan remote gagal / timeout.
  Future<bool> cleanupOnLogout({
    String? bearerToken,
    Duration remoteTimeout = const Duration(seconds: 3),
    Future<void>? afterMarker,
  }) async {
    final tokenToUse = bearerToken ?? _activeBearer;
    final deviceId = state.registeredDeviceId ?? _registeringDevice;
    _resetLocal();

    // 2. Best-effort remote device revocation dengan batas waktu ketat.
    if (tokenToUse != null &&
        tokenToUse.isNotEmpty &&
        deviceId != null &&
        deviceId.isNotEmpty) {
      try {
        final repo = _repo;
        final work = _deviceWork.then((_) async {
          if (afterMarker != null) await afterMarker;
          final result = await repo
              .revokeDevice(bearerToken: tokenToUse, deviceId: deviceId)
              .timeout(remoteTimeout);
          return result.revoked;
        });
        _deviceWork = work.then<void>((_) {}, onError: (Object _) {});
        if (afterMarker != null) await afterMarker;
        return await work.timeout(remoteTimeout);
      } catch (_) {
        // Best-effort saat logout/offline: jangan menggagalkan pembersihan lokal,
        // tetapi laporkan false secara jujur kepada pemanggil.
        return false;
      }
    }
    return true;
  }

  Future<void> _setupPushRegistration({
    required String bearerToken,
    required String deviceId,
    required int streamGeneration,
    required int appEpoch,
  }) async {
    bool available;
    try {
      available = await _pushClient.initializeSafely().timeout(_pushTimeout);
    } catch (_) {
      available = false;
    }

    if (!_isGenerationActive(streamGeneration, appEpoch)) return;

    if (!available) {
      state = state.copyWith(
        pushAvailable: false,
        permissionStatus: PushPermissionStatus.unavailable,
      );
      return;
    }

    final permission = await _pushClient.requestPermission().timeout(
      _pushTimeout,
    );
    if (!_isGenerationActive(streamGeneration, appEpoch)) return;

    state = state.copyWith(pushAvailable: true, permissionStatus: permission);
    if (permission != PushPermissionStatus.granted) {
      return;
    }

    final initialToken = await _pushClient.getToken().timeout(_pushTimeout);
    if (!_isGenerationActive(streamGeneration, appEpoch)) return;

    if (initialToken != null && initialToken.trim().length >= 16) {
      await _registerTokenIfChanged(
        bearerToken: bearerToken,
        deviceId: deviceId,
        fcmToken: initialToken.trim(),
        streamGeneration: streamGeneration,
        appEpoch: appEpoch,
      );
    }

    if (!_isGenerationActive(streamGeneration, appEpoch)) return;

    _tokenRefreshSub = _pushClient.onTokenRefresh.listen(
      (refreshedToken) {
        if (!_isGenerationActive(streamGeneration, appEpoch)) return;
        final clean = refreshedToken.trim();
        final currentBearer = _activeBearer;
        if (clean.length < 16 || currentBearer == null) return;
        unawaited(
          _registerTokenIfChanged(
            bearerToken: currentBearer,
            deviceId: deviceId,
            fcmToken: clean,
            streamGeneration: streamGeneration,
            appEpoch: appEpoch,
          ),
        );
      },
      onError: (Object _) {
        if (_isGenerationActive(streamGeneration, appEpoch)) {
          state = state.copyWith(
            errorMessage: 'Pembaruan token notifikasi gagal.',
          );
        }
      },
    );
  }

  Future<void> _registerTokenIfChanged({
    required String bearerToken,
    required String deviceId,
    required String fcmToken,
    required int streamGeneration,
    required int appEpoch,
  }) async {
    if (!_isGenerationActive(streamGeneration, appEpoch)) return;
    final work = _deviceWork.then((_) async {
      if (!_isGenerationActive(streamGeneration, appEpoch) ||
          (state.registeredToken == fcmToken &&
              state.registeredDeviceId == deviceId)) {
        return;
      }
      _registeringDevice = deviceId;
      try {
        final registration = await _repo
            .registerDevice(
              bearerToken: _activeBearer ?? bearerToken,
              deviceId: deviceId,
              fcmToken: fcmToken,
            )
            .timeout(_pushTimeout);
        if (registration.deviceId != deviceId || !registration.isActive) {
          throw KcApiException.invalidResponse();
        }
        if (_isGenerationActive(streamGeneration, appEpoch)) {
          state = state.copyWith(
            registeredDeviceId: deviceId,
            registeredToken: fcmToken,
          );
        }
      } catch (error) {
        if (_isGenerationActive(streamGeneration, appEpoch)) {
          state = state.copyWith(
            errorMessage: error is KcApiException
                ? error.safeUserMessage
                : 'Registrasi notifikasi belum berhasil.',
          );
        }
      } finally {
        if (_isGenerationActive(streamGeneration, appEpoch)) {
          _registeringDevice = null;
        }
      }
    });
    _deviceWork = work;
    await work;
  }

  void _openSseStream({
    required String bearerToken,
    required int streamGeneration,
    required int appEpoch,
    required Future<void> Function(String reason) onAuthoritativeRefresh,
  }) {
    if (!_isGenerationActive(streamGeneration, appEpoch)) return;
    final connection = ++_connectionId;
    bool active() =>
        connection == _connectionId &&
        _isGenerationActive(streamGeneration, appEpoch);
    void scheduleReconnect() {
      if (!active()) return;
      _retry?.cancel();
      _retry = Timer(Duration(seconds: _retrySeconds), () {
        if (active()) {
          unawaited(
            reconnectAndRefresh(onAuthoritativeRefresh: onAuthoritativeRefresh),
          );
        }
      });
      _retrySeconds = (_retrySeconds * 2).clamp(1, 30);
    }

    var retryAllowed = true;
    try {
      final stream = _sseClient.connect(
        bearerToken: bearerToken,
        afterSeq: state.lastSeq,
      );
      _sseSub = stream.listen(
        (event) {
          if (!active()) return;
          unawaited(
            _handleSseEvent(
              event,
              streamGeneration: streamGeneration,
              appEpoch: appEpoch,
              onAuthoritativeRefresh: onAuthoritativeRefresh,
            ).catchError((Object _) {
              if (active()) {
                state = state.copyWith(
                  errorMessage: 'Gagal menyinkronkan pesanan.',
                );
              }
            }),
          );
        },
        onError: (Object error) {
          if (!active()) return;
          if (error is KcApiException && error.isUnauthorized) {
            retryAllowed = false;
            final bridge = ref.read(kcAuthRefreshBridgeProvider);
            Future<void> recoverBearer() async {
              if (_triedAuthRefresh) {
                await bridge.sessionRejected?.call(bearerToken, appEpoch);
                return;
              }
              _triedAuthRefresh = true;
              try {
                final fresh = await bridge.refreshOnUnauthorized(
                  failedBearerToken: bearerToken,
                  expectedEpoch: appEpoch,
                );
                if (fresh != null && active()) {
                  _activeBearer = fresh;
                  await reconnectAndRefresh(
                    onAuthoritativeRefresh: onAuthoritativeRefresh,
                  );
                }
              } catch (error) {
                if (!active()) return;
                _triedAuthRefresh = false;
                state = state.copyWith(
                  errorMessage: error is KcApiException
                      ? error.safeUserMessage
                      : 'Gagal memperbarui sesi realtime.',
                );
                scheduleReconnect();
              }
            }

            unawaited(recoverBearer());
          }
          state = state.copyWith(
            isConnected: false,
            errorMessage: error is KcApiException
                ? error.safeUserMessage
                : 'Koneksi realtime terputus.',
          );
        },
        onDone: () {
          if (!active()) return;
          state = state.copyWith(isConnected: false);
          if (retryAllowed) scheduleReconnect();
        },
      );
    } catch (_) {
      scheduleReconnect();
      if (active()) {
        state = state.copyWith(
          isConnected: false,
          errorMessage: 'Koneksi realtime terputus.',
        );
      }
    }
  }

  Future<void> _handleSseEvent(
    RealtimeSseEvent event, {
    required int streamGeneration,
    required int appEpoch,
    required Future<void> Function(String reason) onAuthoritativeRefresh,
  }) async {
    if (!_isGenerationActive(streamGeneration, appEpoch)) return;

    switch (event.type) {
      case RealtimeSseEventType.connected:
        _retrySeconds = 1;
        _triedAuthRefresh = false;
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
          if (!_isGenerationActive(streamGeneration, appEpoch)) return;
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
        final callback = _onSessionRevoked;
        unawaited(cleanupOnLogout());
        callback?.call('session_revoked');
    }
  }

  void _resetLocal() {
    stopStreamsImmediately();
    _refreshOrders = null;
    _registeringDevice = null;
    _onSessionRevoked = null;
    _activeBearer = null;
    _hasConnectedOnce = false;
    if (ref.mounted) {
      state = const RealtimeSyncState();
    }
  }

  Future<void> _cancelSseOnly() async {
    final sseSub = _sseSub;
    _sseSub = null;
    if (sseSub != null) {
      try {
        await sseSub.cancel().timeout(_pushTimeout);
      } catch (_) {
        // Idempotent teardown.
      }
    }
  }
}

final realtimeOrderSyncControllerProvider =
    NotifierProvider<RealtimeOrderSyncController, RealtimeSyncState>(
      RealtimeOrderSyncController.new,
    );

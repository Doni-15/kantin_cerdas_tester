import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

/// Kontrak repository Realtime & Push sesuai endpoint `/v1/notifications/*`.
abstract interface class NotificationsRepository {
  Future<NotificationsStatusDto> getStatus({required String bearerToken});

  Future<PushDeviceRegistrationDto> registerDevice({
    required String bearerToken,
    required String deviceId,
    required String fcmToken,
    String platform = 'android',
  });

  Future<PushDeviceRevocationDto> revokeDevice({
    required String bearerToken,
    required String deviceId,
    String? bindingId,
  });

  Future<RealtimeChannelGrantDto> getChannelGrant({
    required String bearerToken,
  });

  Future<RealtimeSignalsPageDto> pollSignals({
    required String bearerToken,
    int afterSeq = 0,
    int limit = 50,
  });
}

class HttpNotificationsRepository implements NotificationsRepository {
  const HttpNotificationsRepository(this._client);

  final KcHttpClient _client;

  @override
  Future<NotificationsStatusDto> getStatus({
    required String bearerToken,
  }) async {
    return NotificationsStatusDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/notifications/status',
          bearerToken: bearerToken,
        ),
      ),
    );
  }

  @override
  Future<PushDeviceRegistrationDto> registerDevice({
    required String bearerToken,
    required String deviceId,
    required String fcmToken,
    String platform = 'android',
  }) async {
    return PushDeviceRegistrationDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/notifications/devices',
          timeoutOverride: const Duration(seconds: 4),
          bearerToken: bearerToken,
          body: <String, Object?>{
            'device_id': deviceId.trim(),
            'fcm_token': fcmToken.trim(),
            'platform': platform.trim().toLowerCase(),
          },
        ),
      ),
    );
  }

  static const Duration _revokeTimeout = Duration(seconds: 3);

  @override
  Future<PushDeviceRevocationDto> revokeDevice({
    required String bearerToken,
    required String deviceId,
    String? bindingId,
  }) async {
    final encodedId = Uri.encodeComponent(deviceId.trim());
    // Default server `rotate_topic=true` agar topik realtime ikut dirotasi saat logout (R2).
    return PushDeviceRevocationDto.fromJson(
      _requireMap(
        await _client.deleteJson(
          '/notifications/devices/$encodedId',
          bearerToken: bearerToken,
          timeoutOverride: _revokeTimeout,
          queryParameters: bindingId == null ? null : {'binding_id': bindingId},
        ),
      ),
    );
  }

  @override
  Future<RealtimeChannelGrantDto> getChannelGrant({
    required String bearerToken,
  }) async {
    return RealtimeChannelGrantDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/notifications/realtime/grant',
          bearerToken: bearerToken,
        ),
      ),
    );
  }

  @override
  Future<RealtimeSignalsPageDto> pollSignals({
    required String bearerToken,
    int afterSeq = 0,
    int limit = 50,
  }) async {
    return RealtimeSignalsPageDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/notifications/realtime/signals',
          bearerToken: bearerToken,
          queryParameters: <String, String>{
            'after_seq': '$afterSeq',
            'limit': '$limit',
          },
        ),
      ),
    );
  }

  Map<String, Object?> _requireMap(Object? data) {
    if (data is Map) return Map<String, Object?>.from(data);
    throw KcApiException.invalidResponse();
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => HttpNotificationsRepository(ref.watch(kcHttpClientProvider)),
);

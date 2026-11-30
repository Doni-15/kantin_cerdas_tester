import 'package:kantin_cerdas_backend/src/modules/notifications/domain/notification_models.dart';

/// Data-only FCM HTTP v1 payload for the seven ORDER-017A events.
class FcmMessagePayload {
  const FcmMessagePayload._({required this.token, required this.data});

  static const deliveryTtl = Duration(minutes: 2);
  static final _uuid = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

  final String token;
  final Map<String, String> data;

  static FcmMessagePayload? tryBuild(
    PendingPushDelivery delivery, {
    DateTime? now,
  }) {
    final eventType = PushEventType.tryParse(delivery.eventType);
    final recipientRole = PushRecipientRole.tryParse(delivery.recipientRole);
    final bindingId = delivery.bindingId;
    if (eventType == null ||
        recipientRole == null ||
        eventType.expectedRecipientRole != recipientRole ||
        bindingId == null ||
        !_uuid.hasMatch(bindingId)) {
      return null;
    }

    final expiresAt = (now ?? DateTime.now()).toUtc().add(deliveryTtl);
    return FcmMessagePayload._(
      token: delivery.fcmToken,
      data: Map.unmodifiable({
        'binding_id': bindingId,
        'event_id': delivery.notificationEventId,
        'event_type': eventType.wireValue,
        'order_id': delivery.orderId,
        'recipient_role': recipientRole.wireValue,
        'expires_at': expiresAt.toIso8601String(),
      }),
    );
  }

  Map<String, Object?> toFcmV1RequestBody() => {
    'message': {
      'token': token,
      'data': data,
      'android': {'priority': 'HIGH', 'ttl': '${deliveryTtl.inSeconds}s'},
    },
  };
}

abstract interface class FcmTransport {
  bool get isLiveEnabled;

  Future<FcmSendResult> send(FcmMessagePayload payload);

  void close();
}

/// Safe default when FCM_ENABLED=false: never makes external HTTP calls.
class DisabledFcmTransport implements FcmTransport {
  const DisabledFcmTransport();

  @override
  bool get isLiveEnabled => false;

  @override
  Future<FcmSendResult> send(FcmMessagePayload payload) async =>
      const FcmSendResult.skipped('FCM_DISABLED');

  @override
  void close() {}
}

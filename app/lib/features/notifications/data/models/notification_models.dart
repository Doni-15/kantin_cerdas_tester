import 'dart:convert';

/// Ketat 7 event push `ORDER-017A` (`FINAL · LOCKED`).
/// `selesai`, `gagal_diambil`, dan seluruh aktivitas Admin sengaja dikecualikan.
enum KcPushEventType {
  orderCreated('order_created', KcPushRecipientRole.owner),
  orderCancelled('order_cancelled', KcPushRecipientRole.owner),
  orderAccepted('order_accepted', KcPushRecipientRole.customer),
  orderRejected('order_rejected', KcPushRecipientRole.customer),
  orderReady('order_ready', KcPushRecipientRole.customer),
  orderFailedFulfill('order_failed_fulfill', KcPushRecipientRole.customer),
  orderNotPickedUp('order_not_picked_up', KcPushRecipientRole.customer);

  const KcPushEventType(this.wireValue, this.expectedRecipientRole);

  final String wireValue;
  final KcPushRecipientRole expectedRecipientRole;

  static KcPushEventType? tryParse(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.wireValue == normalized) return value;
    }
    return null;
  }
}

enum KcPushRecipientRole {
  customer('customer'),
  owner('owner');

  const KcPushRecipientRole(this.wireValue);

  final String wireValue;

  static KcPushRecipientRole? tryParse(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.wireValue == normalized) return value;
    }
    return null;
  }
}

/// Snapshot status kesiapan Realtime & Push dari `GET /v1/notifications/status`.
class NotificationsStatusDto {
  const NotificationsStatusDto({
    required this.fcmEnabled,
    required this.fcmConfigured,
    required this.supabaseBroadcastEnabled,
    required this.realtimeStreamAvailable,
  });

  factory NotificationsStatusDto.fromJson(Map<String, Object?> json) {
    return NotificationsStatusDto(
      fcmEnabled: json['fcm_enabled'] == true,
      fcmConfigured: json['fcm_configured'] == true,
      supabaseBroadcastEnabled: json['supabase_broadcast_enabled'] == true,
      realtimeStreamAvailable: json['realtime_stream_available'] == true,
    );
  }

  final bool fcmEnabled;
  final bool fcmConfigured;
  final bool supabaseBroadcastEnabled;
  final bool realtimeStreamAvailable;
}

/// Respons registrasi perangkat dari `POST /v1/notifications/devices`.
class PushDeviceRegistrationDto {
  const PushDeviceRegistrationDto({
    required this.id,
    required this.deviceId,
    required this.platform,
    required this.isActive,
    required this.updatedAt,
    this.bindingId,
  });

  factory PushDeviceRegistrationDto.fromJson(Map<String, Object?> json) {
    return PushDeviceRegistrationDto(
      id: _optStr(json, 'id') ?? '',
      deviceId: _optStr(json, 'device_id') ?? '',
      platform: _optStr(json, 'platform') ?? 'android',
      isActive: json['is_active'] == true,
      updatedAt: _optDate(json, 'updated_at') ?? _epochUtc,
      bindingId: _optStr(json, 'binding_id'),
    );
  }

  final String id;
  final String deviceId;
  final String platform;
  final bool isActive;
  final DateTime updatedAt;
  final String? bindingId;
}

/// Respons pencabutan perangkat dari `DELETE /v1/notifications/devices/<deviceId>`.
class PushDeviceRevocationDto {
  const PushDeviceRevocationDto({
    required this.deviceId,
    required this.revoked,
    required this.topicsRotated,
  });

  factory PushDeviceRevocationDto.fromJson(Map<String, Object?> json) {
    return PushDeviceRevocationDto(
      deviceId: _optStr(json, 'device_id') ?? '',
      revoked: json['revoked'] == true,
      topicsRotated: json['topics_rotated'] == true,
    );
  }

  final String deviceId;
  final bool revoked;
  final bool topicsRotated;
}

/// Grant topik privat dari `GET /v1/notifications/realtime/grant`.
class RealtimeChannelGrantDto {
  const RealtimeChannelGrantDto({
    required this.role,
    required this.customerTopic,
    required this.customerEpoch,
    required this.lastSeq,
    this.stallId,
    this.stallTopic,
    this.stallEpoch,
  });

  factory RealtimeChannelGrantDto.fromJson(Map<String, Object?> json) {
    return RealtimeChannelGrantDto(
      role: _optStr(json, 'role') ?? 'customer',
      customerTopic: _optStr(json, 'customer_topic') ?? '',
      customerEpoch: _optInt(json, 'customer_epoch') ?? 1,
      stallId: _optStr(json, 'stall_id'),
      stallTopic: _optStr(json, 'stall_topic'),
      stallEpoch: _optInt(json, 'stall_epoch'),
      lastSeq: _optInt(json, 'last_seq') ?? 0,
    );
  }

  final String role;
  final String customerTopic;
  final int customerEpoch;
  final String? stallId;
  final String? stallTopic;
  final int? stallEpoch;
  final int lastSeq;
}

/// Sinyal pesanan minimal non-sensitif (`RT-TECH-003`).
/// HANYA berfungsi sebagai wake-up trigger untuk memicu refresh REST otoritatif.
class RealtimeOrderSignalDto {
  const RealtimeOrderSignalDto({
    required this.seq,
    required this.eventId,
    required this.orderId,
    required this.stallId,
    required this.toStatus,
    required this.audienceScope,
    required this.createdAt,
  });

  factory RealtimeOrderSignalDto.fromJson(Map<String, Object?> json) {
    return RealtimeOrderSignalDto(
      seq: _optInt(json, 'seq') ?? 0,
      eventId: _optStr(json, 'event_id') ?? '',
      orderId: _optStr(json, 'order_id') ?? '',
      stallId: _optStr(json, 'stall_id') ?? '',
      toStatus: _optStr(json, 'to_status') ?? '',
      audienceScope: _optStr(json, 'audience_scope') ?? 'customer',
      createdAt: _optDate(json, 'created_at') ?? _epochUtc,
    );
  }

  final int seq;
  final String eventId;
  final String orderId;
  final String stallId;
  final String toStatus;
  final String audienceScope;
  final DateTime createdAt;
}

/// Halaman sinyal catch-up dari `GET /v1/notifications/realtime/signals`.
class RealtimeSignalsPageDto {
  const RealtimeSignalsPageDto({
    required this.items,
    required this.lastSeq,
    required this.customerEpoch,
    this.stallEpoch,
  });

  factory RealtimeSignalsPageDto.fromJson(Map<String, Object?> json) {
    final raw = json['items'];
    final items = <RealtimeOrderSignalDto>[
      if (raw is List)
        for (final entry in raw)
          if (entry is Map)
            RealtimeOrderSignalDto.fromJson(Map<String, Object?>.from(entry)),
    ];
    return RealtimeSignalsPageDto(
      items: items,
      lastSeq: _optInt(json, 'last_seq') ?? 0,
      customerEpoch: _optInt(json, 'customer_epoch') ?? 1,
      stallEpoch: _optInt(json, 'stall_epoch'),
    );
  }

  final List<RealtimeOrderSignalDto> items;
  final int lastSeq;
  final int customerEpoch;
  final int? stallEpoch;
}

enum RealtimeSseEventType {
  connected,
  orderSignal,
  topicRotated,
  sessionRevoked,
}

/// Event SSE terstruktur dari `GET /v1/notifications/realtime/stream`.
class RealtimeSseEvent {
  const RealtimeSseEvent({
    required this.type,
    required this.data,
    this.id,
    this.signal,
  });

  final RealtimeSseEventType type;
  final Map<String, Object?> data;
  final int? id;
  final RealtimeOrderSignalDto? signal;

  static RealtimeSseEvent? tryFromFrame({
    required String eventName,
    required String rawData,
    String? rawId,
  }) {
    final decoded = _tryDecodeMap(rawData);
    if (decoded == null) return null;
    final parsedId = rawId == null ? null : int.tryParse(rawId.trim());

    return switch (eventName.trim()) {
      'connected' => RealtimeSseEvent(
        type: RealtimeSseEventType.connected,
        data: decoded,
        id: parsedId,
      ),
      'order_signal' => RealtimeSseEvent(
        type: RealtimeSseEventType.orderSignal,
        data: decoded,
        id: parsedId,
        signal: RealtimeOrderSignalDto.fromJson(decoded),
      ),
      'topic_rotated' => RealtimeSseEvent(
        type: RealtimeSseEventType.topicRotated,
        data: decoded,
        id: parsedId,
      ),
      'session_revoked' => RealtimeSseEvent(
        type: RealtimeSseEventType.sessionRevoked,
        data: decoded,
        id: parsedId,
      ),
      _ => null,
    };
  }

  static Map<String, Object?>? _tryDecodeMap(String raw) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is Map) return Map<String, Object?>.from(parsed);
    } on FormatException {
      return null;
    }
    return null;
  }
}

enum PushMessageOrigin { foreground, backgroundTap, coldStartTap }

/// Payload push masuk non-sensitif (berasal dari FCM `data` payload `FcmMessagePayload`).
class IncomingPushMessage {
  const IncomingPushMessage({
    required this.eventId,
    required this.eventTypeRaw,
    required this.orderId,
    required this.recipientRoleRaw,
    required this.origin,
    this.orderNumber = '',
    this.title = '',
    this.body = '',
    this.bindingId,
    this.expiresAt,
  });

  factory IncomingPushMessage.fromDataMap(
    Map<String, Object?> data, {
    required PushMessageOrigin origin,
    String title = '',
    String body = '',
  }) {
    return IncomingPushMessage(
      eventId: (data['event_id']?.toString() ?? '').trim(),
      eventTypeRaw: (data['event_type']?.toString() ?? '').trim(),
      orderId: (data['order_id']?.toString() ?? '').trim(),
      orderNumber: (data['order_number']?.toString() ?? '').trim(),
      recipientRoleRaw: (data['recipient_role']?.toString() ?? '').trim(),
      title: title.trim(),
      body: body.trim(),
      origin: origin,
      bindingId: _optStr(data, 'binding_id'),
      expiresAt: _optDate(data, 'expires_at'),
    );
  }

  final String eventId;
  final String eventTypeRaw;
  final String orderId;
  final String orderNumber;
  final String recipientRoleRaw;
  final String title;
  final String body;
  final PushMessageOrigin origin;
  final String? bindingId;
  final DateTime? expiresAt;

  IncomingPushMessage asTap() => IncomingPushMessage(
    eventId: eventId,
    eventTypeRaw: eventTypeRaw,
    orderId: orderId,
    recipientRoleRaw: recipientRoleRaw,
    origin: PushMessageOrigin.backgroundTap,
    bindingId: bindingId,
    expiresAt: expiresAt,
  );
}

final DateTime _epochUtc = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

String? _optStr(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _optInt(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw);
  return null;
}

DateTime? _optDate(Map<String, Object?> json, String key) {
  final raw = _optStr(json, key);
  if (raw == null) return null;
  return DateTime.tryParse(raw)?.toUtc();
}

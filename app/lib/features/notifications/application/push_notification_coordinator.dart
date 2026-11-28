import 'dart:collection';

import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

enum PushDestinationRoute { customerOrderDetail, ownerOrderDetail }

enum PushRejectionReason {
  unauthenticated,
  profileIncomplete,
  adminForbidden,
  invalidPayload,
  unsupportedEvent,
  roleMismatch,
  roleEscalationDenied,
  duplicateEvent,
}

class AuthorizedPushDestination {
  const AuthorizedPushDestination({
    required this.route,
    required this.orderId,
    required this.eventId,
    required this.eventType,
    this.orderNumber = '',
  });

  final PushDestinationRoute route;
  final String orderId;
  final String eventId;
  final KcPushEventType eventType;
  final String orderNumber;
}

class PushAuthorizationDecision {
  const PushAuthorizationDecision._({this.destination, this.rejectionReason});

  const PushAuthorizationDecision.authorized(AuthorizedPushDestination dest)
    : this._(destination: dest);

  const PushAuthorizationDecision.rejected(PushRejectionReason reason)
    : this._(rejectionReason: reason);

  final AuthorizedPushDestination? destination;
  final PushRejectionReason? rejectionReason;

  bool get isAuthorized => destination != null;
}

/// Gerbang otorisasi ketat untuk navigasi tap notifikasi (`ORDER-017A`, `ADMIN-005`).
///
/// Menolak:
/// 1. Pengguna belum terautentikasi (`account == null`).
/// 2. Profil pengguna belum lengkap (`!account.profileComplete`).
/// 3. Role Admin (`ADMIN-005`: tidak menerima push/detail pesanan).
/// 4. Payload tidak valid atau event di luar 7 event `ORDER-017A` (mis. `selesai`, `gagal_diambil`).
/// 5. Ketidakcocokan `recipient_role` terhadap `event_type`.
/// 6. Eskalasi role `Customer -> Owner` (Customer mencoba membuka detail pesanan Owner).
PushAuthorizationDecision resolveAuthorizedPushDestination({
  required IncomingPushMessage message,
  required AuthAccountDto? account,
}) {
  if (account == null) {
    return const PushAuthorizationDecision.rejected(
      PushRejectionReason.unauthenticated,
    );
  }
  if (!account.profileComplete) {
    return const PushAuthorizationDecision.rejected(
      PushRejectionReason.profileIncomplete,
    );
  }
  if (account.role == KcAccountRole.admin) {
    return const PushAuthorizationDecision.rejected(
      PushRejectionReason.adminForbidden,
    );
  }
  if (message.eventId.isEmpty || message.orderId.isEmpty) {
    return const PushAuthorizationDecision.rejected(
      PushRejectionReason.invalidPayload,
    );
  }

  final eventType = KcPushEventType.tryParse(message.eventTypeRaw);
  if (eventType == null) {
    return const PushAuthorizationDecision.rejected(
      PushRejectionReason.unsupportedEvent,
    );
  }

  final recipientRole = KcPushRecipientRole.tryParse(message.recipientRoleRaw);
  if (recipientRole == null ||
      recipientRole != eventType.expectedRecipientRole) {
    return const PushAuthorizationDecision.rejected(
      PushRejectionReason.roleMismatch,
    );
  }

  // Blokir eskalasi Customer -> Owner!
  if (recipientRole == KcPushRecipientRole.owner &&
      account.role != KcAccountRole.owner) {
    return const PushAuthorizationDecision.rejected(
      PushRejectionReason.roleEscalationDenied,
    );
  }

  final route = recipientRole == KcPushRecipientRole.owner
      ? PushDestinationRoute.ownerOrderDetail
      : PushDestinationRoute.customerOrderDetail;

  return PushAuthorizationDecision.authorized(
    AuthorizedPushDestination(
      route: route,
      orderId: message.orderId,
      eventId: message.eventId,
      eventType: eventType,
      orderNumber: message.orderNumber,
    ),
  );
}

/// Koordinator notifikasi (foreground, background tap, cold-start tap)
/// dengan deduplikasi `event_id` terbatas dan refresh REST otoritatif.
class PushNotificationCoordinator {
  PushNotificationCoordinator({
    required this.onAuthoritativeRefresh,
    required this.onNavigateToDestination,
    this.onForegroundBanner,
    this.maxTrackedEvents = 200,
  });

  final Future<void> Function(String reason) onAuthoritativeRefresh;
  final void Function(AuthorizedPushDestination destination)
  onNavigateToDestination;
  final void Function(
    IncomingPushMessage message,
    AuthorizedPushDestination destination,
  )?
  onForegroundBanner;
  final int maxTrackedEvents;

  final LinkedHashSet<String> _handledEventIds = LinkedHashSet<String>();

  int _generation = 0;

  void clearDeduplicationCache() {
    _generation++;
    _handledEventIds.clear();
  }

  Future<PushAuthorizationDecision> handleIncoming({
    required IncomingPushMessage message,
    required AuthAccountDto? account,
  }) async {
    final decision = resolveAuthorizedPushDestination(
      message: message,
      account: account,
    );
    if (!decision.isAuthorized) {
      return decision;
    }

    final dest = decision.destination!;
    if (_handledEventIds.contains(dest.eventId)) {
      return const PushAuthorizationDecision.rejected(
        PushRejectionReason.duplicateEvent,
      );
    }

    _recordEventId(dest.eventId);

    // Jangan pernah percaya payload push sebagai sumber kebenaran status:
    // selalu picu refresh REST otoritatif dari server.
    final generation = _generation;
    await onAuthoritativeRefresh('push:${dest.eventType.wireValue}');

    if (generation != _generation) {
      return const PushAuthorizationDecision.rejected(
        PushRejectionReason.unauthenticated,
      );
    }

    switch (message.origin) {
      case PushMessageOrigin.foreground:
        onForegroundBanner?.call(message, dest);
      case PushMessageOrigin.backgroundTap || PushMessageOrigin.coldStartTap:
        onNavigateToDestination(dest);
    }

    return decision;
  }

  void _recordEventId(String eventId) {
    _handledEventIds.add(eventId);
    while (_handledEventIds.length > maxTrackedEvents) {
      _handledEventIds.remove(_handledEventIds.first);
    }
  }
}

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
  resourceAccessDenied,
  staleRegistration,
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
    this.canAccessDestination,
    this.isCurrentMessage,
    this.claimForeground,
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
  final Future<bool> Function(AuthorizedPushDestination)? canAccessDestination;
  final bool Function(IncomingPushMessage)? isCurrentMessage;
  final Future<bool> Function(IncomingPushMessage)? claimForeground;

  final _handledEvents = <(String, bool)>{};

  int _generation = 0;

  void clearDeduplicationCache() {
    _generation++;
    _handledEvents.clear();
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
    final generation = _generation;
    bool current() =>
        generation == _generation && (isCurrentMessage?.call(message) ?? true);
    if (!current()) {
      return const PushAuthorizationDecision.rejected(
        PushRejectionReason.staleRegistration,
      );
    }
    final key = (dest.eventId, message.origin != PushMessageOrigin.foreground);
    if (!_handledEvents.add(key)) {
      return const PushAuthorizationDecision.rejected(
        PushRejectionReason.duplicateEvent,
      );
    }
    while (_handledEvents.length > maxTrackedEvents) {
      _handledEvents.remove(_handledEvents.first);
    }

    // Jangan pernah percaya payload push sebagai sumber kebenaran status:
    // selalu picu refresh REST otoritatif dari server.
    try {
      final canAccess = canAccessDestination;
      if (canAccess != null && !await canAccess(dest)) {
        if (generation == _generation) _handledEvents.remove(key);
        return const PushAuthorizationDecision.rejected(
          PushRejectionReason.resourceAccessDenied,
        );
      }
      final claim = claimForeground;
      if (current() &&
          message.origin == PushMessageOrigin.foreground &&
          claim != null &&
          !await claim(message)) {
        return const PushAuthorizationDecision.rejected(
          PushRejectionReason.duplicateEvent,
        );
      }
      if (current()) {
        await onAuthoritativeRefresh('push:${dest.eventType.wireValue}');
      }
    } catch (_) {
      if (generation == _generation) _handledEvents.remove(key);
      return const PushAuthorizationDecision.rejected(
        PushRejectionReason.resourceAccessDenied,
      );
    }

    if (!current()) {
      return const PushAuthorizationDecision.rejected(
        PushRejectionReason.staleRegistration,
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
}

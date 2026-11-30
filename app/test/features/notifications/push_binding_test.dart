import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/notifications/application/push_notification_coordinator.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

const _customer = AuthAccountDto(
  id: 'new-account',
  email: 'qa@example.test',
  displayName: 'QA',
  role: KcAccountRole.customer,
  hasPhoto: false,
  canManageCredentials: true,
  profileComplete: true,
);

IncomingPushMessage _message(String binding, PushMessageOrigin origin) =>
    IncomingPushMessage.fromDataMap({
      'event_id': 'event-1',
      'event_type': 'order_ready',
      'order_id': 'order-1',
      'recipient_role': 'customer',
      'binding_id': binding,
      'expires_at': '2100-01-01T00:00:00Z',
    }, origin: origin);

void main() {
  test(
    'background delivery already recorded prevents a foreground banner and refresh',
    () async {
      final effects = <String>[];
      final coordinator = PushNotificationCoordinator(
        isCurrentMessage: (_) => true,
        canAccessDestination: (_) async => true,
        claimForeground: (_) async => false,
        onAuthoritativeRefresh: (_) async => effects.add('refresh'),
        onNavigateToDestination: (_) => effects.add('navigate'),
        onForegroundBanner: (_, _) => effects.add('banner'),
      );
      expect(
        (await coordinator.handleIncoming(
          message: _message('active', PushMessageOrigin.foreground),
          account: _customer,
        )).rejectionReason,
        PushRejectionReason.duplicateEvent,
      );
      expect(effects, isEmpty);
    },
  );

  test(
    'delayed message from prior binding never authorizes or refreshes',
    () async {
      var checks = 0;
      var effects = 0;
      final coordinator = PushNotificationCoordinator(
        isCurrentMessage: (message) => message.bindingId == 'current',
        canAccessDestination: (_) async {
          checks++;
          return true;
        },
        onAuthoritativeRefresh: (_) async => effects++,
        onNavigateToDestination: (_) => effects++,
        onForegroundBanner: (_, _) => effects++,
      );
      for (final origin in PushMessageOrigin.values) {
        final result = await coordinator.handleIncoming(
          message: _message('old-binding', origin),
          account: _customer,
        );
        expect(result.rejectionReason, PushRejectionReason.staleRegistration);
      }
      expect(checks, 0);
      expect(effects, 0);
    },
  );

  test(
    'an order authorization that finishes after switch cannot update new session',
    () async {
      final access = Completer<bool>();
      var registered = 'first';
      var effects = 0;
      final coordinator = PushNotificationCoordinator(
        isCurrentMessage: (message) => message.bindingId == registered,
        canAccessDestination: (_) => access.future,
        onAuthoritativeRefresh: (_) async => effects++,
        onNavigateToDestination: (_) => effects++,
      );
      final pending = coordinator.handleIncoming(
        message: _message('first', PushMessageOrigin.coldStartTap),
        account: _customer,
      );
      registered = 'next';
      coordinator.clearDeduplicationCache();
      access.complete(true);
      expect(
        (await pending).rejectionReason,
        PushRejectionReason.staleRegistration,
      );
      expect(effects, 0);
    },
  );

  test(
    'foreground and tap independently authorize resource and deduplicate',
    () async {
      var accessAllowed = false;
      var checked = 0;
      final effects = <String>[];
      final coordinator = PushNotificationCoordinator(
        isCurrentMessage: (message) => message.bindingId == 'live-binding',
        canAccessDestination: (destination) async {
          checked++;
          expect(destination.orderId, 'order-1');
          return accessAllowed;
        },
        onAuthoritativeRefresh: (_) async => effects.add('refresh'),
        onNavigateToDestination: (_) => effects.add('navigate'),
        onForegroundBanner: (_, _) => effects.add('banner'),
      );
      final foreground = _message('live-binding', PushMessageOrigin.foreground);
      expect(
        (await coordinator.handleIncoming(
          message: foreground,
          account: _customer,
        )).rejectionReason,
        PushRejectionReason.resourceAccessDenied,
      );
      expect(effects, isEmpty);
      accessAllowed = true;
      expect(
        (await coordinator.handleIncoming(
          message: foreground,
          account: _customer,
        )).isAuthorized,
        isTrue,
      );
      expect(
        (await coordinator.handleIncoming(
          message: foreground,
          account: _customer,
        )).rejectionReason,
        PushRejectionReason.duplicateEvent,
      );
      expect(
        (await coordinator.handleIncoming(
          message: foreground.asTap(),
          account: _customer,
        )).isAuthorized,
        isTrue,
      );
      expect(
        (await coordinator.handleIncoming(
          message: foreground.asTap(),
          account: _customer,
        )).rejectionReason,
        PushRejectionReason.duplicateEvent,
      );
      expect(checked, 3);
      expect(effects, ['refresh', 'banner', 'refresh', 'navigate']);
    },
  );
}

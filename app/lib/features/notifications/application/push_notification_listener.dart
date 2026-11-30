import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/notifications/application/push_notification_coordinator.dart';
import 'package:kantin_cerdas/features/notifications/application/realtime_order_sync_controller.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_messaging_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

class PushNotificationListener {
  PushNotificationListener({
    required this.readRef,
    required this.isMounted,
    required this.readCoordinator,
  });

  final WidgetRef Function() readRef;
  final bool Function() isMounted;
  final PushNotificationCoordinator? Function() readCoordinator;

  StreamSubscription<IncomingPushMessage>? _foregroundSub;
  StreamSubscription<IncomingPushMessage>? _openedAppSub;
  bool _initialPushChecked = false;

  void attach() {
    final pushClient = readRef().read(pushMessagingClientProvider);
    _foregroundSub = pushClient.onForegroundMessage.listen((message) {
      unawaited(handlePushMessage(message));
    });
    _openedAppSub = pushClient.onMessageOpenedApp.listen((message) {
      unawaited(handlePushMessage(message));
    });
  }

  void dispose() {
    unawaited(_foregroundSub?.cancel());
    unawaited(_openedAppSub?.cancel());
  }

  void resetForSessionChange() {
    _initialPushChecked = false;
    readCoordinator()?.clearDeduplicationCache();
  }

  bool canHandlePush(AuthState auth) {
    if (!auth.isAuthenticated || auth.isLoggingOut) return false;
    final realtime = readRef().read(realtimeOrderSyncControllerProvider);
    return realtime.activeUserId == auth.account?.id &&
        realtime.registeredBindingId != null;
  }

  bool isCurrentPushMessage(IncomingPushMessage message) {
    if (!isMounted()) return false;
    final ref = readRef();
    if (!canHandlePush(ref.read(authControllerProvider))) {
      return false;
    }
    final binding = ref
        .read(realtimeOrderSyncControllerProvider)
        .registeredBindingId;
    return message.bindingId == binding &&
        (message.expiresAt?.isAfter(DateTime.now()) ?? false);
  }

  Future<void> handlePushMessage(IncomingPushMessage message) async {
    if (!isCurrentPushMessage(message)) return;
    await readCoordinator()?.handleIncoming(
      message: message,
      account: readRef().read(authControllerProvider).account,
    );
  }

  Future<void> checkInitialMessageIfNeeded(int generation) async {
    if (_initialPushChecked || !isMounted()) return;
    final ref = readRef();
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isValid(generation) &&
        canHandlePush(ref.read(authControllerProvider))) {
      _initialPushChecked = true;
      final initialMsg = await ref
          .read(pushMessagingClientProvider)
          .getInitialMessage()
          .timeout(const Duration(seconds: 5))
          .catchError((Object _) => null);
      if (initialMsg != null &&
          isMounted() &&
          epoch.isValid(generation) &&
          canHandlePush(ref.read(authControllerProvider))) {
        await handlePushMessage(initialMsg);
      }
    }
  }
}

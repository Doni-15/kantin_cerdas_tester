import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/notifications/application/push_notification_coordinator.dart';
import 'package:kantin_cerdas/features/notifications/application/push_notification_listener.dart';
import 'package:kantin_cerdas/features/notifications/application/push_order_access.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_installation_fence.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/notifications/presentation/push_notification_banner.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';

class AppOrderNotificationWiring {
  AppOrderNotificationWiring({
    required this.readRef,
    required this.readContext,
    required this.isMounted,
    required this.onOpenCustomerOrderDetail,
    required this.onOpenOwnerOrderDetail,
  }) {
    _listener = PushNotificationListener(
      readRef: readRef,
      isMounted: isMounted,
      readCoordinator: () => _coordinator,
    );
    _coordinator = PushNotificationCoordinator(
      onAuthoritativeRefresh: handleAuthoritativeRefresh,
      onNavigateToDestination: _navigateToPushDestination,
      onForegroundBanner: _showForegroundBanner,
      isCurrentMessage: _listener.isCurrentPushMessage,
      canAccessDestination: (destination) =>
          readRef().read(pushOrderAccessProvider)(destination),
      claimForeground: (message) async =>
          await readRef()
              .read(pushInstallationFenceProvider)
              ?.claimForeground(message)
              .timeout(const Duration(seconds: 2)) ??
          false,
    );
  }

  final WidgetRef Function() readRef;
  final BuildContext Function() readContext;
  final bool Function() isMounted;
  final ValueChanged<String> onOpenCustomerOrderDetail;
  final ValueChanged<String> onOpenOwnerOrderDetail;

  late final PushNotificationListener _listener;
  PushNotificationCoordinator? _coordinator;

  void attach() => _listener.attach();

  void dispose() => _listener.dispose();

  void resetForSessionChange() => _listener.resetForSessionChange();

  Future<void> checkInitialMessageIfNeeded(int generation) =>
      _listener.checkInitialMessageIfNeeded(generation);

  Future<void> handleAuthoritativeRefresh(String reason) async {
    final ref = readRef();
    final auth = ref.read(authControllerProvider);
    final account = auth.account;
    if (auth.isLoggingOut || account == null || !account.profileComplete) {
      return;
    }

    if (account.role == KcAccountRole.customer ||
        account.role == KcAccountRole.owner) {
      final customerOrders = ref.read(
        customerOrdersControllerProvider.notifier,
      );
      unawaited(customerOrders.loadActive());
      unawaited(customerOrders.loadHistory());
    }
    if (account.role == KcAccountRole.owner) {
      unawaited(
        ref.read(ownerDashboardControllerProvider.notifier).loadDashboard(),
      );
      unawaited(ref.read(ownerOrdersControllerProvider.notifier).loadOrders());
    }
  }

  void _showForegroundBanner(
    IncomingPushMessage message,
    AuthorizedPushDestination destination,
  ) {
    if (!isMounted()) return;
    showPushForegroundBanner(
      context: readContext(),
      ref: readRef(),
      isMounted: isMounted,
      message: message,
      onTap: _listener.handlePushMessage,
    );
  }

  void _navigateToPushDestination(AuthorizedPushDestination destination) {
    if (!isMounted()) return;
    switch (destination.route) {
      case PushDestinationRoute.customerOrderDetail:
        onOpenCustomerOrderDetail(destination.orderId);
      case PushDestinationRoute.ownerOrderDetail:
        final ref = readRef();
        final epoch = ref.read(kcSessionEpochProvider);
        final generation = epoch.current;
        ref.read(kcOwnerInCustomerModeProvider.notifier).enterOwnerMode();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (isMounted() &&
              epoch.isValid(generation) &&
              ref.read(authControllerProvider).verifiedRole ==
                  KcAccountRole.owner) {
            onOpenOwnerOrderDetail(destination.orderId);
          }
        });
    }
  }
}

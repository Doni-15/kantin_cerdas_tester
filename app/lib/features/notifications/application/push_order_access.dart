import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';
import 'package:kantin_cerdas/features/notifications/application/push_notification_coordinator.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';

/// An order alert cannot navigate or refresh another user's workspace.
final pushOrderAccessProvider =
    Provider<Future<bool> Function(AuthorizedPushDestination)>((ref) {
      return (destination) async {
        final auth = ref.read(authControllerProvider);
        final session = auth.session;
        final epoch = ref.read(kcSessionEpochProvider);
        final generation = epoch.current;
        if (!auth.isAuthenticated || session == null || epoch.isTerminating) {
          return false;
        }
        final token = session.accessToken;
        try {
          switch (destination.route) {
            case PushDestinationRoute.customerOrderDetail:
              await ref
                  .read(customerRepositoryProvider)
                  .getOrderDetail(
                    bearerToken: token,
                    orderId: destination.orderId,
                  );
            case PushDestinationRoute.ownerOrderDetail:
              await ref
                  .read(ownerRepositoryProvider)
                  .getOrder(bearerToken: token, orderId: destination.orderId);
          }
        } catch (_) {
          return false;
        }
        return ref.mounted &&
            epoch.isValid(generation, expectedAccountId: session.account.id);
      };
    });

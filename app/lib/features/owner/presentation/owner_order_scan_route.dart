import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_camera_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_scan_page.dart';

void pushOwnerOrderScan({
  required WidgetRef ref,
  required bool Function() isMounted,
  required NavigatorState? Function() readNavigator,
  required ValueChanged<String> onOpenOrderDetailById,
}) {
  ref.read(ownerOrdersControllerProvider.notifier).clearLookup();
  readNavigator()?.push<void>(
    MaterialPageRoute<void>(
      builder: (_) => Consumer(
        builder: (ctx, ref, _) {
          final state = ref.watch(ownerOrdersControllerProvider);
          final ctrl = ref.read(ownerOrdersControllerProvider.notifier);
          return OwnerOrderScanPage(
            lookupResult: state.lookupResult,
            isLookingUp: state.isLookingUp,
            lookupError: state.lookupError,
            onTriggerCameraScan: () =>
                _scanOwnerOrderCode(ref, ctx, isMounted: isMounted),
            onLookupCode: (code) => unawaited(ctrl.lookupByCode(code)),
            onClearLookup: ctrl.clearLookup,
            onOpenOrderDetail: (detail) =>
                onOpenOrderDetailById(detail.summary.id),
          );
        },
      ),
    ),
  );
}

Future<String?> _scanOwnerOrderCode(
  WidgetRef ref,
  BuildContext context, {
  required bool Function() isMounted,
}) async {
  final account = ref.read(authControllerProvider).account;
  final epoch = ref.read(kcSessionEpochProvider);
  final generation = epoch.current;
  final route = ModalRoute.of(context);
  if (account == null ||
      account.role != KcAccountRole.owner ||
      !epoch.isValid(generation, expectedAccountId: account.id) ||
      route?.isCurrent != true) {
    return null;
  }

  final code = await Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (_) => const OwnerOrderCameraPage()),
  );
  if (!isMounted() ||
      !context.mounted ||
      route?.isCurrent != true ||
      !epoch.isValid(generation, expectedAccountId: account.id)) {
    return null;
  }
  return code;
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/cart_page.dart';

class CustomerCartRouteLauncher {
  bool _isOpeningCart = false;

  Future<void> push({
    required WidgetRef ref,
    required bool Function() isMounted,
    required NavigatorState? Function() readNavigator,
    required Future<void> Function(BuildContext origin, {bool isRecovery})
    onOpenCheckout,
  }) async {
    if (_isOpeningCart) return;
    _isOpeningCart = true;
    final epoch = ref.read(kcSessionEpochProvider);
    final capturedEpoch = epoch.current;
    try {
      final cartCtrl = ref.read(customerCartControllerProvider.notifier);
      if (cartCtrl.hasPendingSyncs) {
        await cartCtrl.flushPendingSyncs();
      }
      if (!isMounted() || !epoch.isValid(capturedEpoch)) return;
      unawaited(
        ref.read(customerCheckoutControllerProvider.notifier).restorePending(),
      );
      unawaited(cartCtrl.ensureLoaded());
      readNavigator()?.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Consumer(
            builder: (ctx, ref, _) {
              ref.listen<CustomerCartState>(customerCartControllerProvider, (
                prev,
                next,
              ) {
                if (next.syncErrorId != (prev?.syncErrorId ?? 0) &&
                    next.syncErrorMessage != null &&
                    next.syncErrorMessage!.isNotEmpty &&
                    ctx.mounted) {
                  ScaffoldMessenger.of(ctx)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(content: Text(next.syncErrorMessage!)),
                    );
                }
              });

              final cartState = ref.watch(customerCartControllerProvider);
              final cartCtrl = ref.read(
                customerCartControllerProvider.notifier,
              );
              return CartPage(
                cart: cartState.cart,
                onRecoverCheckout:
                    ref.watch(customerCheckoutControllerProvider).isUncertain
                    ? () => unawaited(onOpenCheckout(ctx, isRecovery: true))
                    : null,
                onRetry: cartState.syncReviewMessage != null
                    ? cartCtrl.reviewAfterSyncFailure
                    : cartCtrl.loadCart,
                isLoading: cartState.isLoading,
                isMutating: cartState.isMutating,
                hasPendingSync: cartState.hasPendingSync,
                errorMessage: cartState.errorMessage,
                syncReviewMessage: cartState.syncReviewMessage,
                onUpdateQuantity: (id, qty) {
                  final existing = cartState.cart.items
                      .where((e) => e.id == id)
                      .firstOrNull;
                  if (existing == null) return;
                  cartCtrl.adjustCartItemQuantityOptimistic(
                    itemId: id,
                    delta: qty - existing.quantity,
                  );
                },
                onUpdateItemNote: (id, note) {
                  final existing = cartState.cart.items
                      .where((e) => e.id == id)
                      .firstOrNull;
                  if (existing == null) return;
                  cartCtrl.updateItem(
                    itemId: id,
                    quantity: existing.quantity,
                    itemNote: note,
                    includeItemNote: true,
                  );
                },
                onUpdateGeneralNote: cartCtrl.setGeneralNote,
                onAcknowledgePrices: cartCtrl.acknowledgePrices,
                onProceedCheckout: () => unawaited(onOpenCheckout(ctx)),
                onBrowseStalls: () => Navigator.of(ctx).pop(),
              );
            },
          ),
        ),
      );
    } finally {
      _isOpeningCart = false;
    }
  }
}

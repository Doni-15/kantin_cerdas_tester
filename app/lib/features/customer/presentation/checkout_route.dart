import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/data/checkout_connectivity.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/checkout_page.dart';

class CustomerCheckoutRouteLauncher {
  bool _isOpeningCheckout = false;

  Future<void> push(
    BuildContext origin, {
    required WidgetRef ref,
    required bool Function() isMounted,
    required NavigatorState? Function() readNavigator,
    required void Function(CustomerOrderDetailDto detail) onOpenOrderDetail,
    bool isRecovery = false,
  }) async {
    if (_isOpeningCheckout) return;
    final originRoute = ModalRoute.of(origin);
    final epoch = ref.read(kcSessionEpochProvider);
    final capturedEpoch = epoch.current;
    final navigator = readNavigator();
    _isOpeningCheckout = true;
    try {
      final cartCtrl = ref.read(customerCartControllerProvider.notifier);
      if (!isRecovery) {
        final flushed = await cartCtrl.flushPendingSyncs();
        if (!isMounted() ||
            !epoch.isValid(capturedEpoch) ||
            !flushed ||
            !cartCtrl.canCheckout) {
          return;
        }
      }
      if (!isMounted() ||
          !origin.mounted ||
          !epoch.isValid(capturedEpoch) ||
          originRoute?.isCurrent != true ||
          navigator == null ||
          navigator != readNavigator()) {
        return;
      }
      unawaited(
        ref.read(customerCheckoutControllerProvider.notifier).restorePending(),
      );
      await navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Consumer(
            builder: (ctx, ref, _) {
              final cartState = ref.watch(customerCartControllerProvider);
              final checkoutState = ref.watch(
                customerCheckoutControllerProvider,
              );
              final checkoutCtrl = ref.read(
                customerCheckoutControllerProvider.notifier,
              );
              final offlineAsync = ref.watch(checkoutOfflineProvider);
              final isOffline = offlineAsync.asData?.value ?? false;
              ref.listen<AsyncValue<bool>>(checkoutOfflineProvider, (_, next) {
                final v = next.asData?.value;
                if (v != null) checkoutCtrl.setOffline(v);
              });
              return CheckoutPage(
                cart: cartState.cart,
                checkoutState: checkoutState.copyWith(isOffline: isOffline),
                onBackToCartForReview: () {
                  if (!isMounted() ||
                      !epoch.isValid(capturedEpoch) ||
                      !ctx.mounted ||
                      ModalRoute.of(ctx)?.isCurrent != true) {
                    return;
                  }
                  unawaited(
                    ref
                        .read(customerCartControllerProvider.notifier)
                        .loadCart(),
                  );
                  Navigator.of(ctx).pop();
                },
                cartReviewMessage:
                    cartState.syncReviewMessage ??
                    (cartState.isLoading ||
                            cartState.hasPendingSync ||
                            cartState.isMutating
                        ? 'Tunggu sampai keranjang selesai diperbarui.'
                        : cartState.errorMessage),
                onSubmitOrder: () async {
                  if (isRecovery ||
                      !isMounted() ||
                      !epoch.isValid(capturedEpoch) ||
                      !ctx.mounted ||
                      ModalRoute.of(ctx)?.isCurrent != true) {
                    return;
                  }
                  final order = await checkoutCtrl.submitCheckout(
                    cart: cartState.cart,
                  );
                  if (order != null &&
                      isMounted() &&
                      ctx.mounted &&
                      epoch.isValid(capturedEpoch) &&
                      ModalRoute.of(ctx)?.isCurrent == true) {
                    Navigator.of(ctx).pop();
                    onOpenOrderDetail(order);
                  }
                },
                onCheckUncertainAttempt: () async {
                  if (!isMounted() ||
                      !epoch.isValid(capturedEpoch) ||
                      !ctx.mounted ||
                      ModalRoute.of(ctx)?.isCurrent != true) {
                    return;
                  }
                  final order = await checkoutCtrl.checkUncertainAttempt();
                  if (isMounted() &&
                      ctx.mounted &&
                      epoch.isValid(capturedEpoch) &&
                      ModalRoute.of(ctx)?.isCurrent == true) {
                    if (order != null) {
                      Navigator.of(ctx).pop();
                      onOpenOrderDetail(order);
                    } else if (isRecovery &&
                        !ref
                            .read(customerCheckoutControllerProvider)
                            .isUncertain) {
                      Navigator.of(ctx).pop();
                    }
                  }
                },
              );
            },
          ),
        ),
      );
    } finally {
      _isOpeningCheckout = false;
    }
  }
}

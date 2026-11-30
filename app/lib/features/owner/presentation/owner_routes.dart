import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_account_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_categories_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_detail_page.dart';
import 'package:kantin_cerdas/shared/widgets/kc_async_route_loader.dart';

MaterialPageRoute<void> ownerAccountRoute({
  required AuthAccountDto account,
  required ValueChanged<AuthAccountDto> onOpenAccountInfo,
  required ValueChanged<AuthAccountDto> onOpenSettings,
  required VoidCallback onSwitchToCustomer,
  required VoidCallback onLogout,
}) => MaterialPageRoute<void>(
  builder: (_) => Consumer(
    builder: (ctx, ref, _) {
      final isLoggingOut = ref.watch(
        authControllerProvider.select((s) => s.isLoggingOut),
      );
      final currentAccount =
          ref.watch(authControllerProvider.select((s) => s.account)) ?? account;
      return OwnerAccountPage(
        account: currentAccount,
        isLoggingOut: isLoggingOut,
        onOpenAccountInfo: () => onOpenAccountInfo(currentAccount),
        onOpenSettings: () => onOpenSettings(currentAccount),
        onSwitchToCustomer: () {
          Navigator.of(ctx).pop();
          onSwitchToCustomer();
        },
        onLogout: onLogout,
      );
    },
  ),
);

MaterialPageRoute<void> ownerOrderDetailRoute({
  required Future<OwnerOrderDetailDto> Function() load,
}) => MaterialPageRoute<void>(
  builder: (_) => KcAsyncRouteLoader<OwnerOrderDetailDto>(
    load: load,
    loadingMessage: 'Memuat detail pesanan...',
    builder: (ctx, detail, reload) => Consumer(
      builder: (_, ref, _) {
        final ordersState = ref.watch(ownerOrdersControllerProvider);
        final ctrl = ref.read(ownerOrdersControllerProvider.notifier);
        Future<void> run(Future<OwnerOrderDetailDto?> action) async {
          final updated = await action;
          if (updated != null) {
            unawaited(ctrl.loadOrders());
            if (ctx.mounted) reload();
          }
        }

        return OwnerOrderDetailPage(
          detail: detail,
          isTransitioning: ordersState.isTransitioning,
          errorMessage: ordersState.errorMessage,
          onAccept: () => run(ctrl.accept(detail.summary.id)),
          onReject: (r) => run(ctrl.reject(detail.summary.id, r)),
          onMarkReady: () => run(ctrl.markReady(detail.summary.id)),
          onFailFulfillment: (r) =>
              run(ctrl.failFulfillment(detail.summary.id, r)),
          onComplete: () => run(ctrl.complete(detail.summary.id)),
          onMarkNotPickedUp: () => run(ctrl.markNotPickedUp(detail.summary.id)),
          onFailPickup: (r) => run(ctrl.failPickup(detail.summary.id, r)),
        );
      },
    ),
  ),
);

MaterialPageRoute<void> ownerCategoriesRoute() => MaterialPageRoute<void>(
  builder: (_) => Consumer(
    builder: (_, ref, _) {
      final state = ref.watch(ownerCategoriesControllerProvider);
      final ctrl = ref.read(ownerCategoriesControllerProvider.notifier);
      return OwnerCategoriesPage(
        categoriesState: state,
        onRetry: ctrl.loadCategories,
        onCreateCategory: ctrl.createCategory,
        onRenameCategory: ctrl.renameCategory,
        onDeleteCategory: ctrl.deleteCategory,
      );
    },
  ),
);

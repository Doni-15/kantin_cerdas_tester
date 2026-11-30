import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_media.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_order_detail_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/menu_detail_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/stall_detail_page.dart';
import 'package:kantin_cerdas/shared/widgets/kc_async_route_loader.dart';

MaterialPageRoute<void> customerStallDetailRoute({
  required Future<CustomerStallDetailDto> Function() load,
  required Future<void> Function() onOpenCart,
  required ValueChanged<String> onOpenMenuDetail,
  required Future<void> Function(
    BuildContext,
    CatalogStallDto,
    CatalogMenuItemDto,
    int,
  )
  adjustMenu,
}) => MaterialPageRoute<void>(
  builder: (_) => KcAsyncRouteLoader<CustomerStallDetailDto>(
    load: load,
    loadingMessage: 'Memuat detail kantin...',
    builder: (ctx, detail, reload) => Consumer(
      builder: (innerCtx, ref, _) {
        ref.listen<CustomerCartState>(customerCartControllerProvider, (
          prev,
          next,
        ) {
          if (next.syncErrorId != (prev?.syncErrorId ?? 0) &&
              next.syncErrorMessage != null &&
              next.syncErrorMessage!.isNotEmpty &&
              innerCtx.mounted) {
            ScaffoldMessenger.of(innerCtx)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(next.syncErrorMessage!)));
          }
        });

        final cartState = ref.watch(customerCartControllerProvider);
        return StallDetailPage(
          detail: detail,
          stallPhotoProvider: detail.stall.hasPhoto
              ? ref
                    .watch(
                      customerPhotoProvider((id: detail.stall.id, stall: true)),
                    )
                    .asData
                    ?.value
              : null,
          cart: cartState.cart,
          mutatingMenuIds: cartState.mutatingMenuIds,
          isCartMutating: cartState.isMutating,
          cartItemCount: cartState.cart.itemCount,
          onOpenCart: onOpenCart,
          onOpenMenu: (menu) => onOpenMenuDetail(menu.id),
          onAddMenu: (menu) => adjustMenu(innerCtx, detail.stall, menu, 1),
          onIncrementMenu: (menu) =>
              adjustMenu(innerCtx, detail.stall, menu, 1),
          onDecrementMenu: (menu) =>
              adjustMenu(innerCtx, detail.stall, menu, -1),
          onRetry: reload,
        );
      },
    ),
  ),
);

MaterialPageRoute<void> customerMenuDetailRoute({
  required Future<CustomerMenuDetailDto> Function() load,
  required Future<void> Function() onOpenCart,
  required Future<bool> Function(BuildContext, String, int, String?, bool)
  addItem,
  required String menuId,
}) => MaterialPageRoute<void>(
  builder: (_) => KcAsyncRouteLoader<CustomerMenuDetailDto>(
    load: load,
    loadingMessage: 'Memuat detail menu...',
    builder: (ctx, detail, _) => Consumer(
      builder: (innerCtx, ref, _) {
        final cartState = ref.watch(customerCartControllerProvider);
        return MenuDetailPage(
          detail: detail,
          photoProvider: detail.menu.hasPhoto
              ? ref
                    .watch(customerPhotoProvider((id: menuId, stall: false)))
                    .asData
                    ?.value
              : null,
          currentCartStallId: cartState.cart.stall?.id,
          currentCartStallName: cartState.cart.stall?.name,
          cartItemCount: cartState.cart.itemCount,
          isSubmitting: cartState.isMutating,
          onOpenCart: onOpenCart,
          onAddToCart: (qty, note, replace) async {
            final added = await addItem(innerCtx, menuId, qty, note, replace);
            if (added && innerCtx.mounted) Navigator.of(innerCtx).pop();
          },
        );
      },
    ),
  ),
);

MaterialPageRoute<void> customerOrderDetailRoute({
  required Future<CustomerOrderDetailDto> Function() load,
}) => MaterialPageRoute<void>(
  builder: (_) => KcAsyncRouteLoader<CustomerOrderDetailDto>(
    load: load,
    loadingMessage: 'Memuat detail pesanan...',
    builder: (ctx, detail, reload) => Consumer(
      builder: (innerCtx, ref, _) {
        final ordersState = ref.watch(customerOrdersControllerProvider);
        final isCancelling = ordersState.cancellingOrderIds.contains(
          detail.summary.id,
        );
        return CustomerOrderDetailPage(
          order: detail,
          isCancelling: isCancelling,
          onCancelOrder: () async {
            final updated = await ref
                .read(customerOrdersControllerProvider.notifier)
                .cancelOrder(detail.summary.id);
            if (!innerCtx.mounted) return;
            if (updated != null) {
              reload();
            } else {
              final err =
                  ref.read(customerOrdersControllerProvider).errorMessage ??
                  'Gagal membatalkan pesanan.';
              ScaffoldMessenger.of(innerCtx)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(err)));
            }
          },
        );
      },
    ),
  ),
);

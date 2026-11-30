import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/application/owner_media.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';
import 'package:kantin_cerdas/features/owner/presentation/owner_menu_form_route.dart';
import 'package:kantin_cerdas/features/owner/presentation/owner_order_scan_route.dart';
import 'package:kantin_cerdas/features/owner/presentation/owner_routes.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_shell_page.dart';

class OwnerShellWiring {
  OwnerShellWiring({
    required this.readRef,
    required this.isMounted,
    required this.readNavigator,
    required this.onOpenAccountInfo,
    required this.onOpenSettings,
    required this.onSwitchToCustomer,
    required this.onLogout,
    required this.invalidateCustomerPhoto,
  });

  final WidgetRef Function() readRef;
  final bool Function() isMounted;
  final NavigatorState? Function() readNavigator;
  final ValueChanged<AuthAccountDto> onOpenAccountInfo;
  final ValueChanged<AuthAccountDto> onOpenSettings;
  final VoidCallback onSwitchToCustomer;
  final VoidCallback onLogout;
  final ValueChanged<({String id, bool stall})> invalidateCustomerPhoto;

  String get _bearer =>
      readRef().read(authControllerProvider).session?.accessToken ?? '';

  void pushAccount(AuthAccountDto account) {
    readNavigator()?.push<void>(
      ownerAccountRoute(
        account: account,
        onOpenAccountInfo: onOpenAccountInfo,
        onOpenSettings: onOpenSettings,
        onSwitchToCustomer: onSwitchToCustomer,
        onLogout: onLogout,
      ),
    );
  }

  void pushOrderDetailById(String orderId) {
    final ref = readRef();
    ref.read(ownerOrdersControllerProvider.notifier).clearError();
    readNavigator()?.push<void>(
      ownerOrderDetailRoute(
        load: () => ref
            .read(ownerRepositoryProvider)
            .getOrder(bearerToken: _bearer, orderId: orderId),
      ),
    );
  }

  void pushOrderScan() {
    pushOwnerOrderScan(
      ref: readRef(),
      isMounted: isMounted,
      readNavigator: readNavigator,
      onOpenOrderDetailById: pushOrderDetailById,
    );
  }

  void pushCategories() {
    final ref = readRef();
    unawaited(
      ref.read(ownerCategoriesControllerProvider.notifier).ensureLoaded(),
    );
    readNavigator()?.push<void>(ownerCategoriesRoute());
  }

  void pushMenuForm({OwnerMenuDto? existing}) {
    pushOwnerMenuForm(
      ref: readRef(),
      readNavigator: readNavigator,
      invalidateCustomerPhoto: invalidateCustomerPhoto,
      existing: existing,
    );
  }

  Widget buildShell(WidgetRef ref, AuthAccountDto account) => buildOwnerShell(
    ref,
    account,
    onOpenAccount: () => pushAccount(account),
    onOpenOrderDetail: pushOrderDetailById,
    onOpenOrderScan: pushOrderScan,
    onOpenCategories: pushCategories,
    onOpenAddMenu: () => pushMenuForm(),
    onOpenMenuDetail: (menu) => pushMenuForm(existing: menu),
    invalidateCustomerPhoto: invalidateCustomerPhoto,
  );
}

Widget buildOwnerShell(
  WidgetRef ref,
  AuthAccountDto account, {
  required VoidCallback onOpenAccount,
  required ValueChanged<String> onOpenOrderDetail,
  required VoidCallback onOpenOrderScan,
  required VoidCallback onOpenCategories,
  required VoidCallback onOpenAddMenu,
  required ValueChanged<OwnerMenuDto> onOpenMenuDetail,
  required ValueChanged<({String id, bool stall})> invalidateCustomerPhoto,
}) {
  final scope = ownerPhotoDraftProvider(#stallProfile);
  final draft = ref.watch(scope);
  final photoCtrl = ref.read(scope.notifier);
  final stall = ref.watch(
    ownerDashboardControllerProvider.select((state) => state.dashboard?.stall),
  );
  return OwnerShellPage(
    key: ValueKey(account.id),
    onOpenAccount: onOpenAccount,
    onOpenOrderDetail: (order) => onOpenOrderDetail(order.id),
    onOpenOrderScan: onOpenOrderScan,
    onOpenCategories: onOpenCategories,
    onOpenAddMenu: onOpenAddMenu,
    onOpenMenuDetail: (menu) => onOpenMenuDetail(menu),
    onPickStallPhoto: photoCtrl.pick,
    onDiscardStallPhoto: () {
      final target = photoCtrl.discard();
      if (target != null) {
        invalidateCustomerPhoto(target);
        unawaited(
          ref.read(ownerDashboardControllerProvider.notifier).loadDashboard(),
        );
      }
    },
    hasPendingStallPhoto: draft.photo != null,
    isPickingStallPhoto: draft.picking,
    isSavingStallPhoto: draft.uploading,
    stallPhotoError: draft.error,
    stallPhotoProvider: draft.photo != null
        ? MemoryImage(draft.photo!.bytes)
        : stall != null && stall.hasPhoto
        ? ref
              .watch(ownerPhotoProvider((id: stall.id, stall: true)))
              .asData
              ?.value
        : null,
    onSaveStallPhoto: (stallId) async {
      final target = (id: stallId, stall: true);
      final uploaded = await photoCtrl.upload(target);
      if (uploaded && ref.context.mounted) {
        invalidateCustomerPhoto(target);
        unawaited(
          ref.read(ownerDashboardControllerProvider.notifier).loadDashboard(),
        );
      }
      return uploaded;
    },
    menuPhotoFor: (menu) => Consumer(
      builder: (_, photoRef, _) {
        final photo = menu.hasPhoto
            ? photoRef
                  .watch(ownerPhotoProvider((id: menu.id, stall: false)))
                  .asData
                  ?.value
            : null;
        const fallback = Icon(Icons.restaurant_rounded);
        return photo == null
            ? fallback
            : Image(
                image: photo,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              );
      },
    ),
  );
}

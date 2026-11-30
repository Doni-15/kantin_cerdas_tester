import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';
import 'package:kantin_cerdas/features/customer/presentation/cart_route.dart';
import 'package:kantin_cerdas/features/customer/presentation/checkout_route.dart';
import 'package:kantin_cerdas/features/customer/presentation/customer_cart_actions.dart';
import 'package:kantin_cerdas/features/customer/presentation/customer_profile_routes.dart';
import 'package:kantin_cerdas/features/customer/presentation/customer_routes.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_shell_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/edit_profile_settings_page.dart';

class CustomerShellWiring {
  CustomerShellWiring({
    required this.readRef,
    required this.isMounted,
    required this.readNavigator,
    required this.onLogout,
    required this.onRequestPasswordReset,
    required this.onOpenAssistant,
    required this.onEnterOwnerMode,
  });

  final WidgetRef Function() readRef;
  final bool Function() isMounted;
  final NavigatorState? Function() readNavigator;
  final VoidCallback onLogout;
  final VoidCallback onRequestPasswordReset;
  final VoidCallback onOpenAssistant;
  final VoidCallback onEnterOwnerMode;

  final CustomerCartRouteLauncher _cartLauncher = CustomerCartRouteLauncher();
  final CustomerCheckoutRouteLauncher _checkoutLauncher =
      CustomerCheckoutRouteLauncher();

  String get _bearer =>
      readRef().read(authControllerProvider).session?.accessToken ?? '';

  void pushStallDetail(CatalogStallDto stall) {
    final ref = readRef();
    unawaited(ref.read(customerCartControllerProvider.notifier).ensureLoaded());
    readNavigator()?.push<void>(
      customerStallDetailRoute(
        load: () => ref
            .read(customerRepositoryProvider)
            .getStallDetail(bearerToken: _bearer, stallId: stall.id),
        onOpenCart: pushCart,
        onOpenMenuDetail: pushMenuDetailById,
        adjustMenu: (context, s, m, delta) =>
            adjustCustomerStallMenuOptimistic(ref, context, s, m, delta),
      ),
    );
  }

  void pushMenuDetailById(String menuId) {
    final ref = readRef();
    readNavigator()?.push<void>(
      customerMenuDetailRoute(
        load: () => ref
            .read(customerRepositoryProvider)
            .getMenuDetail(bearerToken: _bearer, menuId: menuId),
        onOpenCart: pushCart,
        addItem: (context, id, qty, note, replace) =>
            addCustomerCartItem(ref, context, id, qty, note, replace),
        menuId: menuId,
      ),
    );
  }

  Future<void> pushCart() => _cartLauncher.push(
    ref: readRef(),
    isMounted: isMounted,
    readNavigator: readNavigator,
    onOpenCheckout: pushCheckout,
  );

  Future<void> pushCheckout(BuildContext origin, {bool isRecovery = false}) =>
      _checkoutLauncher.push(
        origin,
        ref: readRef(),
        isMounted: isMounted,
        readNavigator: readNavigator,
        onOpenOrderDetail: pushOrderDetail,
        isRecovery: isRecovery,
      );

  void pushOrderDetailById(String orderId) {
    final ref = readRef();
    readNavigator()?.push<void>(
      customerOrderDetailRoute(
        load: () => ref
            .read(customerRepositoryProvider)
            .getOrderDetail(bearerToken: _bearer, orderId: orderId),
      ),
    );
  }

  void pushOrderDetail(CustomerOrderDetailDto detail) {
    pushOrderDetailById(detail.summary.id);
  }

  void pushEditProfileSettings(
    AuthAccountDto account,
    ProfileSettingsSection section,
  ) {
    pushCustomerEditProfileSettings(
      ref: readRef(),
      isMounted: isMounted,
      readNavigator: readNavigator,
      account: account,
      section: section,
      onRequestPasswordReset: onRequestPasswordReset,
    );
  }

  void pushOwnerApplication(AuthAccountDto account) {
    pushCustomerOwnerApplication(
      ref: readRef(),
      readNavigator: readNavigator,
      account: account,
      onEnterOwnerArea: account.role == KcAccountRole.owner
          ? onEnterOwnerMode
          : null,
    );
  }

  Widget buildShell({
    required AuthAccountDto account,
    required int tabIndex,
    required bool isLoggingOut,
  }) {
    return CustomerShellPage(
      key: ValueKey(account.id),
      tabIndex: tabIndex,
      isLoggingOut: isLoggingOut,
      onLogout: onLogout,
      account: account,
      onOpenAssistant: onOpenAssistant,
      onOpenCart: pushCart,
      onOpenStall: pushStallDetail,
      onOpenMenu: (menu) => pushMenuDetailById(menu.id),
      onOpenOrder: (order) => pushOrderDetailById(order.id),
      onOpenEditProfile: () =>
          pushEditProfileSettings(account, ProfileSettingsSection.editProfile),
      onOpenSettings: () =>
          pushEditProfileSettings(account, ProfileSettingsSection.settings),
      onOpenOwnerApplication: () => pushOwnerApplication(account),
      onEnterOwnerArea: account.role == KcAccountRole.owner
          ? onEnterOwnerMode
          : null,
    );
  }
}

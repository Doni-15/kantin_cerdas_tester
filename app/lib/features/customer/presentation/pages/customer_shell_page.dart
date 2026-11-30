import 'package:kantin_cerdas/shared/widgets/kc_logout_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:kantin_cerdas/features/auth/application/auth_photo_providers.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_home_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_orders_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_profile_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/global_search_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/widgets/customer_bottom_nav.dart';

/// Shell root Customer yang menghubungkan 4 tab (`Beranda`, `Cari`, `Pesanan`,
/// `Profil`) + FAB robot `Food Assistant` (`Icons.smart_toy_rounded`) via Riverpod.
class CustomerShellPage extends ConsumerStatefulWidget {
  const CustomerShellPage({
    super.key,
    required this.account,
    required this.tabIndex,
    required this.onLogout,
    this.isLoggingOut = false,
    required this.onOpenAssistant,
    required this.onOpenCart,
    required this.onOpenStall,
    required this.onOpenMenu,
    required this.onOpenOrder,
    required this.onOpenEditProfile,
    required this.onOpenSettings,
    required this.onOpenOwnerApplication,
    this.onEnterOwnerArea,
  });

  final AuthAccountDto account;
  final int tabIndex;
  final VoidCallback onLogout;
  final bool isLoggingOut;
  final VoidCallback onOpenAssistant;
  final VoidCallback onOpenCart;
  final ValueChanged<CatalogStallDto> onOpenStall;
  final ValueChanged<CatalogMenuItemDto> onOpenMenu;
  final ValueChanged<CustomerOrderSummaryDto> onOpenOrder;
  final VoidCallback onOpenEditProfile;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenOwnerApplication;
  final VoidCallback? onEnterOwnerArea;

  @override
  ConsumerState<CustomerShellPage> createState() => _CustomerShellPageState();
}

class _CustomerShellPageState extends ConsumerState<CustomerShellPage> {
  CustomerRootTab get _currentTab => CustomerRootTab.values[widget.tabIndex];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_currentTab == CustomerRootTab.orders) {
        final controller = ref.read(customerOrdersControllerProvider.notifier);
        controller.ensureActiveLoaded();
        controller.ensureHistoryLoaded();
      } else if (_currentTab == CustomerRootTab.profile) {
        ref
            .read(customerOwnerApplicationControllerProvider.notifier)
            .ensureLoaded();
      }
    });
  }

  void _selectTab(CustomerRootTab tab) =>
      StatefulNavigationShell.of(context).goBranch(tab.index);

  void _openSearchWithQuery(String query) {
    if (query.trim().isNotEmpty) {
      ref.read(customerSearchControllerProvider.notifier).search(query);
    }
    _selectTab(CustomerRootTab.search);
  }

  @override
  Widget build(BuildContext context) {
    final homeState = ref.watch(customerHomeControllerProvider);
    final cartState = ref.watch(customerCartControllerProvider);
    final searchState = ref.watch(customerSearchControllerProvider);
    final ordersState = ref.watch(customerOrdersControllerProvider);
    final appState = ref.watch(customerOwnerApplicationControllerProvider);

    final Widget body = switch (_currentTab) {
      CustomerRootTab.home => CustomerHomePage(
        stalls: homeState.stalls,
        selectedFilter: homeState.filter,
        cartItemCount: cartState.cart.itemCount,
        isLoading: homeState.isLoading,
        errorMessage: homeState.errorMessage,
        onSelectFilter: ref
            .read(customerHomeControllerProvider.notifier)
            .setFilter,
        onOpenStall: widget.onOpenStall,
        onOpenCart: widget.onOpenCart,
        onOpenSearch: _openSearchWithQuery,
        onRetry: () =>
            ref.read(customerHomeControllerProvider.notifier).loadStalls(),
      ),
      CustomerRootTab.search => GlobalSearchPage(
        searchState: searchState,
        onQueryChanged: (q) => ref
            .read(customerSearchControllerProvider.notifier)
            .searchDebounced(q),
        onSubmitted: (q) =>
            ref.read(customerSearchControllerProvider.notifier).search(q),
        onCleared: ref.read(customerSearchControllerProvider.notifier).clear,
        onOpenStall: widget.onOpenStall,
        onOpenMenu: widget.onOpenMenu,
      ),
      CustomerRootTab.orders => CustomerOrdersPage(
        activeOrders: ordersState.activeOrders,
        historyOrders: ordersState.historyOrders,
        isLoadingActive: ordersState.isLoadingActive,
        isLoadingHistory: ordersState.isLoadingHistory,
        errorMessage: ordersState.errorMessage,
        onOpenOrder: widget.onOpenOrder,
        onBrowseStalls: () => _selectTab(CustomerRootTab.home),
        onRefresh: () {
          final ctrl = ref.read(customerOrdersControllerProvider.notifier);
          ctrl.loadActive();
          ctrl.loadHistory();
        },
      ),
      CustomerRootTab.profile => CustomerProfilePage(
        account: widget.account,
        applicationState: appState.data,
        applicationError: appState.errorMessage,
        onRetryApplication: () => ref
            .read(customerOwnerApplicationControllerProvider.notifier)
            .loadState(),
        photoProvider: ref.watch(savedProfilePhotoProvider).asData?.value,
        isLoadingApplication:
            appState.isLoading ||
            (appState.data == null && appState.errorMessage == null),
        onOpenEditProfile: widget.onOpenEditProfile,
        onOpenSettings: widget.onOpenSettings,
        onOpenOwnerApplication: widget.onOpenOwnerApplication,
        onEnterOwnerArea: widget.onEnterOwnerArea,
        isLoggingOut: widget.isLoggingOut,
        onLogout: widget.onLogout,
      ),
    };

    return KcLogoutGuard(
      isLoggingOut: widget.isLoggingOut,
      child: CustomerRootScaffold(
        currentTab: _currentTab,
        onSelectTab: _selectTab,
        onOpenAssistant: widget.onOpenAssistant,
        body: body,
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_home_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_menu_list_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_orders_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_stall_profile_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/widgets/owner_bottom_nav.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';

/// Shell root Owner yang menghubungkan 4 tab datar sejajar (`Beranda`, `Pesanan`,
/// `Menu`, `Kantin`) tanpa notch dan tanpa FAB robot.
class OwnerShellPage extends ConsumerStatefulWidget {
  const OwnerShellPage({
    super.key,
    required this.onOpenAccount,
    required this.onOpenOrderDetail,
    required this.onOpenOrderScan,
    required this.onOpenCategories,
    required this.onOpenAddMenu,
    required this.onOpenMenuDetail,
    this.onPickStallPhoto,
    this.onDiscardStallPhoto,
    this.onSaveStallPhoto,
    this.stallPhotoProvider,
    this.hasPendingStallPhoto = false,
    this.isPickingStallPhoto = false,
    this.isSavingStallPhoto = false,
    this.stallPhotoError,
    this.menuPhotoFor,
  });

  final VoidCallback onOpenAccount;
  final ValueChanged<OwnerOrderSummaryDto> onOpenOrderDetail;
  final VoidCallback onOpenOrderScan;
  final VoidCallback onOpenCategories;
  final VoidCallback onOpenAddMenu;
  final ValueChanged<OwnerMenuDto> onOpenMenuDetail;
  final VoidCallback? onPickStallPhoto;
  final VoidCallback? onDiscardStallPhoto;
  final Future<bool> Function(String stallId)? onSaveStallPhoto;
  final ImageProvider<Object>? stallPhotoProvider;
  final bool hasPendingStallPhoto;
  final bool isPickingStallPhoto;
  final bool isSavingStallPhoto;
  final String? stallPhotoError;
  final Widget Function(OwnerMenuDto)? menuPhotoFor;

  @override
  ConsumerState<OwnerShellPage> createState() => _OwnerShellPageState();
}

class _OwnerShellPageState extends ConsumerState<OwnerShellPage> {
  OwnerRootTab _currentTab = OwnerRootTab.home;
  bool _menuOnActiveTab = true;

  void _selectTab(OwnerRootTab tab) {
    setState(() => _currentTab = tab);
    switch (tab) {
      case OwnerRootTab.home || OwnerRootTab.stall:
        ref.read(ownerDashboardControllerProvider.notifier).ensureLoaded();
      case OwnerRootTab.orders:
        ref.read(ownerOrdersControllerProvider.notifier).ensureLoaded();
      case OwnerRootTab.menu:
        ref.read(ownerMenusControllerProvider.notifier).ensureLoaded();
    }
  }

  void _openOrdersWithFilter(KcOrderStatus? filter) {
    ref.read(ownerOrdersControllerProvider.notifier).setStatusFilter(filter);
    _selectTab(OwnerRootTab.orders);
  }

  @override
  Widget build(BuildContext context) {
    final dashboardState = ref.watch(ownerDashboardControllerProvider);
    final ordersState = ref.watch(ownerOrdersControllerProvider);
    final menusState = ref.watch(ownerMenusControllerProvider);
    final dashboardData = dashboardState.dashboard;

    final Widget body = IndexedStack(
      index: _currentTab.index,
      children: [
        OwnerHomePage(
          dashboardState: dashboardState,
          onOpenAccount: widget.onOpenAccount,
          onOpenStallSetup: () => _selectTab(OwnerRootTab.stall),
          onToggleStallOpen: (open) => ref
              .read(ownerDashboardControllerProvider.notifier)
              .setStallOpen(open),
          onOpenOrdersWithFilter: _openOrdersWithFilter,
          onOpenOrderDetail: widget.onOpenOrderDetail,
          onRetry: () => ref
              .read(ownerDashboardControllerProvider.notifier)
              .loadDashboard(),
        ),
        OwnerOrdersPage(
          ordersState: ordersState,
          onSelectStatusFilter: ref
              .read(ownerOrdersControllerProvider.notifier)
              .setStatusFilter,
          onOpenOrderDetail: widget.onOpenOrderDetail,
          onOpenScan: widget.onOpenOrderScan,
          onRefresh: () =>
              ref.read(ownerOrdersControllerProvider.notifier).loadOrders(),
        ),
        OwnerMenuListPage(
          menusState: menusState,
          showStandaloneFab: false,
          onRetry: () =>
              ref.read(ownerMenusControllerProvider.notifier).loadMenus(),
          onTabChanged: (isActiveTab) =>
              setState(() => _menuOnActiveTab = isActiveTab),
          onOpenCategories: widget.onOpenCategories,
          onOpenAddMenu: widget.onOpenAddMenu,
          onOpenMenuDetail: widget.onOpenMenuDetail,
          menuPhotoFor: widget.menuPhotoFor,
          onToggleAvailability: (menuId, next) => ref
              .read(ownerMenusControllerProvider.notifier)
              .toggleAvailability(menuId, next),
        ),
        if (dashboardData == null && dashboardState.isLoading)
          const SafeArea(
            child: KcLoadingState(message: 'Memuat informasi kantin...'),
          )
        else if (dashboardData == null && dashboardState.errorMessage != null)
          SafeArea(
            child: KcEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Gagal memuat informasi kantin',
              description: dashboardState.errorMessage,
              actionLabel: 'Coba Lagi',
              onAction: () => ref
                  .read(ownerDashboardControllerProvider.notifier)
                  .loadDashboard(),
            ),
          )
        else
          OwnerStallProfilePage(
            stall: dashboardData?.stall,
            schedules: dashboardData?.schedules ?? const [],
            publishEligibility:
                dashboardData?.publishEligibility ??
                OwnerPublishEligibilityDto.empty(),
            isSaving: dashboardState.isMutating || widget.isSavingStallPhoto,
            errorMessage: dashboardState.errorMessage,
            onSaveStall:
                ({
                  required name,
                  required campus,
                  required block,
                  required description,
                  required waitMinutes,
                  required isNew,
                }) async {
                  final saved = await ref
                      .read(ownerDashboardControllerProvider.notifier)
                      .saveStall(
                        name: name,
                        campus: campus,
                        block: block,
                        description: description,
                        waitMinutes: waitMinutes,
                        isNew: isNew,
                      );
                  if (saved == null || !mounted) return false;
                  final upload = widget.onSaveStallPhoto;
                  if (!widget.hasPendingStallPhoto || upload == null) {
                    return true;
                  }
                  final stall = saved.stall;
                  return stall != null && await upload(stall.id);
                },
            onSaveSchedules: (schedules) => ref
                .read(ownerDashboardControllerProvider.notifier)
                .saveSchedule(schedules),
            onPublishStall: () => ref
                .read(ownerDashboardControllerProvider.notifier)
                .publishStall(),
            onToggleOpen: (open) => ref
                .read(ownerDashboardControllerProvider.notifier)
                .setStallOpen(open),
            onPickPhoto: widget.onPickStallPhoto,
            onDiscardPhoto: widget.onDiscardStallPhoto,
            photoProvider: widget.stallPhotoProvider,
            hasPendingPhoto: widget.hasPendingStallPhoto,
            isPickingPhoto: widget.isPickingStallPhoto,
            photoError: widget.stallPhotoError,
            onOpenMenus: () => _selectTab(OwnerRootTab.menu),
          ),
      ],
    );

    // FAB bulat `+` hanya muncul di tab Menu ketika sub-tab Menu Aktif dipilih.
    final Widget? fab = _currentTab == OwnerRootTab.menu && _menuOnActiveTab
        ? FloatingActionButton(
            onPressed: widget.onOpenAddMenu,
            tooltip: 'Tambah Menu',
            shape: const CircleBorder(),
            child: const Icon(Icons.add_rounded, semanticLabel: 'Tambah Menu'),
          )
        : null;

    return OwnerRootScaffold(
      currentTab: _currentTab,
      onSelectTab: _selectTab,
      floatingActionButton: fab,
      body: body,
    );
  }
}

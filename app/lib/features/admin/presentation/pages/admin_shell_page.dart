import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';
import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_applications_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_home_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_stalls_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_users_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/widgets/admin_bottom_nav.dart';

/// Shell root Admin yang menghubungkan 4 tab datar sama rata (`Beranda`,
/// `Pengajuan`, `Pengguna`, `Kantin`) tanpa FAB via Riverpod.
class AdminShellPage extends ConsumerStatefulWidget {
  const AdminShellPage({
    super.key,
    required this.onOpenAccount,
    required this.onOpenApplicationId,
    required this.onOpenApplicationDetail,
    required this.onOpenUserDetail,
    required this.onOpenStallDetail,
  });

  final VoidCallback onOpenAccount;
  final ValueChanged<String> onOpenApplicationId;
  final ValueChanged<AdminApplicationDto> onOpenApplicationDetail;
  final ValueChanged<AdminUserDto> onOpenUserDetail;
  final ValueChanged<AdminStallDto> onOpenStallDetail;

  @override
  ConsumerState<AdminShellPage> createState() => _AdminShellPageState();
}

class _AdminShellPageState extends ConsumerState<AdminShellPage> {
  AdminRootTab _currentTab = AdminRootTab.home;

  void _selectTab(AdminRootTab tab) {
    setState(() => _currentTab = tab);
    switch (tab) {
      case AdminRootTab.home:
        ref.read(adminDashboardControllerProvider.notifier).ensureLoaded();
      case AdminRootTab.applications:
        ref.read(adminApplicationsControllerProvider.notifier).ensureLoaded();
      case AdminRootTab.users:
        ref.read(adminUsersControllerProvider.notifier).ensureLoaded();
      case AdminRootTab.stalls:
        ref.read(adminStallsControllerProvider.notifier).ensureLoaded();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dashboardState = ref.watch(adminDashboardControllerProvider);
    final applicationsState = ref.watch(adminApplicationsControllerProvider);
    final usersState = ref.watch(adminUsersControllerProvider);
    final stallsState = ref.watch(adminStallsControllerProvider);

    final Widget body = IndexedStack(
      index: _currentTab.index,
      children: [
        AdminHomePage(
          dashboardState: dashboardState,
          onOpenAccount: widget.onOpenAccount,
          onOpenAllApplications: () => _selectTab(AdminRootTab.applications),
          onOpenApplicationPreview: (preview) =>
              widget.onOpenApplicationId(preview.id),
          onRetry: () => ref
              .read(adminDashboardControllerProvider.notifier)
              .loadDashboard(),
        ),
        AdminApplicationsPage(
          applicationsState: applicationsState,
          onOpenDetail: widget.onOpenApplicationDetail,
          onRetry: () => ref
              .read(adminApplicationsControllerProvider.notifier)
              .loadApplications(),
        ),
        AdminUsersPage(
          usersState: usersState,
          onQueryChanged: (q) => ref
              .read(adminUsersControllerProvider.notifier)
              .setQueryDebounced(q),
          onSelectRoleFilter: (role) => ref
              .read(adminUsersControllerProvider.notifier)
              .loadUsers(roleFilter: role, clearRoleFilter: role == null),
          onSelectStatusFilter: (status) => ref
              .read(adminUsersControllerProvider.notifier)
              .loadUsers(
                statusFilter: status,
                clearStatusFilter: status == null,
              ),
          onOpenUserDetail: widget.onOpenUserDetail,
          onRetry: () =>
              ref.read(adminUsersControllerProvider.notifier).loadUsers(),
        ),
        AdminStallsPage(
          stallsState: stallsState,
          onQueryChanged: (q) => ref
              .read(adminStallsControllerProvider.notifier)
              .setQueryDebounced(q),
          onOpenStallDetail: widget.onOpenStallDetail,
          onRetry: () =>
              ref.read(adminStallsControllerProvider.notifier).loadStalls(),
        ),
      ],
    );

    return AdminRootScaffold(
      currentTab: _currentTab,
      onSelectTab: _selectTab,
      body: body,
    );
  }
}

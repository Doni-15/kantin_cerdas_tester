import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';
import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_application_detail_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_stall_detail_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_user_detail_page.dart';
import 'package:kantin_cerdas/shared/widgets/kc_async_route_loader.dart';

MaterialPageRoute<void> adminApplicationDetailRoute({
  required Future<AdminApplicationDto> Function() load,
}) => MaterialPageRoute<void>(
  builder: (_) => KcAsyncRouteLoader<AdminApplicationDto>(
    load: load,
    loadingMessage: 'Memuat detail pengajuan...',
    builder: (ctx, application, reload) => Consumer(
      builder: (_, ref, _) {
        final appState = ref.watch(adminApplicationsControllerProvider);
        final ctrl = ref.read(adminApplicationsControllerProvider.notifier);
        return AdminApplicationDetailPage(
          application: application,
          isMutating: appState.isMutating,
          errorMessage: appState.mutationErrorMessage,
          onApprove: () async {
            final updated = await ctrl.approveApplication(application.id);
            if (updated != null) {
              unawaited(
                ref
                    .read(adminDashboardControllerProvider.notifier)
                    .loadDashboard(),
              );
              if (ctx.mounted) reload();
            }
          },
          onReject: (reason) async {
            final updated = await ctrl.rejectApplication(
              application.id,
              reason,
            );
            if (updated != null) {
              unawaited(
                ref
                    .read(adminDashboardControllerProvider.notifier)
                    .loadDashboard(),
              );
              if (ctx.mounted) reload();
            }
          },
        );
      },
    ),
  ),
);

MaterialPageRoute<void> adminUserDetailRoute({
  required Future<AdminUserDto> Function() load,
}) => MaterialPageRoute<void>(
  builder: (_) => KcAsyncRouteLoader<AdminUserDto>(
    load: load,
    loadingMessage: 'Memuat detail pengguna...',
    builder: (ctx, user, reload) => Consumer(
      builder: (_, ref, _) {
        final usersState = ref.watch(adminUsersControllerProvider);
        final ctrl = ref.read(adminUsersControllerProvider.notifier);
        return AdminUserDetailPage(
          user: user,
          isMutating: usersState.isMutating,
          errorMessage: usersState.mutationErrorMessage,
          onDeactivate: (reason) async {
            final updated = await ctrl.deactivateUser(user.id, reason);
            if (updated != null && ctx.mounted) reload();
          },
          onReactivate: () async {
            final updated = await ctrl.reactivateUser(user.id);
            if (updated != null && ctx.mounted) reload();
          },
        );
      },
    ),
  ),
);

MaterialPageRoute<void> adminStallDetailRoute({
  required Future<AdminStallDto> Function() load,
}) => MaterialPageRoute<void>(
  builder: (_) => KcAsyncRouteLoader<AdminStallDto>(
    load: load,
    loadingMessage: 'Memuat detail kantin...',
    builder: (_, stall, _) => AdminStallDetailPage(stall: stall),
  ),
);

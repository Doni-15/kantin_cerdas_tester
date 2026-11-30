import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';

void preloadAdminSessionResources(WidgetRef ref) {
  unawaited(
    ref.read(adminDashboardControllerProvider.notifier).loadDashboard(),
  );
}

void resetAdminSessionResources(WidgetRef ref) {
  ref.invalidate(adminDashboardControllerProvider);
  ref.invalidate(adminApplicationsControllerProvider);
  ref.invalidate(adminUsersControllerProvider);
  ref.invalidate(adminStallsControllerProvider);
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';

void preloadOwnerSessionResources(WidgetRef ref) {
  unawaited(
    ref.read(ownerDashboardControllerProvider.notifier).loadDashboard(),
  );
}

void resetOwnerSessionResources(WidgetRef ref) {
  ref.invalidate(ownerDashboardControllerProvider);
  ref.invalidate(ownerCategoriesControllerProvider);
  ref.invalidate(ownerMenusControllerProvider);
  ref.invalidate(ownerOrdersControllerProvider);
}

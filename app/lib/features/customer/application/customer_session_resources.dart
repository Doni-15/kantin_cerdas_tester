import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_media.dart';

void preloadCustomerSessionResources(WidgetRef ref, {bool includeCart = true}) {
  unawaited(ref.read(customerHomeControllerProvider.notifier).loadStalls());
  if (includeCart) {
    unawaited(ref.read(customerCartControllerProvider.notifier).loadCart());
  }
}

void resetCustomerSessionResources(WidgetRef ref) {
  ref.invalidate(customerHomeControllerProvider);
  ref.invalidate(customerCartControllerProvider);
  ref.invalidate(customerCheckoutControllerProvider);
  ref.invalidate(customerSearchControllerProvider);
  ref.invalidate(customerOrdersControllerProvider);
  ref.invalidate(customerOwnerApplicationControllerProvider);
}

void resetCustomerSessionMedia(WidgetRef ref) {
  ref.invalidate(customerPhotoProvider);
}

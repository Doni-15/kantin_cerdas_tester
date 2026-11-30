import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/checkout_attempt_store.dart';

final checkoutAttemptStoreProvider = Provider((ref) {
  final account = ref.watch(
    authControllerProvider.select((s) => s.account?.id),
  );
  final base = ref.watch(kcAppConfigProvider).apiV1BaseUri;
  if (account == null) throw StateError('Sesi checkout diperlukan.');
  return CheckoutAttemptStore('$base/$account');
});

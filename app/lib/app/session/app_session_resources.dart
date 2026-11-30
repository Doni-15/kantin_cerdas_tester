import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/app/app_bootstrap_controller.dart';
import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/network/kc_request_deduplicator.dart';
import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/features/admin/application/admin_session_resources.dart';
import 'package:kantin_cerdas/features/ai/application/ai_session_resources.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_photo_providers.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_session_resources.dart';
import 'package:kantin_cerdas/features/owner/application/owner_session_resources.dart';

void preloadRoleSessionResources(
  WidgetRef ref,
  AuthAccountDto account,
  int generation,
) {
  final bootstrap = ref.read(appBootstrapControllerProvider);
  final bootstrapHandlesPreload =
      bootstrap.phase == AppBootstrapPhase.checkingSession ||
      bootstrap.phase == AppBootstrapPhase.preloadingData ||
      bootstrap.hasPreloaded(
        accountId: account.id,
        role: account.role,
        epoch: generation,
      );

  if (account.role == KcAccountRole.customer ||
      account.role == KcAccountRole.owner) {
    restoreAiSessionHistory(ref, account.id);
  }

  // Muat data awal sesuai role otoritatif backend jika tidak sedang/sudah
  // di-preload oleh Fase 2 AppBootstrapController.
  if (!bootstrapHandlesPreload) {
    switch (account.role) {
      case KcAccountRole.customer:
        preloadCustomerSessionResources(ref, includeCart: true);
      case KcAccountRole.owner:
        preloadOwnerSessionResources(ref);
        preloadCustomerSessionResources(ref, includeCart: false);
      case KcAccountRole.admin:
        preloadAdminSessionResources(ref);
    }
  }
}

/// Membersihkan seluruh state & cache berbasis sesi SETELAH `AuthState`
/// berubah menjadi unauthenticated agar tidak memicu fetch dengan sesi lama.
void resetAllSessionScopedResources({
  required WidgetRef ref,
  required BuildContext context,
  required String? previousUserId,
  required VoidCallback onResetPush,
}) {
  onResetPush();
  ref.read(kcAccountMediaCacheProvider).clearAll();
  ref.read(kcRequestDeduplicatorProvider).clear();
  ref.read(appBootstrapControllerProvider.notifier).reset();
  clearAiSessionHistory(ref, previousUserId);
  ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
  if (!ref.read(authControllerProvider).isLoggingOut) {
    ref.read(kcOwnerInCustomerModeProvider.notifier).reset();
  }

  // Invalidasi seluruh 15 domain NotifierProvider (Customer, Owner, Admin, AI).
  resetCustomerSessionResources(ref);
  resetOwnerSessionResources(ref);
  resetAdminSessionResources(ref);
  resetAiSessionResources(ref);

  // Invalidasi provider media & bersihkan cache gambar Flutter (live + decoded).
  ref.invalidate(savedProfilePhotoProvider);
  resetCustomerSessionMedia(ref);
  PaintingBinding.instance.imageCache.clear();
  PaintingBinding.instance.imageCache.clearLiveImages();
}

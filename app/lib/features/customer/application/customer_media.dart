import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';

final customerPhotoProvider = FutureProvider.autoDispose
    .family<MemoryImage?, ({String id, bool stall})>((ref, item) async {
      final token = ref.watch(
        authControllerProvider.select(
          (s) => s.isLoggingOut ? null : s.session?.accessToken,
        ),
      );
      if (token == null) return null;
      final epoch = ref.read(kcSessionEpochProvider).current;
      final repo = ref.read(customerRepositoryProvider);
      final bytes = item.stall
          ? await repo.getStallPhoto(bearerToken: token, stallId: item.id)
          : await repo.getMenuPhoto(bearerToken: token, menuId: item.id);
      if (!ref.mounted || !ref.read(kcSessionEpochProvider).isValid(epoch)) {
        return null;
      }
      return bytes == null ? null : MemoryImage(bytes);
    });

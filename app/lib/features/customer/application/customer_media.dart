import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';

final customerPhotoProvider = FutureProvider.autoDispose
    .family<MemoryImage?, ({String id, bool stall})>((ref, item) async {
      final accountId = ref.watch(
        authControllerProvider.select(
          (s) => s.isLoggingOut ? null : s.account?.id,
        ),
      );
      if (accountId == null || accountId.isEmpty) return null;

      final envOrigin = ref.read(kcAppConfigProvider).apiBaseUrl;
      final mediaCache = ref.read(kcAccountMediaCacheProvider);
      final resourceKey = '${item.stall ? 'stall' : 'menu'}:${item.id}';
      final cached = mediaCache.get(
        envOrigin: envOrigin,
        accountId: accountId,
        resourceKey: resourceKey,
      );
      if (cached != null) return MemoryImage(cached);

      final token = ref.read(authControllerProvider).session?.accessToken;
      if (token == null || token.isEmpty) return null;
      final epoch = ref.read(kcSessionEpochProvider).current;
      final repo = ref.read(customerRepositoryProvider);
      final bytes = item.stall
          ? await repo.getStallPhoto(bearerToken: token, stallId: item.id)
          : await repo.getMenuPhoto(bearerToken: token, menuId: item.id);
      if (!ref.mounted || !ref.read(kcSessionEpochProvider).isValid(epoch)) {
        return null;
      }
      final currentAccountId = ref.read(authControllerProvider).account?.id;
      if (currentAccountId != accountId || bytes == null || bytes.isEmpty) {
        return null;
      }
      mediaCache.put(
        envOrigin: envOrigin,
        accountId: accountId,
        resourceKey: resourceKey,
        bytes: bytes,
      );
      return MemoryImage(bytes);
    });

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

final authPhotoPreviewProvider = Provider<ImageProvider<Object>?>((ref) {
  final state = ref.watch(authControllerProvider);
  if (state.pendingPhotoBytes != null) {
    return MemoryImage(state.pendingPhotoBytes!);
  }
  if (state.profilePhotoBytes != null) {
    return MemoryImage(state.profilePhotoBytes!);
  }
  final googlePhoto = state.account?.googlePhoto;
  if (state.usingGoogleDefaultPhoto && googlePhoto != null) {
    return NetworkImage(googlePhoto.toString());
  }
  return null;
});

final savedProfilePhotoProvider = FutureProvider<ImageProvider<Object>?>((
  ref,
) async {
  final saved = ref.watch(
    authControllerProvider.select((s) => s.profilePhotoBytes),
  );
  if (saved != null) return MemoryImage(saved);
  final scope = ref.watch(
    authControllerProvider.select(
      (s) => s.isLoggingOut
          ? null
          : (accountId: s.account?.id, hasPhoto: s.account?.hasPhoto == true),
    ),
  );
  final accountId = scope?.accountId;
  if (accountId == null || accountId.isEmpty || scope?.hasPhoto != true) {
    return null;
  }

  final envOrigin = ref.read(kcAppConfigProvider).apiBaseUrl;
  final mediaCache = ref.read(kcAccountMediaCacheProvider);
  final cached = mediaCache.get(
    envOrigin: envOrigin,
    accountId: accountId,
    resourceKey: 'profile_photo',
  );
  if (cached != null) return MemoryImage(cached);

  final token = ref.read(authControllerProvider).session?.accessToken;
  if (token == null || token.isEmpty) return null;

  final epoch = ref.read(kcSessionEpochProvider).current;
  final bytes = await ref
      .read(authRepositoryProvider)
      .getProfilePhoto(accessToken: token);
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
    resourceKey: 'profile_photo',
    bytes: bytes,
  );
  return MemoryImage(bytes);
});

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/owner/data/owner_photo_picker.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';

typedef OwnerPhotoTarget = ({String id, bool stall});

String? _watchOwner(Ref ref) => ref.watch(
  authControllerProvider.select((auth) {
    final account = auth.account;
    if (!auth.isAuthenticated ||
        auth.isLoggingOut ||
        account?.role != KcAccountRole.owner) {
      return null;
    }
    return account?.id;
  }),
);

String _resourceKey(OwnerPhotoTarget target) =>
    '${target.stall ? 'owner-stall' : 'owner-menu'}:${target.id}';

final ownerPhotoProvider = FutureProvider.autoDispose
    .family<MemoryImage?, OwnerPhotoTarget>((ref, target) async {
      final accountId = _watchOwner(ref);
      final token = ref.read(authControllerProvider).session?.accessToken;
      final epoch = ref.read(kcSessionEpochProvider);
      if (accountId == null || token == null || epoch.isTerminating) {
        return null;
      }
      final capturedEpoch = epoch.current;
      final origin = ref.read(kcAppConfigProvider).apiBaseUrl;
      final cache = ref.read(kcAccountMediaCacheProvider);
      final key = _resourceKey(target);
      final cached = cache.get(
        envOrigin: origin,
        accountId: accountId,
        resourceKey: key,
      );
      if (cached != null) return MemoryImage(cached);

      final repo = ref.read(ownerRepositoryProvider);
      final bytes = target.stall
          ? await repo.getStallPhoto(bearerToken: token)
          : await repo.getMenuPhoto(bearerToken: token, menuId: target.id);
      if (!ref.mounted ||
          !epoch.isValid(capturedEpoch) ||
          bytes == null ||
          bytes.isEmpty) {
        return null;
      }
      cache.put(
        envOrigin: origin,
        accountId: accountId,
        resourceKey: key,
        bytes: bytes,
      );
      return MemoryImage(bytes);
    });

typedef OwnerPhotoDraft = ({
  OwnerPhoto? photo,
  bool picking,
  bool uploading,
  String? error,
});

final ownerPhotoDraftProvider = NotifierProvider.autoDispose
    .family<OwnerPhotoDraftController, OwnerPhotoDraft, Object>(
      OwnerPhotoDraftController.new,
    );

class OwnerPhotoDraftController extends Notifier<OwnerPhotoDraft> {
  OwnerPhotoDraftController(Object _);

  OwnerPhotoTarget? _unconfirmedTarget;

  static const _empty = (
    photo: null,
    picking: false,
    uploading: false,
    error: null,
  );

  @override
  OwnerPhotoDraft build() {
    _watchOwner(ref);
    _unconfirmedTarget = null;
    return _empty;
  }

  Future<void> pick() async {
    if (state.picking || state.uploading) return;
    final operationRef = ref;
    final epoch = operationRef.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final capturedEpoch = epoch.current;
    final previous = state.photo;
    state = (photo: previous, picking: true, uploading: false, error: null);
    OwnerPhoto? selected;
    String? error;
    try {
      selected = await operationRef.read(ownerPhotoPickerProvider).pick();
    } on FormatException catch (failure) {
      error = failure.message;
    } catch (_) {
      error = 'Foto tidak dapat dibuka. Pilih berkas lain atau coba lagi.';
    }
    if (!operationRef.mounted || !epoch.isValid(capturedEpoch)) return;
    state = (
      photo: selected ?? previous,
      picking: false,
      uploading: false,
      error: error,
    );
  }

  OwnerPhotoTarget? discard() {
    if (state.picking || state.uploading) return null;
    final target = _unconfirmedTarget;
    final accountId = ref.read(authControllerProvider).account?.id;
    _unconfirmedTarget = null;
    if (target != null && accountId != null) {
      final origin = ref.read(kcAppConfigProvider).apiBaseUrl;
      final cache = ref.read(kcAccountMediaCacheProvider);
      cache.remove(
        envOrigin: origin,
        accountId: accountId,
        resourceKey: _resourceKey(target),
      );
      _dropCatalogPhoto(cache, origin, accountId, target);
      ref.invalidate(ownerPhotoProvider(target));
    }
    state = _empty;
    return target;
  }

  void _dropCatalogPhoto(
    KcAccountMediaCache cache,
    String origin,
    String accountId,
    OwnerPhotoTarget target,
  ) {
    cache.remove(
      envOrigin: origin,
      accountId: accountId,
      resourceKey: '${target.stall ? 'stall' : 'menu'}:${target.id}',
    );
  }

  Future<bool> upload(OwnerPhotoTarget target) async {
    if (state.picking || state.uploading) return false;
    final photo = state.photo;
    if (photo == null) return true;
    final operationRef = ref;
    final epoch = operationRef.read(kcSessionEpochProvider);
    final auth = operationRef.read(authControllerProvider);
    final account = auth.account;
    final token = auth.session?.accessToken;
    if (epoch.isTerminating ||
        !auth.isAuthenticated ||
        auth.isLoggingOut ||
        account == null ||
        account.role != KcAccountRole.owner ||
        token == null) {
      return false;
    }
    final capturedEpoch = epoch.current;
    final repo = operationRef.read(ownerRepositoryProvider);
    state = (photo: photo, picking: false, uploading: true, error: null);
    try {
      final normalized = target.stall
          ? await repo.uploadStallPhoto(
              bearerToken: token,
              bytes: photo.bytes,
              contentType: photo.contentType,
            )
          : await repo.uploadMenuPhoto(
              bearerToken: token,
              menuId: target.id,
              bytes: photo.bytes,
              contentType: photo.contentType,
            );
      if (!operationRef.mounted || !epoch.isValid(capturedEpoch)) return false;
      final origin = operationRef.read(kcAppConfigProvider).apiBaseUrl;
      final cache = operationRef.read(kcAccountMediaCacheProvider);
      cache.put(
        envOrigin: origin,
        accountId: account.id,
        resourceKey: _resourceKey(target),
        bytes: normalized,
      );
      _dropCatalogPhoto(cache, origin, account.id, target);
      operationRef.invalidate(ownerPhotoProvider(target));
      _unconfirmedTarget = null;
      state = _empty;
      return true;
    } catch (failure) {
      if (!operationRef.mounted || !epoch.isValid(capturedEpoch)) return false;
      final uncertain =
          failure is! KcApiException ||
          failure.isNetworkError ||
          failure.statusCode >= 500;
      if (uncertain) _unconfirmedTarget = target;
      final message = uncertain
          ? 'Hasil unggah foto belum dapat dipastikan. Simpan kembali untuk mencoba lagi.'
          : failure.safeUserMessage;
      state = (
        photo: photo,
        picking: false,
        uploading: false,
        error: 'Data tersimpan. $message',
      );
      return false;
    }
  }
}

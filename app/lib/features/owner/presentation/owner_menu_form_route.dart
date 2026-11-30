import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/application/owner_media.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_menu_form_page.dart';

void pushOwnerMenuForm({
  required WidgetRef ref,
  required NavigatorState? Function() readNavigator,
  required ValueChanged<({String id, bool stall})> invalidateCustomerPhoto,
  OwnerMenuDto? existing,
}) {
  ref.read(ownerMenusControllerProvider.notifier).clearError();
  final photoScope = ownerPhotoDraftProvider(Object());
  var savedMenuId = existing?.id;
  unawaited(
    ref.read(ownerCategoriesControllerProvider.notifier).ensureLoaded(),
  );
  readNavigator()?.push<void>(
    MaterialPageRoute<void>(
      builder: (_) => Consumer(
        builder: (ctx, ref, _) {
          final catState = ref.watch(ownerCategoriesControllerProvider);
          final menuState = ref.watch(ownerMenusControllerProvider);
          final ctrl = ref.read(ownerMenusControllerProvider.notifier);
          final draft = ref.watch(photoScope);
          final photoCtrl = ref.read(photoScope.notifier);
          final currentMenu =
              menuState.activeMenus
                  .where((menu) => menu.id == savedMenuId)
                  .firstOrNull ??
              existing;
          return OwnerMenuFormPage(
            categories: catState.items,
            existingMenu: existing,
            isSaving: menuState.isMutating || draft.uploading,
            errorMessage: menuState.errorMessage,
            onPickPhoto: photoCtrl.pick,
            onDiscardPhoto: () {
              final target = photoCtrl.discard();
              if (target != null) {
                invalidateCustomerPhoto(target);
                unawaited(ctrl.loadMenus());
              }
            },
            hasPendingPhoto: draft.photo != null,
            isPickingPhoto: draft.picking,
            photoError: draft.error,
            photoProvider: draft.photo != null
                ? MemoryImage(draft.photo!.bytes)
                : currentMenu != null && currentMenu.hasPhoto
                ? ref
                      .watch(
                        ownerPhotoProvider((id: currentMenu.id, stall: false)),
                      )
                      .asData
                      ?.value
                : null,
            onSave:
                ({
                  required name,
                  required categoryId,
                  required price,
                  required isAvailable,
                  required description,
                }) async {
                  final menu = await ctrl.saveMenu(
                    menuId: savedMenuId,
                    name: name,
                    categoryId: categoryId,
                    price: price,
                    isAvailable: isAvailable,
                    description: description,
                  );
                  if (menu == null || !ctx.mounted) return false;
                  savedMenuId = menu.id;
                  if (ref.read(photoScope).photo != null) {
                    final target = (id: menu.id, stall: false);
                    final uploaded = await photoCtrl.upload(target);
                    if (!uploaded || !ctx.mounted) return false;
                    invalidateCustomerPhoto(target);
                    unawaited(ctrl.loadMenus());
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  return true;
                },
            onArchive: existing != null && !existing.isArchived
                ? () async {
                    final ok = await ctrl.archiveMenu(existing.id);
                    if (ok && ctx.mounted) Navigator.of(ctx).pop();
                  }
                : null,
            onRestore: existing != null && existing.isArchived
                ? () async {
                    final ok = await ctrl.restoreMenu(existing.id);
                    if (ok && ctx.mounted) Navigator.of(ctx).pop();
                  }
                : null,
          );
        },
      ),
    ),
  );
}

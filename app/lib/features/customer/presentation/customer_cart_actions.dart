import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';

Future<void> adjustCustomerStallMenuOptimistic(
  WidgetRef ref,
  BuildContext context,
  CatalogStallDto stall,
  CatalogMenuItemDto menu,
  int delta,
) async {
  final cartCtrl = ref.read(customerCartControllerProvider.notifier);
  final outcome = cartCtrl.adjustMenuQuantityOptimistic(
    stall: stall,
    menu: menu,
    delta: delta,
  );
  if (!context.mounted) return;
  if (outcome.status == CartAddStatus.requiresReplaceConfirmation) {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Ganti isi keranjang?',
      description:
          'Keranjang berisi menu dari kantin lain. Ganti dengan menu yang dipilih?',
      confirmLabel: 'Ganti Keranjang',
      isDestructive: true,
    );
    if (confirmed != true || !context.mounted) return;
    await addCustomerCartItem(ref, context, menu.id, 1, null, true);
    return;
  }
  if (outcome.errorMessage != null && outcome.errorMessage!.isNotEmpty) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(outcome.errorMessage!)));
  }
}

Future<bool> addCustomerCartItem(
  WidgetRef ref,
  BuildContext context,
  String menuId,
  int qty,
  String? note,
  bool replace,
) async {
  final cart = ref.read(customerCartControllerProvider.notifier);
  Future<CartAddOutcome> add(bool confirmed) => cart.addItem(
    menuItemId: menuId,
    quantity: qty,
    itemNote: note,
    replaceStall: confirmed,
  );
  var result = await add(replace);
  if (!context.mounted) return false;
  if (result.status == CartAddStatus.requiresReplaceConfirmation && !replace) {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Ganti isi keranjang?',
      description:
          'Keranjang berisi menu dari kantin lain. Ganti dengan menu yang dipilih?',
      confirmLabel: 'Ganti Keranjang',
      isDestructive: true,
    );
    if (confirmed != true || !context.mounted) return false;
    result = await add(true);
  }
  if (context.mounted && result.errorMessage != null) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(result.errorMessage!)));
  }
  return result.status == CartAddStatus.added;
}

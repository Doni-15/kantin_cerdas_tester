import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Kartu horizontal ringkas menu (`UI-CUSTOMER-002` & `UI-CUSTOMER-008`):
/// foto opsional kiri, nama, deskripsi bila ada, baris harga sejajar kontrol
/// kuantitas inline (`Tambah` <-> `- qty +`), serta indikator eksplisit untuk
/// menu **Habis** (tanpa badge ramai pada setiap menu tersedia).
class CompactMenuCard extends StatelessWidget {
  const CompactMenuCard({
    super.key,
    required this.menu,
    required this.onTap,
    this.onAddPressed,
    this.onIncrementPressed,
    this.onDecrementPressed,
    this.cartQuantity = 0,
    this.isMutating = false,
    this.canOrder = true,
    this.showStallName = false,
    this.photoProvider,
  });

  final CatalogMenuItemDto menu;
  final VoidCallback onTap;
  final VoidCallback? onAddPressed;
  final VoidCallback? onIncrementPressed;
  final VoidCallback? onDecrementPressed;
  final int cartQuantity;
  final bool isMutating;
  final bool canOrder;
  final bool showStallName;
  final ImageProvider<Object>? photoProvider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final showAction =
        onAddPressed != null ||
        onIncrementPressed != null ||
        onDecrementPressed != null;
    final canIncrement = menu.isAvailable && canOrder && !isMutating;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(KcSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(KcRadius.control),
                child: Container(
                  width: 68,
                  height: 68,
                  color: colors.surfaceContainer,
                  child: photoProvider != null
                      ? Image(
                          image: photoProvider!,
                          fit: BoxFit.cover,
                          semanticLabel: 'Foto ${menu.name}',
                          errorBuilder: (_, _, _) => Icon(
                            Icons.restaurant_menu_outlined,
                            color: colors.onSurfaceVariant,
                            semanticLabel: 'Foto menu',
                          ),
                        )
                      : Icon(
                          Icons.restaurant_menu_outlined,
                          color: colors.onSurfaceVariant,
                          semanticLabel: 'Foto menu',
                        ),
                ),
              ),
              const SizedBox(width: KcSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      menu.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: menu.isAvailable
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                      ),
                    ),
                    if (showStallName &&
                        menu.stallName != null &&
                        menu.stallName!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        menu.stallName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (menu.description.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        menu.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (!menu.isAvailable ||
                        (showStallName && !menu.stallIsOpen)) ...[
                      const SizedBox(height: KcSpacing.xs / 2),
                      Wrap(
                        spacing: KcSpacing.xs,
                        runSpacing: KcSpacing.xs / 2,
                        children: [
                          if (!menu.isAvailable)
                            const KcStatusText(
                              label: 'Habis',
                              tone: KcStatusTone.error,
                            ),
                          if (showStallName && !menu.stallIsOpen)
                            const KcStatusText(
                              label: 'Kantin Tutup',
                              tone: KcStatusTone.neutral,
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: KcSpacing.xs),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: KcSpacing.xs,
                        runSpacing: KcSpacing.xs,
                        children: [
                          Text(
                            KcFormatters.idr(menu.price),
                            style: textTheme.titleSmall?.copyWith(
                              color: menu.isAvailable
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                          if (showAction)
                            _InlineQuantityControl(
                              menuName: menu.name,
                              quantity: cartQuantity,
                              isMutating: isMutating,
                              canIncrement: canIncrement,
                              onAddPressed: onAddPressed,
                              onIncrementPressed:
                                  onIncrementPressed ?? onAddPressed,
                              onDecrementPressed: onDecrementPressed,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineQuantityControl extends StatelessWidget {
  const _InlineQuantityControl({
    required this.menuName,
    required this.quantity,
    required this.isMutating,
    required this.canIncrement,
    required this.onAddPressed,
    required this.onIncrementPressed,
    required this.onDecrementPressed,
  });

  final String menuName;
  final int quantity;
  final bool isMutating;
  final bool canIncrement;
  final VoidCallback? onAddPressed;
  final VoidCallback? onIncrementPressed;
  final VoidCallback? onDecrementPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    if (quantity <= 0) {
      final enabled = canIncrement && onAddPressed != null;
      return OutlinedButton(
        onPressed: enabled ? onAddPressed : null,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(
            horizontal: KcSpacing.md,
            vertical: KcSpacing.xs / 2,
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        child: isMutating
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.primary,
                ),
              )
            : const Text('Tambah'),
      );
    }

    final decrementEnabled = !isMutating && onDecrementPressed != null;
    final incrementEnabled = canIncrement && onIncrementPressed != null;

    return Semantics(
      label: '$quantity $menuName di keranjang',
      child: Container(
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(KcRadius.control),
          border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: decrementEnabled ? onDecrementPressed : null,
              tooltip: quantity == 1
                  ? 'Hapus $menuName dari keranjang'
                  : 'Kurangi jumlah $menuName',
              style: IconButton.styleFrom(
                foregroundColor: colors.onPrimaryContainer,
                disabledForegroundColor: colors.onSurface.withValues(
                  alpha: 0.38,
                ),
                minimumSize: const Size(36, 36),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              icon: const Icon(Icons.remove_rounded, size: 18),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 24),
              child: Center(
                child: isMutating
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.onPrimaryContainer,
                        ),
                      )
                    : Text(
                        '$quantity',
                        textAlign: TextAlign.center,
                        style: textTheme.labelLarge?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            IconButton(
              onPressed: incrementEnabled ? onIncrementPressed : null,
              tooltip: 'Tambah jumlah $menuName',
              style: IconButton.styleFrom(
                foregroundColor: colors.onPrimaryContainer,
                disabledForegroundColor: colors.onSurface.withValues(
                  alpha: 0.38,
                ),
                minimumSize: const Size(36, 36),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

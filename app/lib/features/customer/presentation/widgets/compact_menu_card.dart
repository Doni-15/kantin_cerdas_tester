import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Kartu horizontal ringkas menu (`UI-CUSTOMER-002` & `UI-CUSTOMER-008`):
/// foto opsional kiri, nama, harga IDR, deskripsi bila ada, label Tersedia/Habis,
/// dan tombol Tambah opsional (disabled bila Habis atau kantin tidak menerima pesanan).
class CompactMenuCard extends StatelessWidget {
  const CompactMenuCard({
    super.key,
    required this.menu,
    required this.onTap,
    this.onAddPressed,
    this.canOrder = true,
    this.showStallName = false,
    this.photoProvider,
  });

  final CatalogMenuItemDto menu;
  final VoidCallback onTap;
  final VoidCallback? onAddPressed;
  final bool canOrder;
  final bool showStallName;
  final ImageProvider<Object>? photoProvider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final addEnabled = menu.isAvailable && canOrder && onAddPressed != null;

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
                        color: colors.onSurface,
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
                    const SizedBox(height: KcSpacing.xs),
                    Wrap(
                      spacing: KcSpacing.xs,
                      runSpacing: KcSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          KcFormatters.idr(menu.price),
                          style: textTheme.titleSmall?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                        KcStatusText(
                          label: menu.isAvailable ? 'Tersedia' : 'Habis',
                          tone: menu.isAvailable
                              ? KcStatusTone.success
                              : KcStatusTone.error,
                        ),
                        if (showStallName && !menu.stallIsOpen)
                          const KcStatusText(
                            label: 'Kantin Tutup',
                            tone: KcStatusTone.neutral,
                          ),
                      ],
                    ),
                    if (onAddPressed != null) ...[
                      const SizedBox(height: KcSpacing.xs),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: KcSizes.minimumTouchTarget,
                          ),
                          child: OutlinedButton(
                            onPressed: addEnabled ? onAddPressed : null,
                            child: const Text('Tambah'),
                          ),
                        ),
                      ),
                    ],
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

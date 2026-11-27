import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Kartu horizontal ringkas kantin (`UI-CUSTOMER-001` & `UI-CUSTOMER-008`):
/// foto/placeholder kiri, nama, lokasi, status Buka/Tutup, affordance buka kanan.
class CompactStallCard extends StatelessWidget {
  const CompactStallCard({
    super.key,
    required this.stall,
    required this.onTap,
    this.photoProvider,
  });

  final CatalogStallDto stall;
  final VoidCallback onTap;
  final ImageProvider<Object>? photoProvider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(KcSpacing.sm),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(KcRadius.control),
                child: Container(
                  width: 64,
                  height: 64,
                  color: colors.surfaceContainer,
                  child: photoProvider != null
                      ? Image(
                          image: photoProvider!,
                          fit: BoxFit.cover,
                          semanticLabel: 'Foto ${stall.name}',
                          errorBuilder: (_, _, _) => Icon(
                            Icons.storefront_outlined,
                            color: colors.onSurfaceVariant,
                            semanticLabel: 'Foto kantin',
                          ),
                        )
                      : Icon(
                          Icons.storefront_outlined,
                          color: colors.onSurfaceVariant,
                          semanticLabel: 'Foto kantin',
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
                      stall.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    if (stall.block.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        stall.block,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: KcSpacing.xs),
                    KcStatusText(
                      label: stall.isOpen ? 'Buka' : 'Tutup',
                      tone: stall.isOpen
                          ? KcStatusTone.success
                          : KcStatusTone.neutral,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KcSpacing.xs),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.onSurfaceVariant,
                semanticLabel: 'Buka detail ${stall.name}',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

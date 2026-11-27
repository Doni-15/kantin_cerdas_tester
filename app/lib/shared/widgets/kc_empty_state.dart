import 'package:flutter/material.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Tampilan empty state seragam: 1 ikon relevan, 1 judul pendek,
/// serta deskripsi dan aksi opsional.
class KcEmptyState extends StatelessWidget {
  const KcEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.actionLabel,
    this.onAction,
    this.iconSemanticLabel,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         'actionLabel dan onAction harus diisi bersamaan atau keduanya null.',
       );

  final IconData icon;
  final String title;
  final String? description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? iconSemanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(KcSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(KcSpacing.md),
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                borderRadius: BorderRadius.circular(KcRadius.card),
              ),
              child: Icon(
                icon,
                size: 32,
                color: colors.onSurfaceVariant,
                semanticLabel: iconSemanticLabel ?? title,
              ),
            ),
            const SizedBox(height: KcSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(color: colors.onSurface),
            ),
            if (description != null) ...[
              const SizedBox(height: KcSpacing.xs),
              Text(
                description!,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: KcSpacing.md),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                child: OutlinedButton(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

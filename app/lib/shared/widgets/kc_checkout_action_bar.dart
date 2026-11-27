import 'package:flutter/material.dart';

import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Bilah aksi checkout SafeArea: menampilkan total harga IDR,
/// peringatan blocker opsional, dan 1 CTA utama.
class KcCheckoutActionBar extends StatelessWidget {
  const KcCheckoutActionBar({
    super.key,
    required this.totalAmount,
    required this.actionLabel,
    required this.onAction,
    this.totalLabel = 'Total bayar tunai',
    this.loadingLabel,
    this.blockerMessage,
    this.isLoading = false,
    this.isDisabled = false,
  });

  final int totalAmount;
  final String actionLabel;
  final VoidCallback? onAction;
  final String totalLabel;
  final String? loadingLabel;
  final String? blockerMessage;
  final bool isLoading;
  final bool isDisabled;

  bool get _hasBlocker =>
      blockerMessage != null && blockerMessage!.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final effectiveOnAction = (_hasBlocker || isDisabled) ? null : onAction;

    return Material(
      color: colors.surfaceContainerLow,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              KcSpacing.pageHorizontal,
              KcSpacing.sm,
              KcSpacing.pageHorizontal,
              KcSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_hasBlocker) ...[
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.all(KcSpacing.xs),
                      decoration: BoxDecoration(
                        color: colors.errorContainer,
                        borderRadius: BorderRadius.circular(KcRadius.small),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: colors.onErrorContainer,
                            semanticLabel: 'Peringatan',
                          ),
                          const SizedBox(width: KcSpacing.xs),
                          Expanded(
                            child: Text(
                              blockerMessage!.trim(),
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: KcSpacing.xs),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        totalLabel,
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: KcSpacing.sm),
                    Text(
                      KcFormatters.idr(totalAmount),
                      style: textTheme.titleMedium?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: KcSpacing.sm),
                KcPrimaryButton(
                  label: actionLabel,
                  loadingLabel: loadingLabel,
                  isLoading: isLoading,
                  onPressed: effectiveOnAction,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

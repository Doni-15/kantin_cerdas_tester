import 'package:flutter/material.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Tombol aksi utama full-width dengan proteksi anti double-tap saat loading
/// dan touch target minimal 48dp.
class KcPrimaryButton extends StatelessWidget {
  const KcPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.loadingLabel,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final String? loadingLabel;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final effectiveOnPressed = isLoading ? null : onPressed;

    final Widget child;
    if (isLoading) {
      final text = loadingLabel ?? label;
      child = Semantics(
        liveRegion: true,
        label: loadingLabel ?? 'Memproses',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: KcSpacing.md,
              height: KcSpacing.md,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: KcSpacing.xs),
            Flexible(
              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
    } else if (icon != null) {
      child = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: KcSpacing.xs),
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      );
    } else {
      child = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    }

    return SizedBox(
      width: double.infinity,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: KcSizes.minimumTouchTarget,
        ),
        child: FilledButton(onPressed: effectiveOnPressed, child: child),
      ),
    );
  }
}

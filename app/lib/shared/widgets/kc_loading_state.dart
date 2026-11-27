import 'package:flutter/material.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Indikator loading ringkas tanpa menampilkan angka atau data palsu.
class KcLoadingState extends StatelessWidget {
  const KcLoadingState({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Center(
      child: Semantics(
        liveRegion: true,
        label: message ?? 'Sedang memuat',
        child: Padding(
          padding: const EdgeInsets.all(KcSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              if (message != null) ...[
                const SizedBox(height: KcSpacing.md),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

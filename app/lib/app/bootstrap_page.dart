import 'package:flutter/material.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Halaman sementara untuk memverifikasi bootstrap aplikasi, KcTheme,
/// dan konfigurasi lokalisasi sebelum layar fitur pertama dibangun.
class BootstrapPage extends StatelessWidget {
  const BootstrapPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final statusColors = KcStatusColors.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(KcSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: statusColors.infoContainer,
                    borderRadius: BorderRadius.circular(KcRadius.pill),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: KcSpacing.sm,
                      vertical: KcSpacing.xs,
                    ),
                    child: Text(
                      'Fondasi Aplikasi',
                      style: textTheme.labelMedium?.copyWith(
                        color: statusColors.info,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: KcSpacing.md),
                Text(
                  'Kantin Cerdas',
                  style: textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: KcSpacing.xs),
                Text(
                  'Bootstrap aplikasi, tema, dan lokalisasi Indonesia aktif.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

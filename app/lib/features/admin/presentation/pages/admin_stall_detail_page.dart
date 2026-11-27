import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-ADMIN-004 — Detail Kantin Read-Only (STATUS: DRAFT).
///
/// Menampilkan informasi dasar kantin dengan penanda jelas
/// **"Hanya dapat dilihat oleh Admin"**. DILARANG ada tombol edit, buka/tutup,
/// publish, hapus, kelola menu, atau akses transaksi.
class AdminStallDetailPage extends StatelessWidget {
  const AdminStallDetailPage({
    super.key,
    required this.stall,
    this.photoProvider,
  });

  final AdminStallDto stall;
  final ImageProvider<Object>? photoProvider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Detail Kantin')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Penanda tegas read-only (ADMIN-004)
              Container(
                padding: const EdgeInsets.all(KcSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.surfaceContainer,
                  borderRadius: BorderRadius.circular(KcRadius.control),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: KcSpacing.xs),
                    Expanded(
                      child: Text(
                        'Hanya dapat dilihat oleh Admin',
                        style: textTheme.labelLarge?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KcSpacing.md),

              // Foto ringkas + identitas kantin
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(KcSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(KcRadius.control),
                        child: Container(
                          height: 140,
                          width: double.infinity,
                          color: colors.surfaceContainer,
                          child: photoProvider != null
                              ? Image(
                                  image: photoProvider!,
                                  fit: BoxFit.cover,
                                  semanticLabel: 'Foto ${stall.name}',
                                )
                              : Icon(
                                  Icons.storefront_outlined,
                                  size: 40,
                                  color: colors.onSurfaceVariant,
                                  semanticLabel: 'Foto ${stall.name}',
                                ),
                        ),
                      ),
                      const SizedBox(height: KcSpacing.md),
                      Text(stall.name, style: textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        '${stall.campus} · ${stall.block}',
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: KcSpacing.sm),
                      Wrap(
                        spacing: KcSpacing.xs,
                        runSpacing: KcSpacing.xs,
                        children: [
                          KcStatusText(
                            label: stall.isListed
                                ? 'Diterbitkan'
                                : 'Belum Diterbitkan',
                            tone: stall.isListed
                                ? KcStatusTone.info
                                : KcStatusTone.warning,
                          ),
                          if (stall.isListed)
                            KcStatusText(
                              label: stall.isOpen ? 'Buka' : 'Tutup',
                              tone: stall.isOpen
                                  ? KcStatusTone.success
                                  : KcStatusTone.neutral,
                            ),
                        ],
                      ),
                      if (stall.description.isNotEmpty) ...[
                        const SizedBox(height: KcSpacing.md),
                        Text(stall.description, style: textTheme.bodyMedium),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: KcSpacing.md),

              // Informasi Pemilik Kantin (status akun terpisah dari status Buka/Tutup)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(KcSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pemilik Kantin', style: textTheme.titleMedium),
                      const SizedBox(height: KcSpacing.xs),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stall.ownerName,
                                  style: textTheme.bodyLarge,
                                ),
                                if (stall.ownerEmail.isNotEmpty)
                                  Text(
                                    stall.ownerEmail,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          KcStatusText(
                            label: stall.ownerIsActive
                                ? 'Akun Aktif'
                                : 'Akun Nonaktif',
                            tone: stall.ownerIsActive
                                ? KcStatusTone.success
                                : KcStatusTone.error,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              if (stall.schedules.isNotEmpty) ...[
                const SizedBox(height: KcSpacing.md),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(KcSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Jam Operasional (Informatif)',
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: KcSpacing.xs),
                        for (final schedule in stall.schedules)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  schedule.dayLabel,
                                  style: textTheme.bodyMedium,
                                ),
                                Text(
                                  schedule.isOpenDay
                                      ? '${schedule.openTime ?? '-'} - ${schedule.closeTime ?? '-'}'
                                      : 'Tutup',
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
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

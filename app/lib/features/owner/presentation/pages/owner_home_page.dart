import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-OWNER-001 — Beranda Owner (STATUS: DRAFT).
///
/// Menampilkan state Owner baru ("Siapkan kantinmu"), draft belum terbit,
/// atau kantin terbit (status Diterbitkan + Buka/Tutup manual + ringkasan
/// angka aktif + daftar "Perlu Ditangani"). Tanpa grafik pendapatan/keuangan.
class OwnerHomePage extends StatelessWidget {
  const OwnerHomePage({
    super.key,
    required this.dashboardState,
    required this.onOpenAccount,
    required this.onOpenStallSetup,
    required this.onToggleStallOpen,
    required this.onOpenOrdersWithFilter,
    required this.onOpenOrderDetail,
    this.onRetry,
  });

  final OwnerDashboardState dashboardState;
  final VoidCallback onOpenAccount;
  final VoidCallback onOpenStallSetup;
  final ValueChanged<bool> onToggleStallOpen;
  final ValueChanged<KcOrderStatus?> onOpenOrdersWithFilter;
  final ValueChanged<OwnerOrderSummaryDto> onOpenOrderDetail;
  final VoidCallback? onRetry;

  Future<void> _confirmToggleOpen(
    BuildContext context,
    OwnerStallDto stall,
  ) async {
    if (dashboardState.isMutating) return;
    final nextOpen = !stall.isOpen;
    final confirmed = await KcConfirmSheet.show(
      context,
      title: nextOpen ? 'Buka kantin sekarang?' : 'Tutup kantin sementara?',
      description: nextOpen
          ? 'Kantin akan mulai menerima pesanan baru dari Customer.'
          : 'Kantin berhenti menerima pesanan baru. Pesanan aktif yang sudah masuk tetap dapat kamu tangani.',
      confirmLabel: nextOpen ? 'Buka Kantin' : 'Tutup Kantin',
      cancelLabel: 'Batal',
      isDestructive: !nextOpen,
    );
    if (confirmed == true && context.mounted && !dashboardState.isMutating) {
      onToggleStallOpen(nextOpen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final data = dashboardState.dashboard;

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              KcSpacing.pageHorizontal,
              KcSpacing.md,
              KcSpacing.pageHorizontal,
              KcSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Beranda',
                    style: textTheme.headlineLarge?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onOpenAccount,
                  tooltip: 'Akun Owner',
                  constraints: const BoxConstraints(
                    minWidth: KcSizes.minimumTouchTarget,
                    minHeight: KcSizes.minimumTouchTarget,
                  ),
                  icon: const Icon(
                    Icons.person_outline_rounded,
                    semanticLabel: 'Akun Owner',
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _buildBody(
              context: context,
              data: data,
              colors: colors,
              textTheme: textTheme,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required OwnerDashboardDto? data,
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    if (dashboardState.isLoading && data == null) {
      return const KcLoadingState(message: 'Memuat beranda kantin...');
    }
    if (dashboardState.errorMessage != null && data == null) {
      return KcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Gagal memuat beranda',
        description: dashboardState.errorMessage,
        actionLabel: onRetry != null ? 'Coba Lagi' : null,
        onAction: onRetry,
      );
    }

    final stall = data?.stall;
    // 1. Owner baru (belum punya kantin)
    if (stall == null) {
      return KcEmptyState(
        icon: Icons.storefront_outlined,
        title: 'Siapkan kantinmu',
        description:
            'Lengkapi profil kantin dan tambahkan minimal 1 menu Tersedia sebelum menerbitkan kantin.',
        actionLabel: 'Mulai Buat Kantin',
        onAction: onOpenStallSetup,
      );
    }

    // 2. Kantin masih draft (belum diterbitkan)
    if (!stall.isListed) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(KcSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(stall.name, style: textTheme.titleLarge),
                    ),
                    const KcStatusText(
                      label: 'Belum Diterbitkan',
                      tone: KcStatusTone.warning,
                    ),
                  ],
                ),
                const SizedBox(height: KcSpacing.xs),
                Text(
                  '${stall.campus} · ${stall.block}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KcSpacing.sm),
                Text(
                  'Kantin masih berstatus draft dan belum tampil di katalog Customer. Lengkapi profil dan minimal 1 menu Tersedia untuk menerbitkan.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KcSpacing.md),
                KcPrimaryButton(
                  label: 'Lanjutkan Pengaturan',
                  onPressed: onOpenStallSetup,
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 3. Kantin sudah diterbitkan
    final counts = data!.activeCounts;
    final attention = data.attentionOrders;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        KcSpacing.pageHorizontal,
        KcSpacing.sm,
        KcSpacing.pageHorizontal,
        KcSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Satu permukaan identitas kantin + tombol manual Buka/Tutup
          Card(
            child: Padding(
              padding: const EdgeInsets.all(KcSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(stall.name, style: textTheme.titleLarge),
                  const SizedBox(height: 2),
                  Text(
                    '${stall.campus} · ${stall.block}',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: KcSpacing.sm),
                  Wrap(
                    spacing: KcSpacing.xs,
                    runSpacing: KcSpacing.xs,
                    children: [
                      const KcStatusText(
                        label: 'Diterbitkan',
                        tone: KcStatusTone.info,
                      ),
                      KcStatusText(
                        label: stall.isOpen ? 'Buka' : 'Tutup',
                        tone: stall.isOpen
                            ? KcStatusTone.success
                            : KcStatusTone.neutral,
                      ),
                    ],
                  ),
                  const SizedBox(height: KcSpacing.md),
                  KcPrimaryButton(
                    label: stall.isOpen ? 'Tutup Kantin' : 'Buka Kantin',
                    isLoading: dashboardState.isMutating,
                    onPressed: () => _confirmToggleOpen(context, stall),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: KcSpacing.md),

          // Deret angka aktif ringkas (tanpa grafik pendapatan/keuangan)
          Material(
            color: colors.surfaceContainerLow,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KcRadius.card),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _CountTile(
                      label: 'Menunggu',
                      count: counts.menungguKonfirmasi,
                      onTap: () => onOpenOrdersWithFilter(
                        KcOrderStatus.menungguKonfirmasi,
                      ),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: _CountTile(
                      label: 'Diproses',
                      count: counts.diproses,
                      onTap: () =>
                          onOpenOrdersWithFilter(KcOrderStatus.diproses),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: _CountTile(
                      label: 'Siap Diambil',
                      count: counts.siapDiambil,
                      onTap: () =>
                          onOpenOrdersWithFilter(KcOrderStatus.siapDiambil),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: KcSpacing.lg),

          // Bagian "Perlu Ditangani"
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Perlu Ditangani', style: textTheme.titleMedium),
              TextButton(
                onPressed: () => onOpenOrdersWithFilter(null),
                child: const Text('Lihat Semua'),
              ),
            ],
          ),
          const SizedBox(height: KcSpacing.xs),
          if (attention.isEmpty)
            const KcEmptyState(
              icon: Icons.check_circle_outline_rounded,
              title: 'Tidak ada pesanan mendesak',
              description: 'Pesanan baru yang masuk akan tampil di sini.',
            )
          else
            Material(
              color: colors.surfaceContainerLow,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KcRadius.card),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < attention.length; i++) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      title: Text(
                        '${attention[i].customerName} · #${attention[i].orderNumber}',
                      ),
                      subtitle: Text(
                        '${attention[i].itemSummary} · ${KcFormatters.idr(attention[i].totalAmount)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: KcStatusText(
                        label: attention[i].status.label,
                        tone: attention[i].status.statusTone,
                      ),
                      onTap: () => onOpenOrderDetail(attention[i]),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({
    required this.label,
    required this.count,
    required this.onTap,
  });

  final String label;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: KcSpacing.sm,
          horizontal: KcSpacing.xs,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$count',
              style: textTheme.titleLarge?.copyWith(color: colors.onSurface),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

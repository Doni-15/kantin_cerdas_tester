import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-ADMIN-001 — Dashboard dan Navigasi Admin Clean (STATUS: DRAFT).
///
/// Menampilkan 4 ringkasan angka administratif wajib (`ADMIN-005`):
/// Pengguna, Pengajuan Owner, Kantin, dan Akun Nonaktif — hanya setelah data
/// sah diterima (TIDAK menampilkan angka 0 palsu saat fetch gagal) — serta
/// fokus Pengajuan Menunggu Review. Tanpa statistik transaksi/keuangan.
class AdminHomePage extends StatelessWidget {
  const AdminHomePage({
    super.key,
    required this.dashboardState,
    required this.onOpenAccount,
    required this.onOpenAllApplications,
    required this.onOpenApplicationPreview,
    this.onRetry,
  });

  final AdminDashboardState dashboardState;
  final VoidCallback onOpenAccount;
  final VoidCallback onOpenAllApplications;
  final ValueChanged<AdminPendingPreviewDto> onOpenApplicationPreview;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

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
                  tooltip: 'Akun Admin',
                  constraints: const BoxConstraints(
                    minWidth: KcSizes.minimumTouchTarget,
                    minHeight: KcSizes.minimumTouchTarget,
                  ),
                  icon: const Icon(
                    Icons.person_outline_rounded,
                    semanticLabel: 'Akun Admin',
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _buildBody(colors: colors, textTheme: textTheme),
          ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    final data = dashboardState.dashboard;

    if (dashboardState.isLoading && data == null) {
      return const KcLoadingState(message: 'Memuat ringkasan administratif...');
    }

    // Bedakan error dari angka 0: jangan tampilkan ringkasan 0 palsu saat fetch gagal.
    if (dashboardState.errorMessage != null && data == null) {
      return KcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Gagal memuat ringkasan Admin',
        description: dashboardState.errorMessage,
        actionLabel: onRetry != null ? 'Coba Lagi' : null,
        onAction: onRetry,
      );
    }

    if (data == null) {
      return const KcEmptyState(
        icon: Icons.admin_panel_settings_outlined,
        title: 'Ringkasan belum tersedia',
        description:
            'Muat ulang untuk melihat ringkasan administratif terbaru.',
      );
    }

    final recent = data.recentPendingApplications.take(2).toList();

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
          if (dashboardState.errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(KcSpacing.sm),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(KcRadius.control),
              ),
              child: Text(
                dashboardState.errorMessage!,
                style: textTheme.bodySmall?.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),
            ),
            const SizedBox(height: KcSpacing.md),
          ],

          // 4 ringkasan administratif ringkas dalam grid tenang (tanpa kartu statistik besar)
          Material(
            color: colors.surfaceContainerLow,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KcRadius.card),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _AdminStatCell(
                          label: 'Pengguna',
                          value: '${data.totalUsers}',
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: _AdminStatCell(
                          label: 'Pengajuan Owner',
                          value: '${data.pendingApplications}',
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _AdminStatCell(
                          label: 'Kantin',
                          value: '${data.totalStalls}',
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: _AdminStatCell(
                          label: 'Akun Nonaktif',
                          value: '${data.inactiveUsers}',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: KcSpacing.lg),

          // Fokus utama: Pengajuan Menunggu Review
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pengajuan Menunggu Review',
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      '${data.pendingApplications} pengajuan menunggu keputusan',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onOpenAllApplications,
                child: const Text('Lihat Semua'),
              ),
            ],
          ),
          const SizedBox(height: KcSpacing.xs),
          if (recent.isEmpty)
            const KcEmptyState(
              icon: Icons.check_circle_outline_rounded,
              title: 'Antrean pengajuan kosong',
              description:
                  'Belum ada pengajuan Pemilik Kantin yang menunggu review.',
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
                  for (var i = 0; i < recent.length; i++) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      title: Text(recent[i].applicantName),
                      subtitle: Text(
                        '${recent[i].plannedStallName} · ${KcFormatters.wibDate(recent[i].createdAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          KcStatusText(
                            label: 'Menunggu Review',
                            tone: KcStatusTone.waiting,
                          ),
                          SizedBox(width: KcSpacing.xs / 2),
                          Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                      onTap: () => onOpenApplicationPreview(recent[i]),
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

class _AdminStatCell extends StatelessWidget {
  const _AdminStatCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: KcSpacing.md,
        vertical: KcSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: textTheme.headlineMedium?.copyWith(color: colors.onSurface),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

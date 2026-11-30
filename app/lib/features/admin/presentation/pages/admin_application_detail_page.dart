import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_reason_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-ADMIN-002 — Detail Review Pengajuan Owner (STATUS: DRAFT).
///
/// Menampilkan identitas pemohon, rencana kantin, alasan, serta satu baris
/// **Indikator Pesanan Aktif: Ada / Tidak Ada** read-only dari backend (TANPA
/// rincian transaksi). Setujui melalui `KcConfirmSheet` (diblokir jika ada
/// pesanan aktif); Tolak WAJIB melalui `KcReasonSheet`.
class AdminApplicationDetailPage extends StatelessWidget {
  const AdminApplicationDetailPage({
    super.key,
    required this.application,
    required this.onApprove,
    required this.onReject,
    this.isMutating = false,
    this.errorMessage,
  });

  final AdminApplicationDto application;
  final VoidCallback onApprove;
  final ValueChanged<String> onReject;
  final bool isMutating;
  final String? errorMessage;

  Future<void> _confirmApprove(BuildContext context) async {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Setujui pengajuan Owner?',
      description:
          'Akun ${application.applicantName} akan mendapatkan akses Pemilik Kantin. '
          'Persetujuan ini tidak otomatis membuat atau menerbitkan kantin.',
      confirmLabel: 'Setujui Pengajuan',
      cancelLabel: 'Batal',
    );
    if (confirmed == true && context.mounted && !isMutating) {
      onApprove();
    }
  }

  Future<void> _confirmReject(BuildContext context) async {
    final reason = await KcReasonSheet.show(
      context,
      title: 'Tolak pengajuan Owner?',
      description:
          'Tuliskan alasan penolakan yang jelas. Pemohon dapat mengajukan ulang setelah memenuhi syarat.',
      fieldLabel: 'Alasan Penolakan *',
      hintText: 'Contoh: Akun masih memiliki pesanan aktif',
      confirmLabel: 'Tolak Pengajuan',
    );
    if (reason != null &&
        reason.trim().isNotEmpty &&
        context.mounted &&
        !isMutating) {
      onReject(reason.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final hasActiveOrders = application.activeOrderIndicator.hasActiveOrders;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Detail Pengajuan')),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Status & identitas pemohon
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(KcSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            KcStatusText(
                              label: application.status.label,
                              tone: application.status.tone,
                            ),
                            const SizedBox(height: KcSpacing.sm),
                            Text(
                              application.applicantName,
                              style: textTheme.titleLarge,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              application.applicantEmail,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: KcSpacing.xs),
                            Text(
                              'Diajukan ${KcFormatters.wibDateTime(application.createdAt)}',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: KcSpacing.md),

                    // Informasi rencana kantin & alasan pengajuan
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(KcSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _DetailRow(
                              label: 'Nama Rencana Kantin',
                              value: application.plannedStallName,
                            ),
                            const Divider(height: KcSpacing.lg),
                            _DetailRow(
                              label: 'Lokasi Rencana',
                              value: application.plannedLocation,
                            ),
                            const Divider(height: KcSpacing.lg),
                            _DetailRow(
                              label: 'Alasan Singkat',
                              value: application.reason.isNotEmpty
                                  ? application.reason
                                  : '-',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: KcSpacing.md),

                    // Indikator Pesanan Aktif read-only dari backend (TANPA detail transaksi)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(KcSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Indikator Pesanan Aktif',
                                    style: textTheme.titleMedium,
                                  ),
                                ),
                                KcStatusText(
                                  label: application
                                      .activeOrderIndicator
                                      .displayLabel,
                                  tone: hasActiveOrders
                                      ? KcStatusTone.warning
                                      : KcStatusTone.success,
                                ),
                              ],
                            ),
                            const SizedBox(height: KcSpacing.xs),
                            Text(
                              hasActiveOrders
                                  ? 'Pemohon masih memiliki pesanan aktif. Sesuai aturan, persetujuan diblokir dan pengajuan harus ditolak dengan alasan.'
                                  : 'Tidak ada pesanan aktif yang menghalangi. Verifikasi akhir tetap dilakukan secara atomik di server.',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (!application.status.isPending) ...[
                      const SizedBox(height: KcSpacing.md),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(KcSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Riwayat Keputusan',
                                style: textTheme.titleMedium,
                              ),
                              const SizedBox(height: KcSpacing.xs),
                              if (application.decidedByName != null)
                                Text(
                                  'Diputuskan oleh ${application.decidedByName}',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              if (application.decidedAt != null)
                                Text(
                                  KcFormatters.wibDateTime(
                                    application.decidedAt!,
                                  ),
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              if (application.rejectionReason != null &&
                                  application.rejectionReason!
                                      .trim()
                                      .isNotEmpty) ...[
                                const SizedBox(height: KcSpacing.sm),
                                Text(
                                  'Alasan Penolakan',
                                  style: textTheme.labelLarge,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  application.rejectionReason!.trim(),
                                  style: textTheme.bodyMedium,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],

                    if (errorMessage != null &&
                        errorMessage!.trim().isNotEmpty) ...[
                      const SizedBox(height: KcSpacing.md),
                      Container(
                        padding: const EdgeInsets.all(KcSpacing.sm),
                        decoration: BoxDecoration(
                          color: colors.errorContainer,
                          borderRadius: BorderRadius.circular(KcRadius.control),
                        ),
                        child: Text(
                          errorMessage!.trim(),
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (application.status.isPending)
              Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.outlineVariant)),
                ),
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
                    KcPrimaryButton(
                      label: 'Setujui Pengajuan',
                      loadingLabel: 'Memproses...',
                      isLoading: isMutating,
                      onPressed: application.canApprove
                          ? () => _confirmApprove(context)
                          : null,
                    ),
                    const SizedBox(height: KcSpacing.xs),
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: KcSizes.minimumTouchTarget,
                      ),
                      child: OutlinedButton(
                        onPressed: isMutating
                            ? null
                            : () => _confirmReject(context),
                        child: const Text('Tolak Pengajuan'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(value, style: textTheme.bodyLarge),
      ],
    );
  }
}

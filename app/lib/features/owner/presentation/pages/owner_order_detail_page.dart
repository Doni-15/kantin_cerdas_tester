import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_reason_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-OWNER-006 — Detail & Transisi Status Pesanan Owner (STATUS: DRAFT).
///
/// Menampilkan snapshot read-only pesanan beserta aksi transisi ketat sesuai
/// status aktif saat ini:
/// - `Menunggu Konfirmasi` -> `Terima Pesanan` / `Tolak Pesanan` (alasan wajib)
/// - `Diproses` -> `Tandai Siap Diambil` / `Gagal Dipenuhi` (alasan wajib)
/// - `Siap Diambil` -> `Selesaikan (Tunai Diterima)` (konfirmasi dua fakta) /
///   `Tidak Diambil` / `Gagal Diambil` (alasan wajib + konfirmasi `Belum Lunas`)
/// - Seluruh 6 status terminal -> read-only tanpa tombol mutasi.
class OwnerOrderDetailPage extends StatelessWidget {
  const OwnerOrderDetailPage({
    super.key,
    required this.detail,
    required this.onAccept,
    required this.onReject,
    required this.onMarkReady,
    required this.onFailFulfillment,
    required this.onComplete,
    required this.onMarkNotPickedUp,
    required this.onFailPickup,
    this.isTransitioning = false,
    this.errorMessage,
  });

  final OwnerOrderDetailDto detail;
  final VoidCallback onAccept;
  final ValueChanged<String> onReject;
  final VoidCallback onMarkReady;
  final ValueChanged<String> onFailFulfillment;
  final VoidCallback onComplete;
  final VoidCallback onMarkNotPickedUp;
  final ValueChanged<String> onFailPickup;
  final bool isTransitioning;
  final String? errorMessage;

  Future<void> _confirmAccept(BuildContext context) async {
    if (isTransitioning) return;
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Terima pesanan ini?',
      description:
          'Status pesanan akan berubah menjadi Diproses dan Customer menerima pemberitahuan.',
      confirmLabel: 'Terima Pesanan',
      cancelLabel: 'Batal',
    );
    if (confirmed == true && context.mounted && !isTransitioning) {
      onAccept();
    }
  }

  Future<void> _confirmReject(BuildContext context) async {
    if (isTransitioning) return;
    final reason = await KcReasonSheet.show(
      context,
      title: 'Tolak pesanan?',
      description:
          'Pesanan akan berakhir sebagai Ditolak dengan status pembayaran Belum Lunas.',
      fieldLabel: 'Alasan penolakan',
      hintText: 'Contoh: Bahan menu sedang habis',
      confirmLabel: 'Tolak Pesanan',
    );
    if (reason != null &&
        reason.trim().isNotEmpty &&
        context.mounted &&
        !isTransitioning) {
      onReject(reason.trim());
    }
  }

  Future<void> _confirmMarkReady(BuildContext context) async {
    if (isTransitioning) return;
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Tandai pesanan siap diambil?',
      description:
          'Customer akan melihat status Siap Diambil beserta barcode Code 128 untuk pengambilan di kantin.',
      confirmLabel: 'Siap Diambil',
      cancelLabel: 'Batal',
    );
    if (confirmed == true && context.mounted && !isTransitioning) {
      onMarkReady();
    }
  }

  Future<void> _confirmFailFulfillment(BuildContext context) async {
    if (isTransitioning) return;
    final reason = await KcReasonSheet.show(
      context,
      title: 'Tandai gagal dipenuhi?',
      description:
          'Status akan berakhir menjadi Gagal Dipenuhi (terminal) dan pembayaran tetap Belum Lunas.',
      fieldLabel: 'Alasan gagal dipenuhi',
      hintText: 'Contoh: Kompor rusak / bahan tidak mencukupi',
      confirmLabel: 'Tandai Gagal Dipenuhi',
    );
    if (reason != null &&
        reason.trim().isNotEmpty &&
        context.mounted &&
        !isTransitioning) {
      onFailFulfillment(reason.trim());
    }
  }

  Future<void> _confirmComplete(BuildContext context) async {
    if (isTransitioning) return;
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Selesaikan pesanan & konfirmasi tunai?',
      description:
          'Pastikan dua hal sudah terjadi: (1) uang tunai sebesar '
          '${KcFormatters.idr(detail.summary.totalAmount)} sudah diterima, dan '
          '(2) seluruh makanan sudah diserahkan ke Customer. Status akan menjadi Selesai & Lunas.',
      confirmLabel: 'Selesaikan & Lunas',
      cancelLabel: 'Batal',
    );
    if (confirmed == true && context.mounted && !isTransitioning) {
      onComplete();
    }
  }

  Future<void> _confirmNotPickedUp(BuildContext context) async {
    if (isTransitioning) return;
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Tandai pesanan tidak diambil?',
      description:
          'Gunakan bila Customer tidak datang mengambil pesanan. Status berakhir sebagai Tidak Diambil dan pembayaran tetap Belum Lunas.',
      confirmLabel: 'Tandai Tidak Diambil',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (confirmed == true && context.mounted && !isTransitioning) {
      onMarkNotPickedUp();
    }
  }

  Future<void> _confirmFailPickup(BuildContext context) async {
    if (isTransitioning) return;
    final reason = await KcReasonSheet.show(
      context,
      title: 'Tandai gagal diambil?',
      description:
          'Tuliskan alasan kendala saat pengambilan di tempat (misalnya Customer membatalkan saat ambil atau tidak membawa uang tunai).',
      fieldLabel: 'Alasan gagal diambil',
      hintText: 'Contoh: Customer tidak jadi mengambil saat di lokasi',
      confirmLabel: 'Lanjutkan',
    );
    if (reason == null || reason.trim().isEmpty || !context.mounted) return;

    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Konfirmasi Gagal Diambil',
      description:
          'Pesanan akan berakhir permanen sebagai Gagal Diambil dengan status pembayaran tetap Belum Lunas.\n\nAlasan: ${reason.trim()}',
      confirmLabel: 'Tandai Gagal Diambil',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (confirmed == true && context.mounted && !isTransitioning) {
      onFailPickup(reason.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final summary = detail.summary;
    final paymentStatus = summary.effectivePaymentStatus;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Detail Pesanan')),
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
                    // Header ringkasan status & identitas pesanan
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(KcSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '#${summary.orderNumber}',
                                  style: textTheme.titleLarge,
                                ),
                                KcStatusText(
                                  label: summary.status.label,
                                  tone: summary.status.statusTone,
                                ),
                              ],
                            ),
                            const SizedBox(height: KcSpacing.xs),
                            Text(
                              summary.customerName,
                              style: textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              KcFormatters.wibDateTime(summary.createdAt),
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (summary.prepEstimateMinutes != null &&
                                summary.prepEstimateMinutes! > 0) ...[
                              const SizedBox(height: KcSpacing.xs),
                              Text(
                                'Estimasi persiapan: ±${summary.prepEstimateMinutes} menit',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: KcSpacing.md),

                    if (summary.status == KcOrderStatus.siapDiambil) ...[
                      Container(
                        padding: const EdgeInsets.all(KcSpacing.sm),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer,
                          borderRadius: BorderRadius.circular(KcRadius.control),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.qr_code_scanner_rounded,
                              size: 20,
                              color: colors.primary,
                            ),
                            const SizedBox(width: KcSpacing.xs),
                            Expanded(
                              child: Text(
                                'Cocokkan nomor pesanan #${summary.orderNumber} atau pindai barcode Code 128 milik Customer sebelum menyerahkan makanan dan menyelesaikan pesanan.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: KcSpacing.md),
                    ],

                    if (summary.statusReason != null &&
                        summary.statusReason!.trim().isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(KcSpacing.sm),
                        decoration: BoxDecoration(
                          color: colors.errorContainer,
                          borderRadius: BorderRadius.circular(KcRadius.control),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Alasan Status',
                              style: textTheme.labelLarge?.copyWith(
                                color: colors.onErrorContainer,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              summary.statusReason!.trim(),
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.onErrorContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: KcSpacing.md),
                    ],

                    // Snapshot item pesanan (read-only)
                    Text('Daftar Item', style: textTheme.titleMedium),
                    const SizedBox(height: KcSpacing.xs),
                    Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(KcRadius.card),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < detail.items.length; i++) ...[
                            if (i > 0) const Divider(),
                            Padding(
                              padding: const EdgeInsets.all(KcSpacing.md),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${detail.items[i].quantity}x ${detail.items[i].menuName}',
                                          style: textTheme.titleSmall,
                                        ),
                                        Text(
                                          '${KcFormatters.idr(detail.items[i].unitPrice)} / porsi',
                                          style: textTheme.bodySmall?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                        if (detail.items[i].itemNote != null &&
                                            detail.items[i].itemNote!
                                                .trim()
                                                .isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            'Catatan: ${detail.items[i].itemNote!.trim()}',
                                            style: textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: KcSpacing.sm),
                                  Text(
                                    KcFormatters.idr(detail.items[i].lineTotal),
                                    style: textTheme.titleSmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (summary.generalNote != null &&
                              summary.generalNote!.trim().isNotEmpty) ...[
                            const Divider(),
                            Padding(
                              padding: const EdgeInsets.all(KcSpacing.md),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Catatan Umum: ',
                                    style: textTheme.labelLarge,
                                  ),
                                  Expanded(
                                    child: Text(
                                      summary.generalNote!.trim(),
                                      style: textTheme.bodyMedium,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: KcSpacing.md),

                    // Ringkasan pembayaran tunai
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(KcSpacing.md),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Total Pembayaran',
                                  style: textTheme.titleMedium,
                                ),
                                Text(
                                  KcFormatters.idr(summary.totalAmount),
                                  style: textTheme.titleLarge,
                                ),
                              ],
                            ),
                            const SizedBox(height: KcSpacing.xs),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Metode Pembayaran',
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                Text('Tunai', style: textTheme.bodyMedium),
                              ],
                            ),
                            const SizedBox(height: KcSpacing.xs),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Status Pembayaran',
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                KcStatusText(
                                  label: paymentStatus.label,
                                  tone: paymentStatus == KcPaymentStatus.lunas
                                      ? KcStatusTone.success
                                      : KcStatusTone.neutral,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (detail.events.isNotEmpty) ...[
                      const SizedBox(height: KcSpacing.md),
                      Text('Riwayat Status', style: textTheme.titleMedium),
                      const SizedBox(height: KcSpacing.xs),
                      Material(
                        color: colors.surfaceContainerLow,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(KcRadius.card),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < detail.events.length; i++) ...[
                              if (i > 0) const Divider(),
                              ListTile(
                                dense: true,
                                title: Text(detail.events[i].toStatus.label),
                                subtitle: Text(
                                  detail.events[i].reason != null &&
                                          detail.events[i].reason!
                                              .trim()
                                              .isNotEmpty
                                      ? '${KcFormatters.wibDateTime(detail.events[i].createdAt)} · ${detail.events[i].reason!.trim()}'
                                      : KcFormatters.wibDateTime(
                                          detail.events[i].createdAt,
                                        ),
                                ),
                              ),
                            ],
                          ],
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
            if (summary.status.isActive)
              _buildActionBar(context, summary.status, colors),
          ],
        ),
      ),
    );
  }

  Widget _buildActionBar(
    BuildContext context,
    KcOrderStatus status,
    ColorScheme colors,
  ) {
    final List<Widget> actions = switch (status) {
      KcOrderStatus.menungguKonfirmasi => [
        KcPrimaryButton(
          label: 'Terima Pesanan',
          loadingLabel: 'Memproses...',
          isLoading: isTransitioning,
          onPressed: () => _confirmAccept(context),
        ),
        const SizedBox(height: KcSpacing.xs),
        ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: KcSizes.minimumTouchTarget,
          ),
          child: OutlinedButton(
            onPressed: isTransitioning ? null : () => _confirmReject(context),
            child: const Text('Tolak Pesanan'),
          ),
        ),
      ],
      KcOrderStatus.diproses => [
        KcPrimaryButton(
          label: 'Tandai Siap Diambil',
          loadingLabel: 'Memproses...',
          isLoading: isTransitioning,
          onPressed: () => _confirmMarkReady(context),
        ),
        const SizedBox(height: KcSpacing.xs),
        ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: KcSizes.minimumTouchTarget,
          ),
          child: OutlinedButton(
            onPressed: isTransitioning
                ? null
                : () => _confirmFailFulfillment(context),
            child: const Text('Gagal Dipenuhi'),
          ),
        ),
      ],
      KcOrderStatus.siapDiambil => [
        KcPrimaryButton(
          label: 'Selesaikan (Tunai Diterima)',
          loadingLabel: 'Menyelesaikan...',
          isLoading: isTransitioning,
          onPressed: () => _confirmComplete(context),
        ),
        const SizedBox(height: KcSpacing.xs),
        Row(
          children: [
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                child: OutlinedButton(
                  onPressed: isTransitioning
                      ? null
                      : () => _confirmNotPickedUp(context),
                  child: const Text('Tidak Diambil'),
                ),
              ),
            ),
            const SizedBox(width: KcSpacing.xs),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                child: OutlinedButton(
                  onPressed: isTransitioning
                      ? null
                      : () => _confirmFailPickup(context),
                  child: const Text('Gagal Diambil'),
                ),
              ),
            ),
          ],
        ),
      ],
      _ => const <Widget>[],
    };

    if (actions.isEmpty) return const SizedBox.shrink();

    return Container(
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
        children: actions,
      ),
    );
  }
}

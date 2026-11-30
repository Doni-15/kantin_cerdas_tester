import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/widgets/kc_code128_barcode.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-CUSTOMER-006 — Detail Pesanan, Timeline, dan Barcode Code 128 (STATUS: DRAFT).
///
/// Barcode Code 128 HANYA tampil saat status `Siap Diambil` dan disembunyikan
/// pada semua status lainnya (termasuk `Selesai` dan `Gagal Diambil`).
/// Status pembayaran `Lunas` hanya ditampilkan saat `Selesai`.
class CustomerOrderDetailPage extends StatelessWidget {
  const CustomerOrderDetailPage({
    super.key,
    required this.order,
    this.onCancelOrder,
    this.isCancelling = false,
  });

  final CustomerOrderDetailDto order;
  final VoidCallback? onCancelOrder;
  final bool isCancelling;

  Future<void> _confirmCancel(BuildContext context) async {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Batalkan pesanan ini?',
      description:
          'Pesanan ${order.summary.orderNumber} hanya dapat dibatalkan selama masih Menunggu Konfirmasi.',
      confirmLabel: 'Batalkan Pesanan',
      cancelLabel: 'Kembali',
      isDestructive: true,
    );
    if (confirmed == true && context.mounted && !isCancelling) {
      onCancelOrder?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final summary = order.summary;
    final status = summary.status;
    final payment = summary.effectivePaymentStatus;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Detail Pesanan')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Nomor pesanan + status utama
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Pesanan #${summary.orderNumber}',
                      style: textTheme.titleLarge?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: KcSpacing.xs),
                  KcStatusText(label: status.label, tone: status.statusTone),
                ],
              ),
              const SizedBox(height: KcSpacing.xs),
              Text(
                _statusDescription(summary),
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),

              // Barcode Code 128 HANYA tampil saat Siap Diambil
              if (status.showsBarcode) ...[
                const SizedBox(height: KcSpacing.md),
                KcCode128Barcode(value: summary.orderNumber),
              ],

              // Alasan resmi untuk Ditolak / Gagal Dipenuhi / Gagal Diambil
              if (status.showsReason &&
                  summary.statusReason != null &&
                  summary.statusReason!.trim().isNotEmpty) ...[
                const SizedBox(height: KcSpacing.md),
                Container(
                  padding: const EdgeInsets.all(KcSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(KcRadius.control),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Alasan (${status.label})',
                        style: textTheme.titleSmall?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        summary.statusReason!.trim(),
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Timeline vertikal dari event aktual backend (tanpa timestamp palsu)
              if (order.events.isNotEmpty) ...[
                const SizedBox(height: KcSpacing.lg),
                Text(
                  'Riwayat Status',
                  style: textTheme.titleMedium?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: KcSpacing.sm),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(KcSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < order.events.length; i++) ...[
                          if (i > 0) const Divider(height: KcSpacing.md),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.fiber_manual_record_rounded,
                                size: 12,
                                color: i == order.events.length - 1
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: KcSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      order.events[i].toStatus.label,
                                      style: textTheme.titleSmall,
                                    ),
                                    Text(
                                      KcFormatters.wibDateTime(
                                        order.events[i].createdAt,
                                      ),
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                    if (order.events[i].reason != null &&
                                        order.events[i].reason!.isNotEmpty)
                                      Text(
                                        order.events[i].reason!,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],

              // Ringkasan snapshot pesanan
              const SizedBox(height: KcSpacing.lg),
              Text(
                'Ringkasan Pesanan',
                style: textTheme.titleMedium?.copyWith(color: colors.onSurface),
              ),
              const SizedBox(height: KcSpacing.sm),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(KcSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(summary.stallName, style: textTheme.titleSmall),
                      if (summary.stallBlock.isNotEmpty)
                        Text(
                          summary.stallBlock,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      const Divider(height: KcSpacing.lg),
                      for (var i = 0; i < order.items.length; i++) ...[
                        if (i > 0) const SizedBox(height: KcSpacing.xs),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${order.items[i].quantity}x ${order.items[i].menuName}',
                                    style: textTheme.bodyMedium,
                                  ),
                                  if (order.items[i].itemNote != null &&
                                      order.items[i].itemNote!.isNotEmpty)
                                    Text(
                                      'Catatan: ${order.items[i].itemNote}',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              KcFormatters.idr(order.items[i].lineTotal),
                              style: textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ],
                      if (summary.generalNote != null &&
                          summary.generalNote!.trim().isNotEmpty) ...[
                        const Divider(height: KcSpacing.lg),
                        Text(
                          'Catatan pesanan: ${summary.generalNote!.trim()}',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const Divider(height: KcSpacing.lg),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total', style: textTheme.titleMedium),
                          Text(
                            KcFormatters.idr(summary.totalAmount),
                            style: textTheme.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: KcSpacing.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Pembayaran tunai',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          KcStatusText(
                            label: payment.label,
                            tone: payment == KcPaymentStatus.lunas
                                ? KcStatusTone.success
                                : KcStatusTone.neutral,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              if (summary.canCustomerCancel && onCancelOrder != null) ...[
                const SizedBox(height: KcSpacing.lg),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: KcSizes.minimumTouchTarget,
                  ),
                  child: OutlinedButton(
                    onPressed: isCancelling
                        ? null
                        : () => _confirmCancel(context),
                    child: Text(
                      isCancelling ? 'Membatalkan...' : 'Batalkan Pesanan',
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

  String _statusDescription(CustomerOrderSummaryDto summary) {
    return switch (summary.status) {
      KcOrderStatus.menungguKonfirmasi =>
        'Menunggu pemilik kantin menerima pesananmu.',
      KcOrderStatus.diproses =>
        summary.prepEstimateMinutes != null && summary.prepEstimateMinutes! > 0
            ? 'Pesanan sedang disiapkan. Perkiraan persiapan sekitar ${summary.prepEstimateMinutes} menit.'
            : 'Pesanan sedang disiapkan oleh kantin.',
      KcOrderStatus.siapDiambil =>
        'Pesanan siap diambil di kantin. Bayar tunai saat serah terima.',
      KcOrderStatus.selesai => 'Pesanan selesai diterima dan dibayar tunai.',
      KcOrderStatus.dibatalkan => 'Pesanan dibatalkan sebelum diproses.',
      KcOrderStatus.ditolak => 'Pesanan ditolak oleh kantin.',
      KcOrderStatus.gagalDipenuhi =>
        'Pesanan tidak dapat dipenuhi oleh kantin.',
      KcOrderStatus.tidakDiambil => 'Pesanan tidak diambil.',
      KcOrderStatus.gagalDiambil =>
        'Penyerahan pesanan terkendala di pihak kantin (Belum Lunas).',
    };
  }
}

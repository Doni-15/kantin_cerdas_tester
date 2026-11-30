import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_checkout_action_bar.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-CUSTOMER-005 — Checkout dan Konfirmasi Pesanan (STATUS: DRAFT).
///
/// Ringkasan read-only (tanpa ubah jumlah), pengambilan langsung di kantin,
/// bayar tunai saat mengambil makanan, dan pemulihan upaya checkout idempotent
/// saat hasil jaringan tidak pasti.
class CheckoutPage extends StatelessWidget {
  const CheckoutPage({
    super.key,
    required this.cart,
    required this.checkoutState,
    required this.onSubmitOrder,
    required this.onCheckUncertainAttempt,
    this.onBackToCartForReview,
    this.cartReviewMessage,
  });

  final CustomerCartDto cart;
  final CustomerCheckoutState checkoutState;
  final VoidCallback onSubmitOrder;
  final VoidCallback onCheckUncertainAttempt;
  final VoidCallback? onBackToCartForReview;
  final String? cartReviewMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusColors = KcStatusColors.of(context);
    final textTheme = theme.textTheme;
    final stall = cart.stall;

    final String? blocker = checkoutState.isOffline
        ? 'Kamu sedang offline. Hubungkan internet untuk mengirim pesanan.'
        : checkoutState.requiresPriceConfirmation
        ? 'Harga atau isi keranjang berubah. Tinjau ulang di Keranjang terlebih dahulu.'
        : cartReviewMessage ?? cart.primaryBlockerMessage;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Checkout')),
      bottomNavigationBar: cart.isEmpty && checkoutState.isUncertain
          ? null
          : KcCheckoutActionBar(
              totalLabel: 'Total Bayar Tunai',
              totalAmount: cart.subtotal,
              actionLabel: 'Kirim Pesanan',
              loadingLabel: 'Mengirim pesanan...',
              blockerMessage: blocker,
              isLoading: checkoutState.isSubmitting,
              isDisabled:
                  checkoutState.isOffline ||
                  checkoutState.isRecovering ||
                  checkoutState.isUncertain ||
                  checkoutState.requiresPriceConfirmation ||
                  cartReviewMessage != null ||
                  !cart.canCheckout,
              onAction: onSubmitOrder,
            ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                stall?.name ?? 'Kantin',
                style: textTheme.titleLarge?.copyWith(color: colors.onSurface),
              ),
              const SizedBox(height: 2),
              Text(
                'Periksa ringkasan pesananmu sebelum mengirim ke kantin.',
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: KcSpacing.md),

              // Banner pemulihan upaya checkout tidak pasti (idempotent)
              if (checkoutState.isUncertain) ...[
                Container(
                  padding: const EdgeInsets.all(KcSpacing.md),
                  decoration: BoxDecoration(
                    color: statusColors.warningContainer,
                    borderRadius: BorderRadius.circular(KcRadius.card),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Status pesanan belum pasti',
                        style: textTheme.titleSmall?.copyWith(
                          color: statusColors.warning,
                        ),
                      ),
                      const SizedBox(height: KcSpacing.xs),
                      Text(
                        checkoutState.errorMessage ??
                            'Periksa apakah pesanan sudah tercatat di server menggunakan ID upaya checkout yang sama agar tidak terjadi pesanan ganda.',
                        style: textTheme.bodySmall?.copyWith(
                          color: statusColors.warning,
                        ),
                      ),
                      const SizedBox(height: KcSpacing.sm),
                      KcPrimaryButton(
                        label: 'Periksa Hasil Pesanan',
                        loadingLabel: 'Memeriksa...',
                        isLoading: checkoutState.isRecovering,
                        onPressed: checkoutState.isOffline
                            ? null
                            : onCheckUncertainAttempt,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: KcSpacing.md),
              ] else if (checkoutState.errorMessage != null &&
                  checkoutState.errorMessage!.trim().isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(KcSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(KcRadius.control),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        checkoutState.errorMessage!.trim(),
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                      if (checkoutState.requiresPriceConfirmation &&
                          onBackToCartForReview != null) ...[
                        const SizedBox(height: KcSpacing.xs),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            onPressed: onBackToCartForReview,
                            child: const Text('Kembali ke Keranjang'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: KcSpacing.md),
              ],

              // Ringkasan read-only item + catatan
              Text(
                'Ringkasan Pesanan',
                style: textTheme.titleMedium?.copyWith(color: colors.onSurface),
              ),
              const SizedBox(height: KcSpacing.xs),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(KcSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cart.items.length; i++) ...[
                        if (i > 0) const Divider(height: KcSpacing.md),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${cart.items[i].quantity}x ${cart.items[i].menuName}',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                  if (cart.items[i].itemNote != null &&
                                      cart.items[i].itemNote!.isNotEmpty)
                                    Text(
                                      'Catatan: ${cart.items[i].itemNote}',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: KcSpacing.sm),
                            Text(
                              KcFormatters.idr(cart.items[i].lineTotal),
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (cart.generalNote != null &&
                          cart.generalNote!.trim().isNotEmpty) ...[
                        const Divider(height: KcSpacing.lg),
                        Text(
                          'Catatan pesanan: ${cart.generalNote!.trim()}',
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

              // Pengambilan & Pembayaran (Self-pickup + Tunai)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(KcSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.store_mall_directory_outlined,
                            color: colors.primary,
                            semanticLabel: 'Pengambilan',
                          ),
                          const SizedBox(width: KcSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ambil langsung di kantin',
                                  style: textTheme.titleSmall,
                                ),
                                if (stall != null && stall.block.isNotEmpty)
                                  Text(
                                    stall.block,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: KcSpacing.lg),
                      Row(
                        children: [
                          Icon(
                            Icons.payments_outlined,
                            color: colors.primary,
                            semanticLabel: 'Pembayaran tunai',
                          ),
                          const SizedBox(width: KcSpacing.sm),
                          Expanded(
                            child: Text(
                              'Bayar tunai saat mengambil makanan',
                              style: textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

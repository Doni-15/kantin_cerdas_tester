import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_checkout_action_bar.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-CUSTOMER-004 — Keranjang Satu Kantin (STATUS: DRAFT).
///
/// Menampilkan identitas 1 kantin sekali di atas, item + qty + catatan per item,
/// catatan umum pesanan terpisah, serta peringatan item Habis/Diarsipkan/harga
/// berubah tanpa auto-delete.
class CartPage extends StatefulWidget {
  const CartPage({
    super.key,
    required this.cart,
    required this.onUpdateQuantity,
    required this.onUpdateItemNote,
    required this.onUpdateGeneralNote,
    required this.onAcknowledgePrices,
    required this.onProceedCheckout,
    this.onBrowseStalls,
    this.onRetry,
    this.onRecoverCheckout,
    this.isLoading = false,
    this.isMutating = false,
    this.hasPendingSync = false,
    this.isOpeningCheckout = false,
    this.errorMessage,
    this.syncReviewMessage,
  });

  final CustomerCartDto cart;
  final void Function(String itemId, int nextQuantity) onUpdateQuantity;
  final void Function(String itemId, String? note) onUpdateItemNote;
  final ValueChanged<String?> onUpdateGeneralNote;
  final VoidCallback onAcknowledgePrices;
  final VoidCallback onProceedCheckout;
  final VoidCallback? onBrowseStalls;
  final VoidCallback? onRetry;
  final VoidCallback? onRecoverCheckout;
  final bool isLoading;
  final bool isMutating;
  final bool hasPendingSync;
  final bool isOpeningCheckout;
  final String? errorMessage;
  final String? syncReviewMessage;

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  late final TextEditingController _generalNoteController;
  bool _isEditingNote = false;

  @override
  void initState() {
    super.initState();
    _generalNoteController = TextEditingController(
      text: widget.cart.generalNote ?? '',
    );
  }

  @override
  void didUpdateWidget(covariant CartPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextNote = widget.cart.generalNote ?? '';
    if (oldWidget.cart.generalNote != widget.cart.generalNote &&
        _generalNoteController.text != nextNote) {
      _generalNoteController.text = nextNote;
    }
  }

  @override
  void dispose() {
    _generalNoteController.dispose();
    super.dispose();
  }

  Future<void> _editItemNote(CustomerCartItemDto item) async {
    if (_isEditingNote || widget.isMutating) return;
    _isEditingNote = true;
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (_) => _CartItemNoteDialog(
          menuName: item.menuName,
          initialNote: item.itemNote ?? '',
        ),
      );
      if (!mounted || result == null) return;
      widget.onUpdateItemNote(item.id, result.isEmpty ? null : result);
    } finally {
      _isEditingNote = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final cart = widget.cart;
    final canProceed =
        widget.syncReviewMessage == null &&
        (cart.canCheckout ||
            (widget.hasPendingSync && cart.primaryBlockerMessage == null));

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Keranjang')),
      bottomNavigationBar: widget.onRecoverCheckout != null
          ? SafeArea(
              child: FilledButton(
                onPressed: widget.onRecoverCheckout,
                child: const Text('Periksa Hasil Pesanan'),
              ),
            )
          : cart.isEmpty
          ? null
          : KcCheckoutActionBar(
              totalLabel: 'Subtotal (Bayar Tunai)',
              totalAmount: cart.subtotal,
              actionLabel: 'Lanjut ke Checkout',
              loadingLabel: widget.isOpeningCheckout
                  ? 'Menyinkronkan...'
                  : 'Memproses...',
              blockerMessage:
                  widget.syncReviewMessage ?? cart.primaryBlockerMessage,
              isLoading: widget.isMutating || widget.isOpeningCheckout,
              isDisabled:
                  !canProceed ||
                  widget.isLoading ||
                  widget.errorMessage != null,
              onAction: widget.onProceedCheckout,
            ),
      body: SafeArea(
        top: false,
        child: _buildBody(cart: cart, colors: colors, textTheme: textTheme),
      ),
    );
  }

  Widget _buildBody({
    required CustomerCartDto cart,
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    if (widget.isLoading && cart.isEmpty) {
      return const KcLoadingState(message: 'Memuat keranjang...');
    }
    if (cart.isEmpty && widget.syncReviewMessage != null) {
      return KcEmptyState(
        icon: Icons.sync_problem_rounded,
        title: 'Periksa kembali keranjang',
        description: widget.syncReviewMessage,
        actionLabel: 'Muat Ulang Keranjang',
        onAction: widget.onRetry,
      );
    }
    if (cart.isEmpty && widget.errorMessage != null) {
      return KcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Keranjang belum dapat dimuat',
        description: widget.errorMessage,
        actionLabel: widget.onRetry == null ? null : 'Coba lagi',
        onAction: widget.onRetry,
      );
    }
    if (cart.isEmpty) {
      return KcEmptyState(
        icon: Icons.shopping_cart_outlined,
        title: 'Keranjang masih kosong',
        description: 'Pilih menu dari satu kantin untuk mulai memesan.',
        actionLabel: widget.onBrowseStalls != null ? 'Jelajahi Kantin' : null,
        onAction: widget.onBrowseStalls,
      );
    }

    final stall = cart.stall;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Identitas satu kantin sekali di atas daftar
          if (stall != null)
            Container(
              padding: const EdgeInsets.all(KcSpacing.sm),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(KcRadius.card),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.storefront_outlined,
                    color: colors.primary,
                    semanticLabel: 'Kantin',
                  ),
                  const SizedBox(width: KcSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stall.name,
                          style: textTheme.titleMedium?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                        if (stall.block.isNotEmpty)
                          Text(
                            stall.block,
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  KcStatusText(
                    label: stall.isOpen ? 'Buka' : 'Tutup',
                    tone: stall.isOpen
                        ? KcStatusTone.success
                        : KcStatusTone.neutral,
                  ),
                ],
              ),
            ),

          if ((widget.syncReviewMessage != null ||
                  widget.errorMessage != null) &&
              widget.onRetry != null)
            OutlinedButton.icon(
              onPressed: widget.isLoading || widget.isMutating
                  ? null
                  : widget.onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Muat Ulang Keranjang'),
            ),

          if (widget.errorMessage != null &&
              widget.errorMessage!.trim().isNotEmpty) ...[
            const SizedBox(height: KcSpacing.sm),
            Container(
              padding: const EdgeInsets.all(KcSpacing.sm),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(KcRadius.control),
              ),
              child: Text(
                widget.errorMessage!.trim(),
                style: textTheme.bodySmall?.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),
            ),
          ],

          if (cart.hasPriceChanges) ...[
            const SizedBox(height: KcSpacing.sm),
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
                    'Harga sebagian menu berubah. Periksa harga lama dan terbaru sebelum melanjutkan.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: KcSpacing.xs),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      onPressed: widget.isMutating
                          ? null
                          : widget.onAcknowledgePrices,
                      child: const Text('Setujui Harga Terbaru'),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: KcSpacing.md),

          // Daftar item (item Habis / Diarsipkan tetap tampil dengan peringatan)
          for (var i = 0; i < cart.items.length; i++) ...[
            if (i > 0) const SizedBox(height: KcSpacing.sm),
            _CartItemRow(
              item: cart.items[i],
              isMutating: widget.isMutating,
              onDecrement: () => widget.onUpdateQuantity(
                cart.items[i].id,
                cart.items[i].quantity - 1,
              ),
              onIncrement: () => widget.onUpdateQuantity(
                cart.items[i].id,
                cart.items[i].quantity + 1,
              ),
              onEditNote: () => _editItemNote(cart.items[i]),
            ),
          ],

          const SizedBox(height: KcSpacing.lg),

          // Field catatan umum pesanan (terpisah dari catatan per item)
          KcFormField(
            label: 'Catatan umum pesanan (opsional)',
            controller: _generalNoteController,
            hintText: 'Contoh: ambil sekitar jam 12.15',
            maxLines: 3,
            minLines: 2,
            maxLength: 500,
            enabled: !widget.isMutating,
            onFieldSubmitted: (value) =>
                widget.onUpdateGeneralNote(value.trim().isEmpty ? null : value),
          ),
          const SizedBox(height: KcSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: widget.isMutating
                  ? null
                  : () {
                      final trimmed = _generalNoteController.text.trim();
                      widget.onUpdateGeneralNote(
                        trimmed.isEmpty ? null : trimmed,
                      );
                    },
              child: const Text('Simpan catatan pesanan'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CartItemRow extends StatelessWidget {
  const _CartItemRow({
    required this.item,
    required this.isMutating,
    required this.onDecrement,
    required this.onIncrement,
    required this.onEditNote,
  });

  final CustomerCartItemDto item;
  final bool isMutating;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final VoidCallback onEditNote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(KcSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.menuName,
                        style: textTheme.titleMedium?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (item.priceChanged)
                        Wrap(
                          spacing: KcSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              KcFormatters.idr(item.seenUnitPrice),
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                            Text(
                              KcFormatters.idr(item.currentUnitPrice),
                              style: textTheme.titleSmall?.copyWith(
                                color: colors.error,
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          KcFormatters.idr(item.currentUnitPrice),
                          style: textTheme.titleSmall?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.outlined(
                      onPressed: isMutating ? null : onDecrement,
                      tooltip: item.quantity == 1
                          ? 'Hapus item'
                          : 'Kurangi jumlah',
                      constraints: const BoxConstraints(
                        minWidth: KcSizes.minimumTouchTarget,
                        minHeight: KcSizes.minimumTouchTarget,
                      ),
                      icon: Icon(
                        item.quantity == 1
                            ? Icons.delete_outline_rounded
                            : Icons.remove_rounded,
                        semanticLabel: item.quantity == 1
                            ? 'Hapus item'
                            : 'Kurangi jumlah',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: KcSpacing.xs,
                      ),
                      child: Text(
                        '${item.quantity}',
                        style: textTheme.titleSmall,
                      ),
                    ),
                    IconButton.outlined(
                      onPressed: isMutating || item.isUnavailableOrArchived
                          ? null
                          : onIncrement,
                      tooltip: 'Tambah jumlah',
                      constraints: const BoxConstraints(
                        minWidth: KcSizes.minimumTouchTarget,
                        minHeight: KcSizes.minimumTouchTarget,
                      ),
                      icon: const Icon(
                        Icons.add_rounded,
                        semanticLabel: 'Tambah jumlah',
                      ),
                    ),
                  ],
                ),
              ],
            ),

            if (item.isArchived || !item.isListed) ...[
              const SizedBox(height: KcSpacing.xs),
              const KcStatusText(
                label: 'Tidak Tersedia (Diarsipkan)',
                tone: KcStatusTone.error,
              ),
            ] else if (!item.isAvailable) ...[
              const SizedBox(height: KcSpacing.xs),
              const KcStatusText(label: 'Habis', tone: KcStatusTone.error),
            ],

            if (item.priceChanged) ...[
              const SizedBox(height: KcSpacing.xs),
              const KcStatusText(
                label: 'Harga berubah',
                tone: KcStatusTone.warning,
              ),
            ],

            const SizedBox(height: KcSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.itemNote != null && item.itemNote!.isNotEmpty
                        ? 'Catatan: ${item.itemNote}'
                        : 'Tanpa catatan item',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: isMutating ? null : onEditNote,
                  child: Text(
                    item.itemNote != null && item.itemNote!.isNotEmpty
                        ? 'Ubah catatan'
                        : 'Tambah catatan',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CartItemNoteDialog extends StatefulWidget {
  const _CartItemNoteDialog({
    required this.menuName,
    required this.initialNote,
  });

  final String menuName;
  final String initialNote;

  @override
  State<_CartItemNoteDialog> createState() => _CartItemNoteDialogState();
}

class _CartItemNoteDialogState extends State<_CartItemNoteDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Catatan untuk ${widget.menuName}'),
      content: KcFormField(
        label: 'Catatan item',
        controller: _controller,
        hintText: 'Contoh: sambal dipisah',
        maxLines: 3,
        minLines: 2,
        maxLength: 300,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

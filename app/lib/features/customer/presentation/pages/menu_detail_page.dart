import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_checkout_action_bar.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-CUSTOMER-003 — Detail Menu (STATUS: DRAFT).
///
/// Jumlah mulai dari 1, catatan per item opsional, total = jumlah × harga,
/// dan konfirmasi ganti keranjang via [KcConfirmSheet] bila kantin berbeda.
class MenuDetailPage extends StatefulWidget {
  const MenuDetailPage({
    super.key,
    required this.detail,
    required this.onAddToCart,
    this.onOpenCart,
    this.currentCartStallId,
    this.currentCartStallName,
    this.cartItemCount = 0,
    this.isSubmitting = false,
    this.photoProvider,
  });

  final CustomerMenuDetailDto detail;
  final Future<void> Function(int quantity, String? itemNote, bool replaceStall)
  onAddToCart;
  final VoidCallback? onOpenCart;
  final String? currentCartStallId;
  final String? currentCartStallName;
  final int cartItemCount;
  final bool isSubmitting;
  final ImageProvider<Object>? photoProvider;

  @override
  State<MenuDetailPage> createState() => _MenuDetailPageState();
}

class _MenuDetailPageState extends State<MenuDetailPage> {
  int _quantity = 1;
  final _noteController = TextEditingController();
  bool _isConfirming = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  String? _resolveBlocker() {
    final stall = widget.detail.stall;
    final menu = widget.detail.menu;
    if (!stall.ownerActive) return 'Kantin sementara tidak menerima pesanan.';
    if (!stall.isOpen) return 'Kantin sedang tutup.';
    if (!menu.isListed) return 'Menu sudah tidak tersedia.';
    if (!menu.isAvailable) return 'Menu sedang habis.';
    return null;
  }

  Future<void> _handleAddPressed() async {
    if (!widget.detail.canOrder || widget.isSubmitting || _isConfirming) return;
    var replaceStall = false;
    final hasOtherStall =
        widget.currentCartStallId != null &&
        widget.currentCartStallId!.isNotEmpty &&
        widget.currentCartStallId != widget.detail.stall.id;

    if (hasOtherStall) {
      _isConfirming = true;
      bool? confirmed;
      try {
        confirmed = await KcConfirmSheet.show(
          context,
          title: 'Ganti isi keranjang?',
          description:
              'Keranjang kamu saat ini berisi menu dari '
              '${widget.currentCartStallName ?? 'kantin lain'}. '
              'Ganti keranjang dengan menu dari ${widget.detail.stall.name}?',
          confirmLabel: 'Ganti Keranjang',
          cancelLabel: 'Batal',
          isDestructive: true,
        );
      } finally {
        _isConfirming = false;
      }
      if (confirmed != true || !mounted || widget.isSubmitting) {
        return;
      }
      replaceStall = true;
    }

    final note = _noteController.text.trim();
    await widget.onAddToCart(
      _quantity,
      note.isEmpty ? null : note,
      replaceStall,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final menu = widget.detail.menu;
    final stall = widget.detail.stall;
    final blocker = _resolveBlocker();

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('Detail Menu'),
        actions: [
          if (widget.onOpenCart != null)
            IconButton(
              onPressed: widget.onOpenCart,
              tooltip: 'Keranjang',
              constraints: const BoxConstraints(
                minWidth: KcSizes.minimumTouchTarget,
                minHeight: KcSizes.minimumTouchTarget,
              ),
              icon: widget.cartItemCount > 0
                  ? Badge.count(
                      count: widget.cartItemCount,
                      child: const Icon(
                        Icons.shopping_cart_outlined,
                        semanticLabel: 'Keranjang',
                      ),
                    )
                  : const Icon(
                      Icons.shopping_cart_outlined,
                      semanticLabel: 'Keranjang',
                    ),
            ),
        ],
      ),
      bottomNavigationBar: KcCheckoutActionBar(
        totalLabel: 'Subtotal ($_quantity item)',
        totalAmount: menu.price * _quantity,
        actionLabel: 'Tambah ke Keranjang',
        loadingLabel: 'Menambahkan...',
        blockerMessage: blocker,
        isLoading: widget.isSubmitting,
        isDisabled: !widget.detail.canOrder,
        onAction: _handleAddPressed,
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(KcRadius.card),
                  child: Container(
                    color: colors.surfaceContainer,
                    child: widget.photoProvider != null
                        ? Image(
                            image: widget.photoProvider!,
                            fit: BoxFit.cover,
                            semanticLabel: 'Foto ${menu.name}',
                            errorBuilder: (_, _, _) => Icon(
                              Icons.restaurant_menu_outlined,
                              size: 48,
                              color: colors.onSurfaceVariant,
                            ),
                          )
                        : Icon(
                            Icons.restaurant_menu_outlined,
                            size: 48,
                            color: colors.onSurfaceVariant,
                            semanticLabel: 'Foto menu',
                          ),
                  ),
                ),
              ),
              const SizedBox(height: KcSpacing.md),
              Wrap(
                spacing: KcSpacing.xs,
                runSpacing: KcSpacing.xs,
                children: [
                  if (menu.categoryName.isNotEmpty)
                    KcStatusText(
                      label: menu.categoryName,
                      tone: KcStatusTone.neutral,
                    ),
                  KcStatusText(
                    label: menu.isAvailable ? 'Tersedia' : 'Habis',
                    tone: menu.isAvailable
                        ? KcStatusTone.success
                        : KcStatusTone.error,
                  ),
                ],
              ),
              const SizedBox(height: KcSpacing.sm),
              Text(
                menu.name,
                style: textTheme.headlineLarge?.copyWith(
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                stall.name,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: KcSpacing.xs),
              Text(
                KcFormatters.idr(menu.price),
                style: textTheme.titleLarge?.copyWith(color: colors.primary),
              ),
              if (menu.description.isNotEmpty) ...[
                const SizedBox(height: KcSpacing.md),
                Text(
                  menu.description,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: KcSpacing.lg),

              // Kontrol jumlah mulai 1 (minus berhenti di 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Jumlah',
                    style: textTheme.titleMedium?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton.outlined(
                        onPressed: _quantity > 1 && !widget.isSubmitting
                            ? () => setState(() => _quantity--)
                            : null,
                        tooltip: 'Kurangi jumlah',
                        constraints: const BoxConstraints(
                          minWidth: KcSizes.minimumTouchTarget,
                          minHeight: KcSizes.minimumTouchTarget,
                        ),
                        icon: const Icon(
                          Icons.remove_rounded,
                          semanticLabel: 'Kurangi jumlah',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: KcSpacing.md,
                        ),
                        child: Text(
                          '$_quantity',
                          key: const ValueKey<String>('menu-detail-qty'),
                          style: textTheme.titleMedium,
                        ),
                      ),
                      IconButton.outlined(
                        onPressed: !widget.isSubmitting
                            ? () => setState(() => _quantity++)
                            : null,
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
              const SizedBox(height: KcSpacing.md),

              // Catatan per item opsional
              KcFormField(
                label: 'Catatan item (opsional)',
                controller: _noteController,
                hintText: 'Contoh: tidak pedas, tanpa bawang',
                maxLines: 3,
                minLines: 2,
                maxLength: 300,
                enabled: !widget.isSubmitting,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

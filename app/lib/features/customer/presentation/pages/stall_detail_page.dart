import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/widgets/compact_menu_card.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_search_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-CUSTOMER-002 — Detail Kantin dan Daftar Menu.
///
/// Subhalaman tanpa bottom navigation. Pencarian menu hanya menyaring menu
/// di dalam kantin terpilih; membedakan jelas Kantin Tutup vs Owner nonaktif
/// ("Kantin sementara tidak menerima pesanan"); menu diarsipkan tidak tampil;
/// menu Habis menonaktifkan aksi tambah; kontrol kuantitas inline (`Tambah`
/// <-> `- qty +`) terhubung langsung ke state keranjang aktif kantin ini.
class StallDetailPage extends StatefulWidget {
  const StallDetailPage({
    super.key,
    required this.detail,
    required this.onOpenCart,
    required this.onOpenMenu,
    required this.onAddMenu,
    this.onIncrementMenu,
    this.onDecrementMenu,
    this.cart,
    this.mutatingMenuIds = const <String>{},
    this.isCartMutating = false,
    this.cartItemCount = 0,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.stallPhotoProvider,
  });

  final CustomerStallDetailDto? detail;
  final VoidCallback onOpenCart;
  final ValueChanged<CatalogMenuItemDto> onOpenMenu;
  final ValueChanged<CatalogMenuItemDto> onAddMenu;
  final ValueChanged<CatalogMenuItemDto>? onIncrementMenu;
  final ValueChanged<CatalogMenuItemDto>? onDecrementMenu;
  final CustomerCartDto? cart;
  final Set<String> mutatingMenuIds;
  final bool isCartMutating;
  final int cartItemCount;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final ImageProvider<Object>? stallPhotoProvider;

  @override
  State<StallDetailPage> createState() => _StallDetailPageState();
}

class _StallDetailPageState extends State<StallDetailPage> {
  String _menuQuery = '';
  String? _selectedCategoryName;

  void _showScheduleSheet(List<StallScheduleDto> schedules) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final colors = theme.colorScheme;
        final textTheme = theme.textTheme;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              KcSpacing.pageHorizontal,
              KcSpacing.xs,
              KcSpacing.pageHorizontal,
              KcSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Jam Operasional (Informatif)',
                  style: textTheme.titleLarge?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: KcSpacing.xs),
                Text(
                  'Status Buka/Tutup kantin diatur langsung oleh pemilik kantin.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KcSpacing.md),
                if (schedules.isEmpty)
                  Text(
                    'Belum ada jadwal operasional yang dicantumkan.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  for (final s in schedules)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: KcSpacing.xs / 2,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(s.dayLabel, style: textTheme.bodyMedium),
                          Text(
                            s.isOpenDay &&
                                    s.openTime != null &&
                                    s.closeTime != null
                                ? '${s.openTime} - ${s.closeTime}'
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
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final detail = widget.detail;
    final effectiveCartCount = widget.cart?.itemCount ?? widget.cartItemCount;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: Text(detail?.stall.name ?? 'Detail Kantin'),
        actions: [
          IconButton(
            onPressed: widget.onOpenCart,
            tooltip: 'Keranjang',
            constraints: const BoxConstraints(
              minWidth: KcSizes.minimumTouchTarget,
              minHeight: KcSizes.minimumTouchTarget,
            ),
            icon: effectiveCartCount > 0
                ? Badge.count(
                    count: effectiveCartCount,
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
      body: SafeArea(
        top: false,
        child: _buildBody(detail: detail, colors: colors, textTheme: textTheme),
      ),
    );
  }

  Widget _buildBody({
    required CustomerStallDetailDto? detail,
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    if (widget.isLoading && detail == null) {
      return const KcLoadingState(message: 'Memuat detail kantin...');
    }
    if (widget.errorMessage != null && detail == null) {
      return KcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Gagal memuat detail kantin',
        description: widget.errorMessage,
        actionLabel: widget.onRetry != null ? 'Coba Lagi' : null,
        onAction: widget.onRetry,
      );
    }
    if (detail == null) {
      return const KcEmptyState(
        icon: Icons.storefront_outlined,
        title: 'Kantin tidak ditemukan',
      );
    }

    final stall = detail.stall;
    // Hanya menu aktif (non-arsip) yang boleh muncul di katalog aktif.
    final activeMenus = detail.menus.where((m) => m.isListed).toList();
    final filteredMenus = activeMenus.where((menu) {
      final matchesCategory =
          _selectedCategoryName == null ||
          menu.categoryName.toLowerCase() ==
              _selectedCategoryName!.toLowerCase();
      final q = _menuQuery.trim().toLowerCase();
      final matchesQuery =
          q.isEmpty ||
          menu.name.toLowerCase().contains(q) ||
          menu.description.toLowerCase().contains(q);
      return matchesCategory && matchesQuery;
    }).toList();

    final categoryNames = detail.categories.isNotEmpty
        ? detail.categories.map((c) => c.name).toList()
        : activeMenus
              .map((m) => m.categoryName)
              .where((name) => name.isNotEmpty)
              .toSet()
              .toList();

    final sameStallCart =
        widget.cart != null && widget.cart!.stall?.id == stall.id;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            KcSpacing.pageHorizontal,
            KcSpacing.xs,
            KcSpacing.pageHorizontal,
            KcSpacing.sm,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Baris atas: foto 56x56 kiri + lokasi & (status + Lihat jadwal) kanan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(KcRadius.control),
                      child: Container(
                        width: 56,
                        height: 56,
                        color: colors.surfaceContainer,
                        child: widget.stallPhotoProvider != null
                            ? Image(
                                image: widget.stallPhotoProvider!,
                                fit: BoxFit.cover,
                                semanticLabel: 'Foto ${stall.name}',
                                errorBuilder: (_, _, _) => Icon(
                                  Icons.storefront_outlined,
                                  size: 26,
                                  color: colors.onSurfaceVariant,
                                ),
                              )
                            : Icon(
                                Icons.storefront_outlined,
                                size: 26,
                                color: colors.onSurfaceVariant,
                                semanticLabel: 'Foto kantin',
                              ),
                      ),
                    ),
                    const SizedBox(width: KcSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (stall.block.isNotEmpty) ...[
                            Text(
                              stall.block,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: KcSpacing.xs / 2),
                          ],
                          Wrap(
                            spacing: KcSpacing.sm,
                            runSpacing: KcSpacing.xs / 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              KcStatusText(
                                label: stall.isOpen ? 'Buka' : 'Tutup',
                                tone: stall.isOpen
                                    ? KcStatusTone.success
                                    : KcStatusTone.neutral,
                              ),
                              TextButton(
                                onPressed: () =>
                                    _showScheduleSheet(detail.schedules),
                                style: TextButton.styleFrom(
                                  alignment: Alignment.centerLeft,
                                  minimumSize: const Size(0, 32),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 2,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  tapTargetSize: MaterialTapTargetSize.padded,
                                ),
                                child: const Text('Lihat jadwal'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Baris bawah full-width: deskripsi kantin sejajar tepi kiri ikon toko
                if (stall.description.isNotEmpty) ...[
                  const SizedBox(height: KcSpacing.xs),
                  Text(
                    stall.description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],

                // Bedakan tegas antara Owner nonaktif vs Kantin Tutup
                if (!stall.ownerActive) ...[
                  const SizedBox(height: KcSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(KcSpacing.sm),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(KcRadius.control),
                    ),
                    child: Text(
                      'Kantin sementara tidak menerima pesanan',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                ] else if (!stall.isOpen) ...[
                  const SizedBox(height: KcSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(KcSpacing.sm),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(KcRadius.control),
                    ),
                    child: Text(
                      'Kantin sedang tutup. Kamu tetap dapat melihat daftar menu.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: KcSpacing.md),

                // Heading Daftar Menu + pencarian lokal khusus kantin ini
                Text(
                  'Daftar Menu',
                  style: textTheme.titleMedium?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: KcSpacing.xs),
                KcSearchField(
                  hintText: 'Cari menu di kantin ini',
                  onChanged: (value) => setState(() => _menuQuery = value),
                  onCleared: () => setState(() => _menuQuery = ''),
                ),
                const SizedBox(height: KcSpacing.xs),

                // Filter kategori dinamis: Semua + kategori Owner
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Semua'),
                        selected: _selectedCategoryName == null,
                        onSelected: (_) =>
                            setState(() => _selectedCategoryName = null),
                      ),
                      for (final cat in categoryNames) ...[
                        const SizedBox(width: KcSpacing.xs),
                        ChoiceChip(
                          label: Text(cat),
                          selected: _selectedCategoryName == cat,
                          onSelected: (_) =>
                              setState(() => _selectedCategoryName = cat),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        if (filteredMenus.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: KcEmptyState(
              icon: Icons.restaurant_menu_outlined,
              title: 'Menu tidak ditemukan',
              description: 'Coba kata kunci atau kategori lain di kantin ini.',
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              KcSpacing.pageHorizontal,
              KcSpacing.xs,
              KcSpacing.pageHorizontal,
              KcSpacing.lg,
            ),
            sliver: SliverList.separated(
              itemCount: filteredMenus.length,
              separatorBuilder: (_, _) => const SizedBox(height: KcSpacing.sm),
              itemBuilder: (context, index) {
                final menu = filteredMenus[index];
                final cartQty = sameStallCart
                    ? widget.cart!.quantityForMenu(menu.id)
                    : 0;
                final itemMutating =
                    widget.mutatingMenuIds.contains(menu.id) ||
                    (widget.isCartMutating && widget.mutatingMenuIds.isEmpty);
                return CompactMenuCard(
                  menu: menu,
                  canOrder: stall.canAcceptOrders,
                  cartQuantity: cartQty,
                  isMutating: itemMutating,
                  onTap: () => widget.onOpenMenu(menu),
                  onAddPressed: () => widget.onAddMenu(menu),
                  onIncrementPressed: () =>
                      (widget.onIncrementMenu ?? widget.onAddMenu)(menu),
                  onDecrementPressed: widget.onDecrementMenu != null
                      ? () => widget.onDecrementMenu!(menu)
                      : null,
                );
              },
            ),
          ),
      ],
    );
  }
}

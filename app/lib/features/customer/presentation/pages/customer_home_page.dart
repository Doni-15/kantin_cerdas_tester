import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/widgets/compact_stall_card.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_search_field.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-CUSTOMER-001 — Beranda Customer (STATUS: FINAL · LOCKED).
///
/// Header tunggal "Mau makan apa hari ini?" + ikon keranjang kanan atas
/// (tanpa judul kecil "Kantin Cerdas" dan tanpa ikon Profil duplikat);
/// field "Cari makanan atau kantin..."; heading "Jelajahi Kantin" + filter
/// Semua/Buka/Tutup; kartu horizontal ringkas; tanpa pemilihan universitas,
/// banner AI, rating, atau diskon.
class CustomerHomePage extends StatelessWidget {
  const CustomerHomePage({
    super.key,
    required this.stalls,
    required this.selectedFilter,
    required this.onSelectFilter,
    required this.onOpenStall,
    required this.onOpenCart,
    required this.onOpenSearch,
    this.cartItemCount = 0,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
  });

  final List<CatalogStallDto> stalls;
  final CustomerStallFilter selectedFilter;
  final ValueChanged<CustomerStallFilter> onSelectFilter;
  final ValueChanged<CatalogStallDto> onOpenStall;
  final VoidCallback onOpenCart;
  final ValueChanged<String> onOpenSearch;
  final int cartItemCount;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;

  List<CatalogStallDto> get _visibleStalls => switch (selectedFilter) {
    CustomerStallFilter.all => stalls,
    CustomerStallFilter.open => stalls.where((s) => s.isOpen).toList(),
    CustomerStallFilter.closed => stalls.where((s) => !s.isOpen).toList(),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final visible = _visibleStalls;

    return SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              KcSpacing.pageHorizontal,
              KcSpacing.md,
              KcSpacing.pageHorizontal,
              KcSpacing.sm,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header tunggal + ikon keranjang kanan atas
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          'Mau makan apa hari ini?',
                          style: textTheme.headlineLarge?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: KcSpacing.xs),
                      _CartIconButton(
                        count: cartItemCount,
                        onPressed: onOpenCart,
                      ),
                    ],
                  ),
                  const SizedBox(height: KcSpacing.md),

                  // Field pencarian ringkas menuju Cari Global
                  KcSearchField(
                    hintText: 'Cari makanan atau kantin...',
                    onSubmitted: onOpenSearch,
                  ),
                  const SizedBox(height: KcSpacing.lg),

                  // Heading "Jelajahi Kantin" + filter chip Semua / Buka / Tutup
                  Text(
                    'Jelajahi Kantin',
                    style: textTheme.titleLarge?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: KcSpacing.sm),
                  Wrap(
                    spacing: KcSpacing.xs,
                    runSpacing: KcSpacing.xs,
                    children: [
                      for (final filter in CustomerStallFilter.values)
                        ChoiceChip(
                          label: Text(filter.label),
                          selected: selectedFilter == filter,
                          onSelected: (_) => onSelectFilter(filter),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          if (isLoading && stalls.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: KcLoadingState(message: 'Memuat daftar kantin...'),
            )
          else if (errorMessage != null && stalls.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: KcEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Katalog belum tersedia',
                description: errorMessage,
                actionLabel: onRetry != null ? 'Coba Lagi' : null,
                onAction: onRetry,
              ),
            )
          else if (visible.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: KcEmptyState(
                icon: Icons.storefront_outlined,
                title: 'Tidak ada kantin ditemukan',
                description: 'Coba pilih filter lain untuk melihat kantin.',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                KcSpacing.pageHorizontal,
                KcSpacing.xs,
                KcSpacing.pageHorizontal,
                KcSpacing.lg * 2,
              ),
              sliver: SliverList.separated(
                itemCount: visible.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: KcSpacing.sm),
                itemBuilder: (context, index) {
                  final stall = visible[index];
                  return CompactStallCard(
                    stall: stall,
                    onTap: () => onOpenStall(stall),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _CartIconButton extends StatelessWidget {
  const _CartIconButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final icon = const Icon(
      Icons.shopping_cart_outlined,
      semanticLabel: 'Keranjang',
    );
    return IconButton(
      onPressed: onPressed,
      tooltip: 'Keranjang',
      constraints: const BoxConstraints(
        minWidth: KcSizes.minimumTouchTarget,
        minHeight: KcSizes.minimumTouchTarget,
      ),
      icon: count > 0 ? Badge.count(count: count, child: icon) : icon,
    );
  }
}

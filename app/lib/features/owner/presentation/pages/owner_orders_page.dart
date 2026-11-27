import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-OWNER-005 — Daftar Pesanan Owner (STATUS: DRAFT).
///
/// Dua tab utama (`Aktif` dan `Riwayat`), pintasan `Cari / Pindai`,
/// filter status ringkas pada tab `Aktif`, serta daftar baris bersih
/// (tanpa deretan tombol aksi di tiap baris).
class OwnerOrdersPage extends StatefulWidget {
  const OwnerOrdersPage({
    super.key,
    required this.ordersState,
    required this.onSelectStatusFilter,
    required this.onOpenOrderDetail,
    required this.onOpenScan,
    this.onRefresh,
  });

  final OwnerOrdersState ordersState;
  final ValueChanged<KcOrderStatus?> onSelectStatusFilter;
  final ValueChanged<OwnerOrderSummaryDto> onOpenOrderDetail;
  final VoidCallback onOpenScan;
  final VoidCallback? onRefresh;

  @override
  State<OwnerOrdersPage> createState() => _OwnerOrdersPageState();
}

class _OwnerOrdersPageState extends State<OwnerOrdersPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final ordersState = widget.ordersState;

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
                    'Pesanan',
                    style: textTheme.headlineLarge?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: KcSizes.minimumTouchTarget,
                  ),
                  child: OutlinedButton.icon(
                    onPressed: widget.onOpenScan,
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    label: const Text('Cari / Pindai'),
                  ),
                ),
              ],
            ),
          ),
          TabBar(
            controller: _tabController,
            labelColor: colors.primary,
            unselectedLabelColor: colors.onSurfaceVariant,
            indicatorColor: colors.primary,
            tabs: const [
              Tab(text: 'Aktif'),
              Tab(text: 'Riwayat'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _ActiveOrdersTab(
                  ordersState: ordersState,
                  onSelectFilter: widget.onSelectStatusFilter,
                  onOpenOrderDetail: widget.onOpenOrderDetail,
                  onRefresh: widget.onRefresh,
                ),
                _HistoryOrdersTab(
                  ordersState: ordersState,
                  onOpenOrderDetail: widget.onOpenOrderDetail,
                  onRefresh: widget.onRefresh,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveOrdersTab extends StatelessWidget {
  const _ActiveOrdersTab({
    required this.ordersState,
    required this.onSelectFilter,
    required this.onOpenOrderDetail,
    this.onRefresh,
  });

  final OwnerOrdersState ordersState;
  final ValueChanged<KcOrderStatus?> onSelectFilter;
  final ValueChanged<OwnerOrderSummaryDto> onOpenOrderDetail;
  final VoidCallback? onRefresh;

  static const List<KcOrderStatus?> _filters = <KcOrderStatus?>[
    null,
    KcOrderStatus.menungguKonfirmasi,
    KcOrderStatus.diproses,
    KcOrderStatus.siapDiambil,
  ];

  @override
  Widget build(BuildContext context) {
    final items = ordersState.filteredActiveOrders;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            KcSpacing.pageHorizontal,
            KcSpacing.sm,
            KcSpacing.pageHorizontal,
            KcSpacing.xs,
          ),
          child: Row(
            children: [
              for (var i = 0; i < _filters.length; i++) ...[
                if (i > 0) const SizedBox(width: KcSpacing.xs),
                ChoiceChip(
                  label: Text(_filters[i]?.label ?? 'Semua'),
                  selected: ordersState.statusFilter == _filters[i],
                  onSelected: (_) => onSelectFilter(_filters[i]),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: _OrderListBody(
            items: items,
            isLoading:
                ordersState.isLoadingActive && ordersState.activeOrders.isEmpty,
            errorMessage: ordersState.activeOrders.isEmpty
                ? ordersState.errorMessage
                : null,
            emptyTitle: ordersState.statusFilter == null
                ? 'Belum ada pesanan aktif'
                : 'Tidak ada pesanan ${ordersState.statusFilter!.label}',
            emptyDescription:
                'Pesanan masuk yang perlu ditangani akan tampil di sini.',
            onOpenOrderDetail: onOpenOrderDetail,
            onRetry: onRefresh,
          ),
        ),
      ],
    );
  }
}

class _HistoryOrdersTab extends StatelessWidget {
  const _HistoryOrdersTab({
    required this.ordersState,
    required this.onOpenOrderDetail,
    this.onRefresh,
  });

  final OwnerOrdersState ordersState;
  final ValueChanged<OwnerOrderSummaryDto> onOpenOrderDetail;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    return _OrderListBody(
      items: ordersState.historyOrders,
      isLoading:
          ordersState.isLoadingHistory && ordersState.historyOrders.isEmpty,
      errorMessage: ordersState.historyOrders.isEmpty
          ? ordersState.errorMessage
          : null,
      emptyTitle: 'Belum ada riwayat pesanan',
      emptyDescription:
          'Pesanan yang selesai atau berakhir akan tercatat di sini.',
      onOpenOrderDetail: onOpenOrderDetail,
      onRetry: onRefresh,
    );
  }
}

class _OrderListBody extends StatelessWidget {
  const _OrderListBody({
    required this.items,
    required this.isLoading,
    required this.emptyTitle,
    required this.emptyDescription,
    required this.onOpenOrderDetail,
    this.errorMessage,
    this.onRetry,
  });

  final List<OwnerOrderSummaryDto> items;
  final bool isLoading;
  final String? errorMessage;
  final String emptyTitle;
  final String emptyDescription;
  final ValueChanged<OwnerOrderSummaryDto> onOpenOrderDetail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    if (isLoading) {
      return const KcLoadingState(message: 'Memuat daftar pesanan...');
    }
    if (errorMessage != null && errorMessage!.trim().isNotEmpty) {
      return KcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Gagal memuat pesanan',
        description: errorMessage,
        actionLabel: onRetry != null ? 'Coba Lagi' : null,
        onAction: onRetry,
      );
    }
    if (items.isEmpty) {
      return KcEmptyState(
        icon: Icons.receipt_long_outlined,
        title: emptyTitle,
        description: emptyDescription,
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        KcSpacing.pageHorizontal,
        KcSpacing.sm,
        KcSpacing.pageHorizontal,
        KcSpacing.lg,
      ),
      children: [
        Material(
          color: colors.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KcRadius.card),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const Divider(),
                InkWell(
                  onTap: () => onOpenOrderDetail(items[i]),
                  child: Padding(
                    padding: const EdgeInsets.all(KcSpacing.md),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      items[i].customerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.titleMedium,
                                    ),
                                  ),
                                  const SizedBox(width: KcSpacing.xs),
                                  Text(
                                    '#${items[i].orderNumber}',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                KcFormatters.wibDateTime(items[i].createdAt),
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: KcSpacing.xs),
                              Text(
                                items[i].itemSummary.isNotEmpty
                                    ? items[i].itemSummary
                                    : '${items[i].itemCount} item',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodyMedium,
                              ),
                              const SizedBox(height: KcSpacing.xs),
                              Row(
                                children: [
                                  Text(
                                    KcFormatters.idr(items[i].totalAmount),
                                    style: textTheme.titleSmall?.copyWith(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                  const SizedBox(width: KcSpacing.sm),
                                  Flexible(
                                    child: KcStatusText(
                                      label: items[i].status.label,
                                      tone: items[i].status.statusTone,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: KcSpacing.xs),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

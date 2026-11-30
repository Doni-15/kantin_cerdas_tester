import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-CUSTOMER-007 — Pesanan Aktif dan Riwayat (STATUS: DRAFT).
///
/// Tab Aktif (3 status berjalan) & Tab Riwayat (6 status terminal termasuk
/// `Gagal Diambil`), tanpa barcode di dalam kartu daftar.
class CustomerOrdersPage extends StatelessWidget {
  const CustomerOrdersPage({
    super.key,
    required this.activeOrders,
    required this.historyOrders,
    required this.onOpenOrder,
    this.onBrowseStalls,
    this.onRefresh,
    this.isLoadingActive = false,
    this.isLoadingHistory = false,
    this.errorMessage,
  });

  final List<CustomerOrderSummaryDto> activeOrders;
  final List<CustomerOrderSummaryDto> historyOrders;
  final ValueChanged<CustomerOrderSummaryDto> onOpenOrder;
  final VoidCallback? onBrowseStalls;
  final VoidCallback? onRefresh;
  final bool isLoadingActive;
  final bool isLoadingHistory;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return DefaultTabController(
      length: 2,
      child: SafeArea(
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pesanan',
                    style: textTheme.headlineLarge?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Pantau pesanan berjalan dan lihat riwayat transaksi.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TabBar(
              labelColor: colors.primary,
              unselectedLabelColor: colors.onSurfaceVariant,
              indicatorColor: colors.primary,
              tabs: const [
                Tab(text: 'Aktif'),
                Tab(text: 'Riwayat'),
              ],
            ),
            if (errorMessage != null &&
                errorMessage!.trim().isNotEmpty &&
                (activeOrders.isNotEmpty || historyOrders.isNotEmpty))
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  KcSpacing.pageHorizontal,
                  KcSpacing.sm,
                  KcSpacing.pageHorizontal,
                  0,
                ),
                child: Container(
                  padding: const EdgeInsets.all(KcSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(KcRadius.control),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          errorMessage!.trim(),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                        ),
                      ),
                      if (onRefresh != null)
                        TextButton(
                          onPressed: onRefresh,
                          child: const Text('Muat Ulang'),
                        ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: TabBarView(
                children: [
                  _OrderListTab(
                    orders: activeOrders,
                    isLoading: isLoadingActive,
                    errorMessage: errorMessage,
                    onRetry: onRefresh,
                    emptyTitle: 'Belum ada pesanan aktif',
                    emptyDescription:
                        'Pesanan yang sedang diproses akan muncul di sini.',
                    emptyActionLabel: onBrowseStalls != null
                        ? 'Jelajahi Kantin'
                        : null,
                    onEmptyAction: onBrowseStalls,
                    onOpenOrder: onOpenOrder,
                  ),
                  _OrderListTab(
                    orders: historyOrders,
                    isLoading: isLoadingHistory,
                    errorMessage: errorMessage,
                    onRetry: onRefresh,
                    emptyTitle: 'Belum ada riwayat pesanan',
                    emptyDescription:
                        'Pesanan selesai, dibatalkan, atau gagal akan tercatat di sini.',
                    onOpenOrder: onOpenOrder,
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

class _OrderListTab extends StatelessWidget {
  const _OrderListTab({
    required this.orders,
    required this.isLoading,
    required this.emptyTitle,
    required this.emptyDescription,
    required this.onOpenOrder,
    this.errorMessage,
    this.onRetry,
    this.emptyActionLabel,
    this.onEmptyAction,
  });

  final List<CustomerOrderSummaryDto> orders;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final String emptyTitle;
  final String emptyDescription;
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;
  final ValueChanged<CustomerOrderSummaryDto> onOpenOrder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    if (isLoading && orders.isEmpty) {
      return const KcLoadingState(message: 'Memuat pesanan...');
    }
    if (orders.isEmpty &&
        errorMessage != null &&
        errorMessage!.trim().isNotEmpty) {
      return KcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Gagal memuat pesanan',
        description: errorMessage!.trim(),
        actionLabel: onRetry != null ? 'Coba Lagi' : null,
        onAction: onRetry,
      );
    }
    if (orders.isEmpty) {
      return KcEmptyState(
        icon: Icons.receipt_long_outlined,
        title: emptyTitle,
        description: emptyDescription,
        actionLabel: emptyActionLabel,
        onAction: onEmptyAction,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        KcSpacing.pageHorizontal,
        KcSpacing.md,
        KcSpacing.pageHorizontal,
        KcSpacing.lg * 2,
      ),
      itemCount: orders.length,
      separatorBuilder: (_, _) => const SizedBox(height: KcSpacing.sm),
      itemBuilder: (context, index) {
        final order = orders[index];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onOpenOrder(order),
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
                          order.stallName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: KcSpacing.xs),
                      KcStatusText(
                        label: order.status.label,
                        tone: order.status.statusTone,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '#${order.orderNumber} · ${KcFormatters.wibDateTime(order.createdAt)}',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (order.itemSummary.isNotEmpty) ...[
                    const SizedBox(height: KcSpacing.xs),
                    Text(
                      order.itemSummary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: KcSpacing.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        KcFormatters.idr(order.totalAmount),
                        style: textTheme.titleSmall?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                      Text(
                        order.effectivePaymentStatus.label,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

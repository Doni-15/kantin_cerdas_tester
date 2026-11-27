import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-ADMIN-002 — Daftar Pengajuan Owner (STATUS: DRAFT).
///
/// Header tunggal `Pengajuan`, 2 tab (`Menunggu` dan `Riwayat`), baris bersih
/// pemohon + nama rencana kantin + status (tanpa tombol Setujui/Tolak di baris).
class AdminApplicationsPage extends StatefulWidget {
  const AdminApplicationsPage({
    super.key,
    required this.applicationsState,
    required this.onOpenDetail,
    this.onRetry,
  });

  final AdminApplicationsState applicationsState;
  final ValueChanged<AdminApplicationDto> onOpenDetail;
  final VoidCallback? onRetry;

  @override
  State<AdminApplicationsPage> createState() => _AdminApplicationsPageState();
}

class _AdminApplicationsPageState extends State<AdminApplicationsPage>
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
    final state = widget.applicationsState;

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
            child: Text(
              'Pengajuan',
              style: textTheme.headlineLarge?.copyWith(color: colors.onSurface),
            ),
          ),
          TabBar(
            controller: _tabController,
            labelColor: colors.primary,
            unselectedLabelColor: colors.onSurfaceVariant,
            indicatorColor: colors.primary,
            tabs: const [
              Tab(text: 'Menunggu'),
              Tab(text: 'Riwayat'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _ApplicationsList(
                  items: state.pendingItems,
                  isLoading:
                      state.isLoadingPending && state.pendingItems.isEmpty,
                  errorMessage: state.pendingItems.isEmpty
                      ? state.errorMessage
                      : null,
                  emptyTitle: 'Tidak ada pengajuan menunggu',
                  emptyDescription:
                      'Pengajuan baru dari Customer akan tampil di sini untuk direview.',
                  onOpenDetail: widget.onOpenDetail,
                  onRetry: widget.onRetry,
                ),
                _ApplicationsList(
                  items: state.historyItems,
                  isLoading:
                      state.isLoadingHistory && state.historyItems.isEmpty,
                  errorMessage: state.historyItems.isEmpty
                      ? state.errorMessage
                      : null,
                  emptyTitle: 'Belum ada riwayat pengajuan',
                  emptyDescription:
                      'Pengajuan yang sudah disetujui atau ditolak akan tercatat di sini.',
                  onOpenDetail: widget.onOpenDetail,
                  onRetry: widget.onRetry,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ApplicationsList extends StatelessWidget {
  const _ApplicationsList({
    required this.items,
    required this.isLoading,
    required this.emptyTitle,
    required this.emptyDescription,
    required this.onOpenDetail,
    this.errorMessage,
    this.onRetry,
  });

  final List<AdminApplicationDto> items;
  final bool isLoading;
  final String? errorMessage;
  final String emptyTitle;
  final String emptyDescription;
  final ValueChanged<AdminApplicationDto> onOpenDetail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    if (isLoading) {
      return const KcLoadingState(message: 'Memuat daftar pengajuan...');
    }
    if (errorMessage != null && errorMessage!.trim().isNotEmpty) {
      return KcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Gagal memuat pengajuan',
        description: errorMessage,
        actionLabel: onRetry != null ? 'Coba Lagi' : null,
        onAction: onRetry,
      );
    }
    if (items.isEmpty) {
      return KcEmptyState(
        icon: Icons.assignment_outlined,
        title: emptyTitle,
        description: emptyDescription,
      );
    }

    return ListView(
      padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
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
                ListTile(
                  title: Text(items[i].applicantName),
                  subtitle: Text(
                    '${items[i].plannedStallName} · ${KcFormatters.wibDate(items[i].createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KcStatusText(
                        label: items[i].status.label,
                        tone: items[i].status.tone,
                      ),
                      const SizedBox(width: KcSpacing.xs / 2),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  onTap: () => onOpenDetail(items[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

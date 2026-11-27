import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_search_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-ADMIN-004 — Daftar Kantin Read-Only (STATUS: DRAFT).
///
/// Header `Kantin`, pencarian nama kantin atau pemilik (`KcSearchField`),
/// serta satu daftar baris read-only. Tidak ada tombol edit, buka/tutup,
/// publish, hapus, atau lihat transaksi.
class AdminStallsPage extends StatelessWidget {
  const AdminStallsPage({
    super.key,
    required this.stallsState,
    required this.onQueryChanged,
    required this.onOpenStallDetail,
    this.onRetry,
  });

  final AdminStallsState stallsState;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<AdminStallDto> onOpenStallDetail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final items = stallsState.items;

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Kantin',
                  style: textTheme.headlineLarge?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: KcSpacing.sm),
                KcSearchField(
                  hintText: 'Cari kantin atau pemilik...',
                  onChanged: onQueryChanged,
                  onCleared: () => onQueryChanged(''),
                ),
              ],
            ),
          ),
          Expanded(
            child: _buildList(items: items, colors: colors),
          ),
        ],
      ),
    );
  }

  Widget _buildList({
    required List<AdminStallDto> items,
    required ColorScheme colors,
  }) {
    if (stallsState.isLoading && items.isEmpty) {
      return const KcLoadingState(message: 'Memuat daftar kantin...');
    }
    if (stallsState.errorMessage != null && items.isEmpty) {
      return KcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Gagal memuat daftar kantin',
        description: stallsState.errorMessage,
        actionLabel: onRetry != null ? 'Coba Lagi' : null,
        onAction: onRetry,
      );
    }
    if (items.isEmpty) {
      return const KcEmptyState(
        icon: Icons.storefront_outlined,
        title: 'Belum ada kantin terdaftar',
        description:
            'Kantin yang dibuat oleh Pemilik Kantin akan tampil di sini.',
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
                  leading: CircleAvatar(
                    backgroundColor: colors.surfaceContainer,
                    foregroundColor: colors.onSurfaceVariant,
                    child: const Icon(Icons.storefront_outlined, size: 20),
                  ),
                  title: Text(items[i].name),
                  subtitle: Text(
                    items[i].ownerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!items[i].isListed)
                        const KcStatusText(
                          label: 'Belum Diterbitkan',
                          tone: KcStatusTone.warning,
                        )
                      else
                        KcStatusText(
                          label: items[i].isOpen ? 'Buka' : 'Tutup',
                          tone: items[i].isOpen
                              ? KcStatusTone.success
                              : KcStatusTone.neutral,
                        ),
                      const SizedBox(width: KcSpacing.xs / 2),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  onTap: () => onOpenStallDetail(items[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

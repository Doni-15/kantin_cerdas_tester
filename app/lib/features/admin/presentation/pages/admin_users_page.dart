import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_search_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-ADMIN-003 — Daftar Pengguna (STATUS: DRAFT).
///
/// Header tunggal `Pengguna`, pencarian nama/email (`KcSearchField`), filter
/// ringkas role/status, serta satu permukaan daftar baris dengan divider halus.
class AdminUsersPage extends StatelessWidget {
  const AdminUsersPage({
    super.key,
    required this.usersState,
    required this.onQueryChanged,
    required this.onSelectRoleFilter,
    required this.onSelectStatusFilter,
    required this.onOpenUserDetail,
    this.onRetry,
  });

  final AdminUsersState usersState;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<KcAccountRole?> onSelectRoleFilter;
  final ValueChanged<bool?> onSelectStatusFilter;
  final ValueChanged<AdminUserDto> onOpenUserDetail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final items = usersState.items;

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
                  'Pengguna',
                  style: textTheme.headlineLarge?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: KcSpacing.sm),
                KcSearchField(
                  hintText: 'Cari nama atau email...',
                  onChanged: onQueryChanged,
                  onCleared: () => onQueryChanged(''),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: KcSpacing.pageHorizontal,
              vertical: KcSpacing.xs,
            ),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Semua Role'),
                  selected: usersState.roleFilter == null,
                  onSelected: (_) => onSelectRoleFilter(null),
                ),
                const SizedBox(width: KcSpacing.xs),
                ChoiceChip(
                  label: const Text('Customer'),
                  selected: usersState.roleFilter == KcAccountRole.customer,
                  onSelected: (_) => onSelectRoleFilter(KcAccountRole.customer),
                ),
                const SizedBox(width: KcSpacing.xs),
                ChoiceChip(
                  label: const Text('Owner'),
                  selected: usersState.roleFilter == KcAccountRole.owner,
                  onSelected: (_) => onSelectRoleFilter(KcAccountRole.owner),
                ),
                const SizedBox(width: KcSpacing.xs),
                ChoiceChip(
                  label: const Text('Admin'),
                  selected: usersState.roleFilter == KcAccountRole.admin,
                  onSelected: (_) => onSelectRoleFilter(KcAccountRole.admin),
                ),
                const SizedBox(width: KcSpacing.sm),
                ChoiceChip(
                  label: const Text('Aktif'),
                  selected: usersState.statusFilter == true,
                  onSelected: (selected) =>
                      onSelectStatusFilter(selected ? true : null),
                ),
                const SizedBox(width: KcSpacing.xs),
                ChoiceChip(
                  label: const Text('Nonaktif'),
                  selected: usersState.statusFilter == false,
                  onSelected: (selected) =>
                      onSelectStatusFilter(selected ? false : null),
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
    required List<AdminUserDto> items,
    required ColorScheme colors,
  }) {
    if (usersState.isLoading && items.isEmpty) {
      return const KcLoadingState(message: 'Memuat daftar pengguna...');
    }
    if (usersState.errorMessage != null && items.isEmpty) {
      return KcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Gagal memuat pengguna',
        description: usersState.errorMessage,
        actionLabel: onRetry != null ? 'Coba Lagi' : null,
        onAction: onRetry,
      );
    }
    if (items.isEmpty) {
      return const KcEmptyState(
        icon: Icons.people_outline_rounded,
        title: 'Tidak ada pengguna ditemukan',
        description: 'Coba ubah kata kunci pencarian atau filter role/status.',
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
                  title: Text(items[i].displayName),
                  subtitle: Text(
                    '${items[i].email} · ${items[i].roleLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KcStatusText(
                        label: items[i].isActive ? 'Aktif' : 'Nonaktif',
                        tone: items[i].isActive
                            ? KcStatusTone.success
                            : KcStatusTone.error,
                      ),
                      const SizedBox(width: KcSpacing.xs / 2),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  onTap: () => onOpenUserDetail(items[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

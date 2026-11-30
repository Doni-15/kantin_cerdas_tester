import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_search_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-OWNER-004 — Daftar Menu Aktif & Arsip (STATUS: DRAFT).
///
/// Header tunggal "Menu" (tanpa tombol Tambah di header); tab Menu Aktif & Arsip;
/// tautan Kategori Menu; dan FAB bulat `+` kanan bawah HANYA tampil pada tab
/// Menu Aktif.
class OwnerMenuListPage extends StatefulWidget {
  const OwnerMenuListPage({
    super.key,
    required this.menusState,
    required this.onOpenCategories,
    required this.onOpenAddMenu,
    required this.onOpenMenuDetail,
    required this.onToggleAvailability,
    this.onRetry,
    this.onTabChanged,
    this.menuPhotoFor,
    this.showStandaloneFab = true,
  });

  final OwnerMenusState menusState;
  final VoidCallback onOpenCategories;
  final VoidCallback onOpenAddMenu;
  final ValueChanged<OwnerMenuDto> onOpenMenuDetail;
  final void Function(String menuId, bool nextAvailable) onToggleAvailability;
  final VoidCallback? onRetry;
  final ValueChanged<bool>? onTabChanged;
  final bool showStandaloneFab;
  final Widget Function(OwnerMenuDto)? menuPhotoFor;

  @override
  State<OwnerMenuListPage> createState() => _OwnerMenuListPageState();
}

class _OwnerMenuListPageState extends State<OwnerMenuListPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _query = '';

  bool get _isOnActiveTab => _tabController.index == 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this)
      ..addListener(() {
        if (!_tabController.indexIsChanging) {
          setState(() {});
          widget.onTabChanged?.call(_isOnActiveTab);
        }
      });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<OwnerMenuDto> _filter(List<OwnerMenuDto> source) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return source;
    return source
        .where(
          (m) =>
              m.name.toLowerCase().contains(q) ||
              m.categoryName.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final active = _filter(widget.menusState.activeMenus);
    final archived = _filter(widget.menusState.archivedMenus);

    final content = SafeArea(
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
                  'Menu',
                  style: textTheme.headlineLarge?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: KcSpacing.sm),
                KcSearchField(
                  hintText: 'Cari menu kantin...',
                  onChanged: (v) => setState(() => _query = v),
                  onCleared: () => setState(() => _query = ''),
                ),
                const SizedBox(height: KcSpacing.xs),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.category_outlined),
                    title: const Text('Kategori Menu'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: widget.onOpenCategories,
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
              Tab(text: 'Menu Aktif'),
              Tab(text: 'Arsip'),
            ],
          ),
          if (widget.menusState.errorMessage != null &&
              widget.menusState.errorMessage!.trim().isNotEmpty &&
              (widget.menusState.activeMenus.isNotEmpty ||
                  widget.menusState.archivedMenus.isNotEmpty))
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KcSpacing.pageHorizontal,
                KcSpacing.xs,
                KcSpacing.pageHorizontal,
                0,
              ),
              child: Container(
                padding: const EdgeInsets.all(KcSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: BorderRadius.circular(KcRadius.control),
                ),
                child: Text(
                  widget.menusState.errorMessage!.trim(),
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
              ),
            ),
          Expanded(
            child:
                widget.menusState.isLoading &&
                    widget.menusState.activeMenus.isEmpty &&
                    widget.menusState.archivedMenus.isEmpty
                ? const KcLoadingState(message: 'Memuat menu...')
                : widget.menusState.errorMessage != null &&
                      widget.menusState.errorMessage!.trim().isNotEmpty &&
                      widget.menusState.activeMenus.isEmpty &&
                      widget.menusState.archivedMenus.isEmpty
                ? KcEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Gagal memuat menu',
                    description: widget.menusState.errorMessage!.trim(),
                    actionLabel: widget.onRetry != null ? 'Coba Lagi' : null,
                    onAction: widget.onRetry,
                  )
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _MenuListSection(
                        items: active,
                        isArchiveTab: false,
                        isMutating: widget.menusState.isMutating,
                        onOpenMenu: widget.onOpenMenuDetail,
                        menuPhotoFor: widget.menuPhotoFor,
                        onToggleAvailability: widget.onToggleAvailability,
                      ),
                      _MenuListSection(
                        items: archived,
                        isArchiveTab: true,
                        isMutating: widget.menusState.isMutating,
                        onOpenMenu: widget.onOpenMenuDetail,
                        menuPhotoFor: widget.menuPhotoFor,
                        onToggleAvailability: widget.onToggleAvailability,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );

    if (!widget.showStandaloneFab) {
      return content;
    }

    return Scaffold(
      backgroundColor: colors.surface,
      body: content,
      floatingActionButton: _isOnActiveTab
          ? FloatingActionButton(
              onPressed: widget.onOpenAddMenu,
              tooltip: 'Tambah Menu',
              shape: const CircleBorder(),
              child: const Icon(
                Icons.add_rounded,
                semanticLabel: 'Tambah Menu',
              ),
            )
          : null,
    );
  }
}

class _MenuListSection extends StatelessWidget {
  const _MenuListSection({
    required this.items,
    required this.isArchiveTab,
    required this.isMutating,
    required this.onOpenMenu,
    required this.onToggleAvailability,
    required this.menuPhotoFor,
  });

  final List<OwnerMenuDto> items;
  final bool isArchiveTab;
  final bool isMutating;
  final ValueChanged<OwnerMenuDto> onOpenMenu;
  final void Function(String menuId, bool nextAvailable) onToggleAvailability;

  final Widget Function(OwnerMenuDto)? menuPhotoFor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    if (items.isEmpty) {
      return KcEmptyState(
        icon: Icons.restaurant_menu_outlined,
        title: isArchiveTab ? 'Belum ada menu arsip' : 'Belum ada menu aktif',
        description: isArchiveTab
            ? 'Menu yang diarsipkan akan tampil di sini dan dapat dipulihkan kembali.'
            : 'Tekan tombol + untuk menambahkan menu pertama kantinmu.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        KcSpacing.pageHorizontal,
        KcSpacing.md,
        KcSpacing.pageHorizontal,
        KcSpacing.lg * 3,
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
                ListTile(
                  leading: menuPhotoFor == null
                      ? null
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(KcRadius.control),
                          child: SizedBox.square(
                            dimension: 44,
                            child: menuPhotoFor!(items[i]),
                          ),
                        ),
                  title: Text(items[i].name),
                  subtitle: Text(
                    '${items[i].categoryName} · ${KcFormatters.idr(items[i].price)}',
                  ),
                  trailing: isArchiveTab
                      ? const KcStatusText(
                          label: 'Diarsipkan',
                          tone: KcStatusTone.neutral,
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            KcStatusText(
                              label: items[i].isAvailable
                                  ? 'Tersedia'
                                  : 'Habis',
                              tone: items[i].isAvailable
                                  ? KcStatusTone.success
                                  : KcStatusTone.error,
                            ),
                            Switch(
                              value: items[i].isAvailable,
                              onChanged: isMutating
                                  ? null
                                  : (next) =>
                                        onToggleAvailability(items[i].id, next),
                            ),
                          ],
                        ),
                  onTap: () => onOpenMenu(items[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

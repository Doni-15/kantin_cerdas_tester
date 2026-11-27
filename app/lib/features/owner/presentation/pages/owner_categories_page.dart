import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-OWNER-003 — Pengelolaan Kategori Menu Clean (STATUS: DRAFT).
///
/// Tambah/ubah kategori via modal bottom sheet. Hapus kategori HANYA diizinkan
/// bila kosong dari menu aktif maupun menu arsip (`OWNER-004A`).
class OwnerCategoriesPage extends StatelessWidget {
  const OwnerCategoriesPage({
    super.key,
    required this.categoriesState,
    required this.onCreateCategory,
    required this.onRenameCategory,
    required this.onDeleteCategory,
  });

  final OwnerCategoriesState categoriesState;
  final Future<bool> Function(String name) onCreateCategory;
  final Future<bool> Function(String categoryId, String name) onRenameCategory;
  final Future<bool> Function(String categoryId) onDeleteCategory;

  Future<void> _openCategorySheet(
    BuildContext context, {
    OwnerCategoryDto? existing,
  }) async {
    final controller = TextEditingController(text: existing?.name ?? '');
    String? inlineError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final theme = Theme.of(context);
            final colors = theme.colorScheme;
            final textTheme = theme.textTheme;
            final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

            Future<void> submit() async {
              final trimmed = controller.text.trim();
              if (trimmed.isEmpty) {
                setModalState(() => inlineError = 'Nama kategori wajib diisi.');
                return;
              }
              final isDuplicate = categoriesState.items.any(
                (c) =>
                    c.id != existing?.id &&
                    c.name.toLowerCase() == trimmed.toLowerCase(),
              );
              if (isDuplicate) {
                setModalState(
                  () => inlineError = 'Nama kategori sudah digunakan.',
                );
                return;
              }
              final ok = existing == null
                  ? await onCreateCategory(trimmed)
                  : await onRenameCategory(existing.id, trimmed);
              if (ok && sheetContext.mounted) {
                Navigator.of(sheetContext).pop();
              }
            }

            Future<void> handleDelete() async {
              if (existing == null || !existing.canDelete) return;
              final confirmed = await KcConfirmSheet.show(
                context,
                title: 'Hapus kategori "${existing.name}"?',
                description: 'Kategori kosong ini akan dihapus permanen.',
                confirmLabel: 'Hapus',
                cancelLabel: 'Batal',
                isDestructive: true,
              );
              if (confirmed != true) return;
              final ok = await onDeleteCategory(existing.id);
              if (ok && sheetContext.mounted) {
                Navigator.of(sheetContext).pop();
              }
            }

            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  KcSpacing.pageHorizontal,
                  KcSpacing.xs,
                  KcSpacing.pageHorizontal,
                  KcSpacing.lg + bottomInset,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      existing == null ? 'Tambah Kategori' : 'Ubah Kategori',
                      style: textTheme.titleLarge,
                    ),
                    const SizedBox(height: KcSpacing.md),
                    KcFormField(
                      label: 'Nama kategori',
                      controller: controller,
                      hintText: 'Contoh: Makanan Berat',
                      errorText: inlineError,
                      maxLength: 60,
                    ),
                    if (existing != null) ...[
                      const SizedBox(height: KcSpacing.sm),
                      if (existing.canDelete)
                        OutlinedButton.icon(
                          onPressed: handleDelete,
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: colors.error,
                          ),
                          label: Text(
                            'Hapus Kategori',
                            style: textTheme.labelLarge?.copyWith(
                              color: colors.error,
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.all(KcSpacing.sm),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainer,
                            borderRadius: BorderRadius.circular(
                              KcRadius.control,
                            ),
                          ),
                          child: Text(
                            'Kategori tidak dapat dihapus karena masih digunakan oleh '
                            '${existing.activeMenuCount} menu aktif dan ${existing.archivedMenuCount} menu arsip. '
                            'Pindahkan menu terlebih dahulu.',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: KcSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(sheetContext).pop(),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: KcSpacing.sm),
                        Expanded(
                          child: FilledButton(
                            onPressed: submit,
                            child: const Text('Simpan'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final items = categoriesState.items;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Kategori Menu')),
      body: SafeArea(
        top: false,
        child: categoriesState.isLoading && items.isEmpty
            ? const KcLoadingState(message: 'Memuat kategori...')
            : SingleChildScrollView(
                padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${items.length} kategori',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: KcSpacing.sm),
                    if (items.isEmpty)
                      KcEmptyState(
                        icon: Icons.category_outlined,
                        title: 'Belum ada kategori',
                        description:
                            'Tambahkan kategori untuk mengelompokkan menu kantinmu.',
                        actionLabel: 'Tambah Kategori',
                        onAction: () => _openCategorySheet(context),
                      )
                    else ...[
                      // Satu permukaan daftar baris + divider tipis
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
                                title: Text(items[i].name),
                                subtitle: Text(
                                  '${items[i].activeMenuCount} aktif'
                                  '${items[i].archivedMenuCount > 0 ? ' · ${items[i].archivedMenuCount} arsip' : ''}',
                                ),
                                trailing: IconButton(
                                  onPressed: () => _openCategorySheet(
                                    context,
                                    existing: items[i],
                                  ),
                                  tooltip: 'Ubah ${items[i].name}',
                                  constraints: const BoxConstraints(
                                    minWidth: KcSizes.minimumTouchTarget,
                                    minHeight: KcSizes.minimumTouchTarget,
                                  ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    semanticLabel: 'Ubah kategori',
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: KcSpacing.lg),
                      KcPrimaryButton(
                        label: 'Tambah Kategori',
                        onPressed: () => _openCategorySheet(context),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

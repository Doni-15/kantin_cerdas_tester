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
    this.onRetry,
  });

  final OwnerCategoriesState categoriesState;
  final Future<bool> Function(String name) onCreateCategory;
  final Future<bool> Function(String categoryId, String name) onRenameCategory;
  final Future<bool> Function(String categoryId) onDeleteCategory;
  final VoidCallback? onRetry;

  Future<void> _openCategorySheet(
    BuildContext context, {
    OwnerCategoryDto? existing,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _OwnerCategorySheet(
        existing: existing,
        existingItems: categoriesState.items,
        onCreateCategory: onCreateCategory,
        onRenameCategory: onRenameCategory,
        onDeleteCategory: onDeleteCategory,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final items = categoriesState.items;
    final errorMsg = categoriesState.errorMessage?.trim();

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Kategori Menu')),
      body: SafeArea(
        top: false,
        child: categoriesState.isLoading && items.isEmpty
            ? const KcLoadingState(message: 'Memuat kategori...')
            : errorMsg != null && errorMsg.isNotEmpty && items.isEmpty
            ? KcEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Gagal memuat kategori',
                description: errorMsg,
                actionLabel: onRetry != null ? 'Coba Lagi' : null,
                onAction: onRetry,
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (errorMsg != null && errorMsg.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(KcSpacing.sm),
                        decoration: BoxDecoration(
                          color: colors.errorContainer,
                          borderRadius: BorderRadius.circular(KcRadius.control),
                        ),
                        child: Text(
                          errorMsg,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: KcSpacing.sm),
                    ],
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
                                  onPressed: categoriesState.isMutating
                                      ? null
                                      : () => _openCategorySheet(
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
                        isLoading: categoriesState.isMutating,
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

class _OwnerCategorySheet extends StatefulWidget {
  const _OwnerCategorySheet({
    required this.existing,
    required this.existingItems,
    required this.onCreateCategory,
    required this.onRenameCategory,
    required this.onDeleteCategory,
  });

  final OwnerCategoryDto? existing;
  final List<OwnerCategoryDto> existingItems;
  final Future<bool> Function(String name) onCreateCategory;
  final Future<bool> Function(String categoryId, String name) onRenameCategory;
  final Future<bool> Function(String categoryId) onDeleteCategory;

  @override
  State<_OwnerCategorySheet> createState() => _OwnerCategorySheetState();
}

class _OwnerCategorySheetState extends State<_OwnerCategorySheet> {
  late final TextEditingController _controller;
  String? _inlineError;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.existing?.name ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _inlineError = 'Nama kategori wajib diisi.');
      return;
    }
    final isDuplicate = widget.existingItems.any(
      (c) =>
          c.id != widget.existing?.id &&
          c.name.toLowerCase() == trimmed.toLowerCase(),
    );
    if (isDuplicate) {
      setState(() => _inlineError = 'Nama kategori sudah digunakan.');
      return;
    }
    setState(() {
      _inlineError = null;
      _isSubmitting = true;
    });
    try {
      final ok = widget.existing == null
          ? await widget.onCreateCategory(trimmed)
          : await widget.onRenameCategory(widget.existing!.id, trimmed);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _isSubmitting = false;
          _inlineError = 'Gagal menyimpan kategori. Coba lagi.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _inlineError = 'Gagal menyimpan kategori. Coba lagi.';
      });
    }
  }

  Future<void> _handleDelete() async {
    final existing = widget.existing;
    if (_isSubmitting || existing == null || !existing.canDelete) return;
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Hapus kategori "${existing.name}"?',
      description: 'Kategori kosong ini akan dihapus permanen.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (confirmed != true || !mounted || _isSubmitting) return;
    setState(() {
      _inlineError = null;
      _isSubmitting = true;
    });
    try {
      final ok = await widget.onDeleteCategory(existing.id);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _isSubmitting = false;
          _inlineError = 'Gagal menghapus kategori. Coba lagi.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _inlineError = 'Gagal menghapus kategori. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final existing = widget.existing;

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
              controller: _controller,
              hintText: 'Contoh: Makanan Berat',
              errorText: _inlineError,
              maxLength: 60,
              enabled: !_isSubmitting,
            ),
            if (existing != null) ...[
              const SizedBox(height: KcSpacing.sm),
              if (existing.canDelete)
                OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : _handleDelete,
                  icon: Icon(Icons.delete_outline_rounded, color: colors.error),
                  label: Text(
                    'Hapus Kategori',
                    style: textTheme.labelLarge?.copyWith(color: colors.error),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(KcSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(KcRadius.control),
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
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Batal'),
                  ),
                ),
                const SizedBox(width: KcSpacing.sm),
                Expanded(
                  child: FilledButton(
                    onPressed: _isSubmitting ? null : _submit,
                    child: Text(_isSubmitting ? 'Menyimpan...' : 'Simpan'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

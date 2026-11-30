import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/presentation/widgets/owner_optional_photo_field.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-OWNER-004 — Form Tambah/Edit Menu & Detail Menu Arsip (STATUS: DRAFT).
///
/// Mendukung Arsipkan (menu aktif) dan Pulihkan (`OWNER-005`, menu arsip).
/// Tanpa hapus permanen, tanpa topping/varian, tanpa stok numerik, dan tanpa FAB.
class OwnerMenuFormPage extends StatefulWidget {
  const OwnerMenuFormPage({
    super.key,
    required this.categories,
    required this.onSave,
    this.existingMenu,
    this.onArchive,
    this.onRestore,
    this.isSaving = false,
    this.errorMessage,
    this.onPickPhoto,
    this.photoProvider,
    this.hasPendingPhoto = false,
    this.isPickingPhoto = false,
    this.onDiscardPhoto,
    this.photoError,
  });

  final List<OwnerCategoryDto> categories;
  final OwnerMenuDto? existingMenu;
  final Future<bool> Function({
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    required String description,
  })
  onSave;
  final VoidCallback? onArchive;
  final VoidCallback? onRestore;
  final bool isSaving;
  final String? errorMessage;
  final VoidCallback? onPickPhoto;
  final ImageProvider<Object>? photoProvider;
  final bool hasPendingPhoto;
  final bool isPickingPhoto;
  final VoidCallback? onDiscardPhoto;
  final String? photoError;

  @override
  State<OwnerMenuFormPage> createState() => _OwnerMenuFormPageState();
}

class _OwnerMenuFormPageState extends State<OwnerMenuFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _descriptionController;
  String? _selectedCategoryId;
  late bool _isAvailable;
  bool _saveInFlight = false;

  bool get _isArchived => widget.existingMenu?.isArchived == true;
  bool get _isBusy => widget.isSaving || widget.isPickingPhoto || _saveInFlight;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingMenu;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _priceController = TextEditingController(
      text: existing != null ? '${existing.price}' : '',
    );
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _selectedCategoryId =
        existing?.categoryId ??
        (widget.categories.isNotEmpty ? widget.categories.first.id : null);
    _isAvailable = existing?.isAvailable ?? true;
  }

  @override
  void didUpdateWidget(covariant OwnerMenuFormPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedCategoryId == null && widget.categories.isNotEmpty) {
      _selectedCategoryId = widget.categories.first.id;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isBusy || _isArchived) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final categoryId = _selectedCategoryId;
    if (categoryId == null || categoryId.isEmpty) return;
    setState(() => _saveInFlight = true);
    try {
      if (widget.hasPendingPhoto) {
        final confirmed = await OwnerOptionalPhotoField.confirmSave(
          context,
          subject: 'menu',
          replacesExisting: widget.existingMenu?.hasPhoto == true,
        );
        if (!confirmed || !mounted || widget.isSaving) return;
      }
      final price = int.tryParse(_priceController.text.trim()) ?? 0;
      await widget.onSave(
        name: _nameController.text.trim(),
        categoryId: categoryId,
        price: price,
        isAvailable: _isAvailable,
        description: _descriptionController.text.trim(),
      );
    } finally {
      if (mounted) setState(() => _saveInFlight = false);
    }
  }

  Future<void> _confirmArchive() async {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Arsipkan menu ini?',
      description:
          'Menu yang diarsipkan tidak akan tampil di katalog aktif Customer. '
          'Kamu dapat memulihkannya kembali kapan saja dari tab Arsip.',
      confirmLabel: 'Arsipkan',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (confirmed == true && mounted && !widget.isSaving) {
      widget.onArchive?.call();
    }
  }

  Future<void> _confirmRestore() async {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Pulihkan menu dari arsip?',
      description:
          'Menu akan kembali ke daftar Menu Aktif. Periksa kembali harga dan ketersediaannya setelah dipulihkan.',
      confirmLabel: 'Pulihkan',
      cancelLabel: 'Batal',
    );
    if (confirmed == true && mounted && !widget.isSaving) {
      widget.onRestore?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final existing = widget.existingMenu;

    final title = _isArchived
        ? 'Detail Menu Arsip'
        : existing == null
        ? 'Tambah Menu'
        : 'Edit Menu';

    return PopScope(
      canPop: !_isBusy,
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(title: Text(title), automaticallyImplyLeading: !_isBusy),
        body: SafeArea(
          top: false,
          child: _isArchived && existing != null
              ? _buildArchivedView(
                  menu: existing,
                  colors: colors,
                  textTheme: textTheme,
                )
              : _buildForm(colors: colors, textTheme: textTheme),
        ),
      ),
    );
  }

  Widget _buildArchivedView({
    required OwnerMenuDto menu,
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (menu.hasPhoto) ...[
            OwnerOptionalPhotoField(
              subject: 'menu',
              fallbackIcon: Icons.restaurant_menu_outlined,
              photo: widget.photoProvider,
            ),
            const SizedBox(height: KcSpacing.md),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(KcSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const KcStatusText(
                    label: 'Diarsipkan',
                    tone: KcStatusTone.neutral,
                  ),
                  const SizedBox(height: KcSpacing.sm),
                  Text(menu.name, style: textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    '${menu.categoryName} · ${KcFormatters.idr(menu.price)}',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (menu.description.isNotEmpty) ...[
                    const SizedBox(height: KcSpacing.sm),
                    Text(menu.description, style: textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: KcSpacing.lg),
          KcPrimaryButton(
            label: 'Pulihkan Menu',
            loadingLabel: 'Memulihkan...',
            isLoading: widget.isSaving,
            onPressed: widget.onRestore != null ? _confirmRestore : null,
          ),
        ],
      ),
    );
  }

  Widget _buildForm({
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.onPickPhoto != null || widget.photoProvider != null) ...[
              OwnerOptionalPhotoField(
                subject: 'menu',
                fallbackIcon: Icons.restaurant_menu_outlined,
                photo: widget.photoProvider,
                onPick: widget.onPickPhoto,
                onDiscard: widget.onDiscardPhoto,
                hasPendingPhoto: widget.hasPendingPhoto,
                isPicking: widget.isPickingPhoto,
                isSaving: widget.isSaving || _saveInFlight,
                errorMessage: widget.photoError,
              ),
              const SizedBox(height: KcSpacing.md),
            ],
            KcFormField(
              label: 'Nama Menu *',
              controller: _nameController,
              hintText: 'Contoh: Nasi Goreng Ayam',
              maxLength: 120,
              enabled: !_isBusy,
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Nama Menu wajib diisi.' : null,
            ),
            const SizedBox(height: KcSpacing.md),
            Text(
              'Kategori *',
              style: textTheme.labelLarge?.copyWith(color: colors.onSurface),
            ),
            const SizedBox(height: KcSpacing.xs),
            DropdownButtonFormField<String>(
              initialValue:
                  widget.categories.any((c) => c.id == _selectedCategoryId)
                  ? _selectedCategoryId
                  : null,
              items: [
                for (final c in widget.categories)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: _isBusy || widget.categories.isEmpty
                  ? null
                  : (value) => setState(() => _selectedCategoryId = value),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Kategori wajib dipilih.' : null,
            ),
            const SizedBox(height: KcSpacing.md),
            KcFormField(
              label: 'Harga (Rp) *',
              controller: _priceController,
              hintText: 'Contoh: 15000',
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              enabled: !_isBusy,
              validator: (v) {
                final price = int.tryParse((v ?? '').trim());
                if (price == null || price < 1) {
                  return 'Harga wajib berupa bilangan bulat lebih dari 0.';
                }
                return null;
              },
            ),
            const SizedBox(height: KcSpacing.md),
            KcFormField(
              label: 'Deskripsi (opsional)',
              controller: _descriptionController,
              hintText: 'Keterangan singkat menu',
              maxLines: 3,
              minLines: 2,
              maxLength: 2000,
              enabled: !_isBusy,
            ),
            const SizedBox(height: KcSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Menu Tersedia'),
              subtitle: Text(_isAvailable ? 'Tersedia untuk dipesan' : 'Habis'),
              value: _isAvailable,
              onChanged: _isBusy
                  ? null
                  : (v) => setState(() => _isAvailable = v),
            ),
            if (widget.errorMessage != null &&
                widget.errorMessage!.trim().isNotEmpty) ...[
              const SizedBox(height: KcSpacing.md),
              Container(
                padding: const EdgeInsets.all(KcSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: BorderRadius.circular(KcRadius.control),
                ),
                child: Text(
                  widget.errorMessage!.trim(),
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
              ),
            ],
            const SizedBox(height: KcSpacing.lg),
            KcPrimaryButton(
              label: 'Simpan',
              loadingLabel: 'Menyimpan...',
              isLoading: widget.isSaving,
              onPressed: _isBusy ? null : _handleSave,
            ),
            if (widget.existingMenu != null && widget.onArchive != null) ...[
              const SizedBox(height: KcSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                child: OutlinedButton(
                  onPressed: _isBusy ? null : _confirmArchive,
                  child: const Text('Arsipkan Menu'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

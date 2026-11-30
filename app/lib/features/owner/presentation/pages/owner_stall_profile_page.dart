import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/presentation/widgets/owner_optional_photo_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-OWNER-002 — Pembuatan & Pengelolaan Profil Kantin (STATUS: DRAFT).
///
/// 3 field wajib: Nama Kantin, Kampus/Universitas (`OWNER-001`), Lokasi fisik detail;
/// deskripsi & foto opsional; jadwal mingguan informatif (collapsible); estimasi
/// persiapan umum; penerbitan kantin tanpa Unpublish (`OWNER-002B`) dengan status awal Tutup.
class OwnerStallProfilePage extends StatefulWidget {
  const OwnerStallProfilePage({
    super.key,
    required this.stall,
    required this.schedules,
    required this.publishEligibility,
    required this.onSaveStall,
    required this.onPublishStall,
    required this.onToggleOpen,
    this.onSaveSchedules,
    this.onPickPhoto,
    this.onOpenMenus,
    this.isSaving = false,
    this.errorMessage,
    this.photoProvider,
    this.hasPendingPhoto = false,
    this.isPickingPhoto = false,
    this.onDiscardPhoto,
    this.photoError,
  });

  final OwnerStallDto? stall;
  final List<StallScheduleDto> schedules;
  final OwnerPublishEligibilityDto publishEligibility;
  final Future<bool> Function({
    required String name,
    required String campus,
    required String block,
    required String description,
    required int waitMinutes,
    required bool isNew,
  })
  onSaveStall;
  final VoidCallback onPublishStall;
  final ValueChanged<bool> onToggleOpen;
  final ValueChanged<List<StallScheduleDto>>? onSaveSchedules;
  final VoidCallback? onPickPhoto;
  final VoidCallback? onOpenMenus;
  final bool isSaving;
  final String? errorMessage;
  final ImageProvider<Object>? photoProvider;
  final bool hasPendingPhoto;
  final bool isPickingPhoto;
  final VoidCallback? onDiscardPhoto;
  final String? photoError;

  @override
  State<OwnerStallProfilePage> createState() => _OwnerStallProfilePageState();
}

class _OwnerStallProfilePageState extends State<OwnerStallProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _campusController;
  late final TextEditingController _blockController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _waitMinutesController;
  late List<StallScheduleDto> _editableSchedules;
  bool _isConfirmingPublish = false;
  bool _saveInFlight = false;

  bool get _isNew => widget.stall == null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.stall?.name ?? '');
    _campusController = TextEditingController(text: widget.stall?.campus ?? '');
    _blockController = TextEditingController(text: widget.stall?.block ?? '');
    _descriptionController = TextEditingController(
      text: widget.stall?.description ?? '',
    );
    _waitMinutesController = TextEditingController(
      text: '${widget.stall?.waitMinutes ?? 10}',
    );
    _editableSchedules = _normalizeSchedules(widget.schedules);
  }

  @override
  void didUpdateWidget(covariant OwnerStallProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Hidrasi form ketika profil kantin baru selesai dimuat di dalam IndexedStack
    // tanpa menimpa ketikan user ketika terjadi error simpan jaringan.
    if (oldWidget.stall?.id != widget.stall?.id && widget.stall != null) {
      final stall = widget.stall!;
      _nameController.text = stall.name;
      _campusController.text = stall.campus;
      _blockController.text = stall.block;
      _descriptionController.text = stall.description;
      _waitMinutesController.text = '${stall.waitMinutes}';
      _editableSchedules = _normalizeSchedules(widget.schedules);
    } else if (oldWidget.schedules.isEmpty && widget.schedules.isNotEmpty) {
      _editableSchedules = _normalizeSchedules(widget.schedules);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _campusController.dispose();
    _blockController.dispose();
    _descriptionController.dispose();
    _waitMinutesController.dispose();
    super.dispose();
  }

  List<StallScheduleDto> _normalizeSchedules(List<StallScheduleDto> existing) {
    final byDay = {for (final s in existing) s.dayOfWeek: s};
    return [
      for (var day = 1; day <= 7; day++)
        byDay[day] ??
            StallScheduleDto(
              dayOfWeek: day,
              isOpenDay: day <= 5,
              openTime: day <= 5 ? '08:00' : null,
              closeTime: day <= 5 ? '16:00' : null,
            ),
    ];
  }

  Future<void> _handleSave() async {
    if (_saveInFlight || widget.isSaving || widget.isPickingPhoto) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    _saveInFlight = true;
    try {
      if (widget.hasPendingPhoto) {
        final confirmed = await OwnerOptionalPhotoField.confirmSave(
          context,
          subject: 'kantin',
          replacesExisting: widget.stall?.hasPhoto == true,
        );
        if (!confirmed || !mounted || widget.isSaving) return;
      }
      final wait = int.tryParse(_waitMinutesController.text.trim()) ?? 0;
      await widget.onSaveStall(
        name: _nameController.text.trim(),
        campus: _campusController.text.trim(),
        block: _blockController.text.trim(),
        description: _descriptionController.text.trim(),
        waitMinutes: wait,
        isNew: _isNew,
      );
    } finally {
      _saveInFlight = false;
    }
  }

  Future<void> _confirmPublish() async {
    if (widget.isSaving || _isConfirmingPublish) return;
    _isConfirmingPublish = true;
    try {
      final confirmed = await KcConfirmSheet.show(
        context,
        title: 'Terbitkan kantin sekarang?',
        description:
            'Kantin yang sudah diterbitkan tidak dapat dibatalkan publikasinya (tanpa Unpublish). '
            'Status awal setelah diterbitkan adalah Tutup hingga kamu membukanya secara manual.',
        confirmLabel: 'Terbitkan Kantin',
        cancelLabel: 'Batal',
      );
      if (confirmed == true && mounted && !widget.isSaving) {
        widget.onPublishStall();
      }
    } finally {
      _isConfirmingPublish = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final stall = widget.stall;
    final eligibility = widget.publishEligibility;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: Text(_isNew ? 'Buat Kantin' : 'Informasi Kantin')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OwnerOptionalPhotoField(
                  subject: 'kantin',
                  fallbackIcon: Icons.storefront_outlined,
                  photo: widget.photoProvider,
                  onPick: widget.onPickPhoto,
                  onDiscard: widget.onDiscardPhoto,
                  hasPendingPhoto: widget.hasPendingPhoto,
                  isPicking: widget.isPickingPhoto,
                  isSaving: widget.isSaving,
                  errorMessage: widget.photoError,
                ),
                const SizedBox(height: KcSpacing.lg),

                // 3 Field Wajib (OWNER-001)
                KcFormField(
                  label: 'Nama Kantin *',
                  controller: _nameController,
                  hintText: 'Contoh: Kantin Bu Sari',
                  maxLength: 120,
                  enabled: !widget.isSaving,
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Nama Kantin wajib diisi.'
                      : null,
                ),
                const SizedBox(height: KcSpacing.md),
                KcFormField(
                  label: 'Kampus/Universitas *',
                  controller: _campusController,
                  hintText: 'Contoh: Universitas Contoh',
                  maxLength: 120,
                  enabled: !widget.isSaving,
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Kampus/Universitas wajib diisi.'
                      : null,
                ),
                const SizedBox(height: KcSpacing.md),
                KcFormField(
                  label: 'Lokasi fisik detail *',
                  controller: _blockController,
                  hintText: 'Contoh: Kantin Barat Blok A No. 3',
                  maxLength: 60,
                  enabled: !widget.isSaving,
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Lokasi fisik detail wajib diisi.'
                      : null,
                ),
                const SizedBox(height: KcSpacing.md),
                KcFormField(
                  label: 'Deskripsi (opsional)',
                  controller: _descriptionController,
                  hintText: 'Ceritakan singkat menu andalan kantinmu',
                  maxLines: 3,
                  minLines: 2,
                  maxLength: 2000,
                  enabled: !widget.isSaving,
                ),
                const SizedBox(height: KcSpacing.md),
                KcFormField(
                  label: 'Estimasi Persiapan Umum (menit)',
                  controller: _waitMinutesController,
                  hintText: 'Contoh: 10',
                  helperText:
                      'Bersifat informatif untuk pesanan baru, bukan timer otomatis.',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  enabled: !widget.isSaving,
                  validator: (v) {
                    final parsed = int.tryParse((v ?? '').trim());
                    if (parsed == null || parsed < 0 || parsed > 240) {
                      return 'Masukkan angka 0 sampai 240 menit.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: KcSpacing.md),

                // Jadwal mingguan informatif (collapsible)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    title: const Text('Jam Operasional (Informatif)'),
                    subtitle: const Text(
                      'Tidak mengubah status Buka/Tutup secara otomatis.',
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      KcSpacing.md,
                      0,
                      KcSpacing.md,
                      KcSpacing.md,
                    ),
                    children: [
                      for (var i = 0; i < _editableSchedules.length; i++)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(_editableSchedules[i].dayLabel),
                          subtitle: Text(
                            _editableSchedules[i].isOpenDay
                                ? '${_editableSchedules[i].openTime ?? '08:00'} - ${_editableSchedules[i].closeTime ?? '16:00'}'
                                : 'Tutup',
                          ),
                          value: _editableSchedules[i].isOpenDay,
                          onChanged: widget.isSaving
                              ? null
                              : (open) {
                                  setState(() {
                                    _editableSchedules[i] = StallScheduleDto(
                                      dayOfWeek:
                                          _editableSchedules[i].dayOfWeek,
                                      isOpenDay: open,
                                      openTime: open ? '08:00' : null,
                                      closeTime: open ? '16:00' : null,
                                    );
                                  });
                                },
                        ),
                      if (widget.onSaveSchedules != null && !_isNew)
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            onPressed: widget.isSaving
                                ? null
                                : () => widget.onSaveSchedules!(
                                    _editableSchedules,
                                  ),
                            child: const Text('Simpan Jadwal'),
                          ),
                        ),
                    ],
                  ),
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
                  label: _isNew ? 'Simpan & Buat Kantin' : 'Simpan Perubahan',
                  loadingLabel: 'Menyimpan...',
                  isLoading: widget.isSaving,
                  onPressed: widget.isPickingPhoto ? null : _handleSave,
                ),
                const SizedBox(height: KcSpacing.lg),

                // Status publikasi & kontrol Buka/Tutup (tanpa Unpublish)
                if (stall != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(KcSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Status Publikasi',
                                style: textTheme.titleMedium,
                              ),
                              KcStatusText(
                                label: stall.isListed
                                    ? 'Diterbitkan'
                                    : 'Belum Diterbitkan',
                                tone: stall.isListed
                                    ? KcStatusTone.success
                                    : KcStatusTone.warning,
                              ),
                            ],
                          ),
                          const SizedBox(height: KcSpacing.xs),
                          if (!stall.isListed) ...[
                            Text(
                              eligibility.canPublish
                                  ? 'Profil lengkap dan tersedia ${eligibility.availableMenuCount} menu. Siap diterbitkan (status awal Tutup).'
                                  : 'Prasyarat penerbitan: profil wajib lengkap dan minimal 1 menu Tersedia (saat ini ${eligibility.availableMenuCount} menu Tersedia).',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: KcSpacing.sm),
                            if (!eligibility.canPublish &&
                                widget.onOpenMenus != null) ...[
                              OutlinedButton(
                                onPressed: widget.onOpenMenus,
                                child: const Text('Siapkan Menu'),
                              ),
                              const SizedBox(height: KcSpacing.xs),
                            ],
                            KcPrimaryButton(
                              label: 'Terbitkan Kantin',
                              isLoading: widget.isSaving,
                              onPressed: eligibility.canPublish
                                  ? _confirmPublish
                                  : null,
                            ),
                          ] else ...[
                            Text(
                              'Kantin yang sudah diterbitkan tidak dapat di-unpublish. Atur penerimaan pesanan dengan Buka/Tutup manual.',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: KcSpacing.sm),
                            OutlinedButton(
                              onPressed: widget.isSaving
                                  ? null
                                  : () => widget.onToggleOpen(!stall.isOpen),
                              child: Text(
                                stall.isOpen ? 'Tutup Kantin' : 'Buka Kantin',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

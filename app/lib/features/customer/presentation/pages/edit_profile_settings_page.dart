import 'package:kantin_cerdas/shared/widgets/kc_credential_actions.dart';
import 'package:kantin_cerdas/shared/widgets/kc_logout_guard.dart';
import 'package:kantin_cerdas/shared/widgets/kc_password_reset_action.dart';
import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

enum ProfileSettingsSection { editProfile, settings }

/// UI-CUSTOMER-011 — Edit Profil dan Pengaturan Akun (STATUS: DRAFT).
///
/// Mendukung bagian Edit Profil (nama + ganti foto dengan konfirmasi) dan
/// bagian Pengaturan (tema Terang/Gelap/Sistem + info keamanan metode login).
class EditProfileSettingsPage extends StatefulWidget {
  const EditProfileSettingsPage({
    super.key,
    required this.account,
    required this.themeMode,
    required this.onThemeModeChanged,
    this.initialSection = ProfileSettingsSection.editProfile,
    this.photoProvider,
    this.isGooglePhoto = false,
    this.isSaving = false,
    this.isLoggingOut = false,
    this.hasPendingPhoto = false,
    this.errorMessage,
    this.onChangePhotoPressed,
    this.onSaveName,
    this.onRequestPasswordReset,
    this.onChangeEmail,
    this.onChangePassword,
  });

  final AuthAccountDto account;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final ProfileSettingsSection initialSection;
  final ImageProvider<Object>? photoProvider;
  final bool isGooglePhoto;
  final bool isSaving;
  final bool isLoggingOut;
  final bool hasPendingPhoto;
  final String? errorMessage;
  final VoidCallback? onChangePhotoPressed;
  final ValueChanged<String>? onSaveName;
  final VoidCallback? onRequestPasswordReset;
  final KcChangeCredential? onChangeEmail;
  final KcChangeCredential? onChangePassword;

  @override
  State<EditProfileSettingsPage> createState() =>
      _EditProfileSettingsPageState();
}

class _EditProfileSettingsPageState extends State<EditProfileSettingsPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late ProfileSettingsSection _section;
  bool _isConfirmingPhoto = false;

  String get _initialName =>
      (widget.account.displayName ?? widget.account.suggestedName ?? '').trim();

  bool get _hasNameChanged => _nameController.text.trim() != _initialName;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    _nameController = TextEditingController(text: _initialName)
      ..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _handleChangePhoto() async {
    if (_isConfirmingPhoto || widget.isSaving) return;
    _isConfirmingPhoto = true;
    try {
      final confirmed = await KcConfirmSheet.show(
        context,
        title: widget.isGooglePhoto
            ? 'Ganti foto profil dari Google?'
            : 'Ubah foto profil?',
        description: widget.isGooglePhoto
            ? 'Foto profil dari Google akan diganti dengan foto baru yang kamu pilih.'
            : 'Foto profil baru akan menggantikan foto saat ini setelah disimpan.',
        confirmLabel: 'Pilih Foto',
        cancelLabel: 'Batal',
      );
      if (confirmed == true && mounted && !widget.isSaving) {
        widget.onChangePhotoPressed?.call();
      }
    } finally {
      _isConfirmingPhoto = false;
    }
  }

  void _handleSave() {
    if (widget.isSaving || !(_hasNameChanged || widget.hasPendingPhoto)) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    widget.onSaveName?.call(_nameController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isEdit = _section == ProfileSettingsSection.editProfile;

    return KcLogoutGuard(
      isLoggingOut: widget.isLoggingOut,
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(title: Text(isEdit ? 'Edit Profil' : 'Pengaturan')),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<ProfileSettingsSection>(
                  segments: const [
                    ButtonSegment(
                      value: ProfileSettingsSection.editProfile,
                      label: Text('Edit Profil'),
                    ),
                    ButtonSegment(
                      value: ProfileSettingsSection.settings,
                      label: Text('Pengaturan'),
                    ),
                  ],
                  selected: {_section},
                  onSelectionChanged: (values) =>
                      setState(() => _section = values.first),
                ),
                const SizedBox(height: KcSpacing.lg),
                if (isEdit)
                  _buildEditProfile(colors: colors, textTheme: textTheme)
                else
                  _buildSettings(colors: colors, textTheme: textTheme),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditProfile({
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: CircleAvatar(
              radius: 44,
              backgroundColor: colors.surfaceContainer,
              backgroundImage: widget.photoProvider,
              child: widget.photoProvider == null
                  ? Icon(
                      Icons.person_outline_rounded,
                      size: 40,
                      color: colors.onSurfaceVariant,
                      semanticLabel: 'Avatar profil',
                    )
                  : null,
            ),
          ),
          const SizedBox(height: KcSpacing.sm),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: KcSizes.minimumTouchTarget,
              ),
              child: OutlinedButton.icon(
                onPressed: widget.isSaving ? null : _handleChangePhoto,
                icon: const Icon(Icons.camera_alt_outlined, size: 20),
                label: const Text('Ubah Foto'),
              ),
            ),
          ),
          const SizedBox(height: KcSpacing.lg),
          KcFormField(
            label: 'Nama lengkap',
            controller: _nameController,
            hintText: 'Nama lengkap kamu',
            enabled: !widget.isSaving,
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Nama lengkap wajib diisi.' : null,
          ),
          const SizedBox(height: KcSpacing.md),
          KcFormField(
            label: 'Email',
            initialValue: widget.account.email,
            enabled: false,
            readOnly: true,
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
            label: 'Simpan Perubahan',
            loadingLabel: 'Menyimpan...',
            isLoading: widget.isSaving,
            onPressed: (_hasNameChanged || widget.hasPendingPhoto)
                ? _handleSave
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildSettings({
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tema Aplikasi',
          style: textTheme.titleMedium?.copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: KcSpacing.xs),
        Card(
          clipBehavior: Clip.antiAlias,
          child: RadioGroup<ThemeMode>(
            groupValue: widget.themeMode,
            onChanged: (value) {
              if (value != null) widget.onThemeModeChanged(value);
            },
            child: const Column(
              children: [
                RadioListTile<ThemeMode>(
                  value: ThemeMode.system,
                  title: Text('Ikuti sistem'),
                ),
                Divider(),
                RadioListTile<ThemeMode>(
                  value: ThemeMode.light,
                  title: Text('Mode Terang'),
                ),
                Divider(),
                RadioListTile<ThemeMode>(
                  value: ThemeMode.dark,
                  title: Text('Mode Gelap'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: KcSpacing.lg),
        Text(
          'Keamanan Akun',
          style: textTheme.titleMedium?.copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: KcSpacing.xs),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(KcSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.account.canManageCredentials) ...[
                  Text(
                    'Akun ini menggunakan email dan password.',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: KcSpacing.sm),
                  KcCredentialActions(
                    onChangeEmail: widget.onChangeEmail,
                    onChangePassword: widget.onChangePassword,
                    isDisabled: widget.isLoggingOut,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: KcSizes.minimumTouchTarget,
                    ),
                    child: KcPasswordResetAction(
                      isLoggingOut: widget.isLoggingOut,
                      onConfirmed: widget.onRequestPasswordReset,
                    ),
                  ),
                ] else
                  Text(
                    'Akun ini terhubung dengan Google. Pengelolaan password dilakukan langsung melalui akun Google kamu.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

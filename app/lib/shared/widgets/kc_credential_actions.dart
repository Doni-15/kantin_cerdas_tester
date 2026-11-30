import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

typedef KcChangeCredential =
    Future<String?> Function(String currentPassword, String newValue);

/// Credential forms shared by signed-in account settings. The caller returns a
/// user-safe error, or null after the server accepts the change.
class KcCredentialActions extends StatefulWidget {
  const KcCredentialActions({
    super.key,
    this.onChangeEmail,
    this.onChangePassword,
    this.isDisabled = false,
  });

  final KcChangeCredential? onChangeEmail;
  final KcChangeCredential? onChangePassword;
  final bool isDisabled;

  @override
  State<KcCredentialActions> createState() => _KcCredentialActionsState();
}

class _KcCredentialActionsState extends State<KcCredentialActions> {
  bool _sheetOpen = false;

  Future<void> _openEditor({required bool changeEmail}) async {
    if (widget.isDisabled || _sheetOpen) return;
    final change = changeEmail ? widget.onChangeEmail : widget.onChangePassword;
    if (change == null) return;

    _sheetOpen = true;
    try {
      final changed = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        useSafeArea: true,
        builder: (_) =>
            _CredentialEditor(changeEmail: changeEmail, onSubmit: change),
      );
      if (!mounted || changed != true) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              changeEmail
                  ? 'Permintaan diterima. Periksa email lama dan email baru untuk petunjuk konfirmasi.'
                  : 'Password telah diubah.',
            ),
          ),
        );
    } finally {
      _sheetOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onChangeEmail != null)
          _buildAction('Ubah Email Login', changeEmail: true),
        if (widget.onChangePassword != null)
          _buildAction('Ubah Password', changeEmail: false),
      ],
    );
  }

  Widget _buildAction(String label, {required bool changeEmail}) => Padding(
    padding: const EdgeInsets.only(bottom: KcSpacing.xs),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: KcSizes.minimumTouchTarget),
      child: OutlinedButton(
        onPressed: widget.isDisabled
            ? null
            : () => _openEditor(changeEmail: changeEmail),
        child: Text(label),
      ),
    ),
  );
}

class _CredentialEditor extends StatefulWidget {
  const _CredentialEditor({required this.changeEmail, required this.onSubmit});

  final bool changeEmail;
  final KcChangeCredential onSubmit;

  @override
  State<_CredentialEditor> createState() => _CredentialEditorState();
}

class _CredentialEditorState extends State<_CredentialEditor> {
  final _formKey = GlobalKey<FormState>();
  final _currentPassword = TextEditingController();
  final _newValue = TextEditingController();
  final _repeatPassword = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _currentPassword.dispose();
    _newValue.dispose();
    _repeatPassword.dispose();
    super.dispose();
  }

  String? _validateNewValue(String? value) {
    final entered = value ?? '';
    if (!widget.changeEmail) {
      if (entered.isEmpty) return 'Password baru wajib diisi.';
      if (entered.runes.length < 15) {
        return 'Gunakan password minimal 15 karakter.';
      }
      if (utf8.encode(entered).length > 72) {
        return 'Password melebihi panjang yang didukung.';
      }
      return null;
    }
    final email = entered.trim();
    if (email.isEmpty) return 'Email baru wajib diisi.';
    if (utf8.encode(email).length > 254 ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Masukkan alamat email yang valid.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_isSubmitting || !(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    String? error;
    try {
      error = await widget.onSubmit(
        _currentPassword.text,
        widget.changeEmail ? _newValue.text.trim() : _newValue.text,
      );
    } catch (_) {
      error = 'Perubahan belum dapat dikonfirmasi. Coba lagi.';
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _isSubmitting = false;
      _errorMessage = error;
    });
  }

  void _cancel() {
    if (!_isSubmitting) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final changeEmail = widget.changeEmail;

    return PopScope(
      canPop: !_isSubmitting,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            KcSpacing.lg,
            KcSpacing.lg,
            KcSpacing.lg,
            KcSpacing.lg + bottomInset,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  changeEmail ? 'Ubah Email Login' : 'Ubah Password',
                  style: theme.textTheme.titleLarge,
                ),
                if (changeEmail) ...[
                  const SizedBox(height: KcSpacing.xs),
                  const Text(
                    'Perubahan mengikuti petunjuk konfirmasi yang dikirim lewat email.',
                  ),
                ],
                const SizedBox(height: KcSpacing.md),
                KcFormField(
                  label: 'Password saat ini',
                  obscureText: true,
                  enabled: !_isSubmitting,
                  controller: _currentPassword,
                  textInputAction: TextInputAction.next,
                  validator: (value) => (value ?? '').isEmpty
                      ? 'Password saat ini wajib diisi.'
                      : null,
                ),
                const SizedBox(height: KcSpacing.sm),
                KcFormField(
                  label: changeEmail ? 'Email baru' : 'Password baru',
                  obscureText: !changeEmail,
                  enabled: !_isSubmitting,
                  controller: _newValue,
                  keyboardType: changeEmail
                      ? TextInputType.emailAddress
                      : TextInputType.visiblePassword,
                  textInputAction: changeEmail
                      ? TextInputAction.done
                      : TextInputAction.next,
                  validator: _validateNewValue,
                  onFieldSubmitted: changeEmail ? (_) => _submit() : null,
                ),
                if (!changeEmail) ...[
                  const SizedBox(height: KcSpacing.sm),
                  KcFormField(
                    label: 'Konfirmasi password baru',
                    obscureText: true,
                    enabled: !_isSubmitting,
                    controller: _repeatPassword,
                    textInputAction: TextInputAction.done,
                    validator: (value) => value != _newValue.text
                        ? 'Konfirmasi password tidak cocok.'
                        : null,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                ],
                if (_errorMessage case final message?) ...[
                  const SizedBox(height: KcSpacing.sm),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: KcSpacing.md),
                KcPrimaryButton(
                  label: changeEmail ? 'Kirim Permintaan' : 'Simpan Password',
                  isLoading: _isSubmitting,
                  loadingLabel: 'Memproses...',
                  onPressed: _submit,
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: KcSizes.minimumTouchTarget,
                  ),
                  child: TextButton(
                    onPressed: _isSubmitting ? null : _cancel,
                    child: const Text('Batal'),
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

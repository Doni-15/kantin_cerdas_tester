import 'package:flutter/material.dart';

import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

import 'package:kantin_cerdas/features/auth/application/auth_state.dart';

export 'package:kantin_cerdas/features/auth/application/auth_state.dart'
    show ResetPasswordViewState;

/// UI-AUTH-004C — Buat Password Baru (STATUS: DRAFT).
///
/// Form reset hanya ditampilkan ketika [viewState] bernilai
/// [ResetPasswordViewState.valid] setelah verifikasi tautan oleh backend.
class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({
    super.key,
    required this.viewState,
    this.onBackPressed,
    this.onSubmit,
    this.onRetryCheck,
    this.onRequestNewLinkPressed,
    this.onBackToLoginPressed,
    this.isLoading = false,
    this.errorMessage,
    this.passwordErrorText,
    this.confirmPasswordErrorText,
  });

  static const double maxContentWidth = 420;

  final ResetPasswordViewState viewState;
  final VoidCallback? onBackPressed;
  final ValueChanged<String>? onSubmit;
  final VoidCallback? onRetryCheck;
  final VoidCallback? onRequestNewLinkPressed;
  final VoidCallback? onBackToLoginPressed;
  final bool isLoading;
  final String? errorMessage;
  final String? passwordErrorText;
  final String? confirmPasswordErrorText;

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _validateNewPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password baru wajib diisi.';
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Konfirmasi password wajib diisi.';
    }
    if (value != _passwordController.text) {
      return 'Konfirmasi password tidak cocok.';
    }
    return null;
  }

  void _handleSubmit() {
    if (widget.isLoading || widget.viewState != ResetPasswordViewState.valid) {
      return;
    }
    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) {
      return;
    }
    widget.onSubmit?.call(_passwordController.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusColors = KcStatusColors.of(context);
    final textTheme = theme.textTheme;
    final isCompactHeight = MediaQuery.sizeOf(context).height < 640;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.symmetric(
            horizontal: KcSpacing.pageHorizontal,
            vertical: isCompactHeight ? KcSpacing.sm : KcSpacing.md,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: ResetPasswordPage.maxContentWidth,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Tombol kembali dan konteks "Reset password"
                  Row(
                    children: [
                      IconButton(
                        onPressed: widget.isLoading
                            ? null
                            : widget.onBackPressed,
                        tooltip: 'Kembali',
                        constraints: const BoxConstraints(
                          minWidth: KcSizes.minimumTouchTarget,
                          minHeight: KcSizes.minimumTouchTarget,
                        ),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          semanticLabel: 'Kembali',
                        ),
                      ),
                      const SizedBox(width: KcSpacing.xs),
                      Expanded(
                        child: Text(
                          'Reset password',
                          style: textTheme.labelLarge?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: isCompactHeight ? KcSpacing.md : KcSpacing.lg,
                  ),
                  switch (widget.viewState) {
                    ResetPasswordViewState.checking => const KcLoadingState(
                      message: 'Memeriksa tautan...',
                    ),
                    ResetPasswordViewState.checkFailed => KcEmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Tautan belum dapat diperiksa',
                      description: widget.errorMessage,
                      actionLabel: widget.onRetryCheck == null
                          ? null
                          : 'Coba lagi',
                      onAction: widget.onRetryCheck,
                    ),
                    ResetPasswordViewState.valid => _buildValidForm(
                      colors: colors,
                      textTheme: textTheme,
                      isCompactHeight: isCompactHeight,
                    ),
                    ResetPasswordViewState.invalidLink => _buildInvalidLink(
                      colors: colors,
                      textTheme: textTheme,
                    ),
                    ResetPasswordViewState.success => _buildSuccess(
                      colors: colors,
                      statusColors: statusColors,
                      textTheme: textTheme,
                    ),
                  },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildValidForm({
    required ColorScheme colors,
    required TextTheme textTheme,
    required bool isCompactHeight,
  }) {
    final hasError =
        widget.errorMessage != null && widget.errorMessage!.trim().isNotEmpty;

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 2. Heading tengah "Buat password baru"
          Text(
            'Buat password baru',
            textAlign: TextAlign.center,
            style: textTheme.headlineLarge?.copyWith(color: colors.onSurface),
          ),
          const SizedBox(height: KcSpacing.xs),

          // 3. Subtitle tengah
          Text(
            'Gunakan password baru untuk mengamankan akunmu.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          SizedBox(height: isCompactHeight ? KcSpacing.md : KcSpacing.lg),

          // 4. Field "Password baru"
          KcFormField(
            label: 'Password baru',
            controller: _passwordController,
            hintText: 'Masukkan password baru',
            errorText: widget.passwordErrorText,
            obscureText: true,
            enabled: !widget.isLoading,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            validator: _validateNewPassword,
          ),
          const SizedBox(height: KcSpacing.md),

          // 5. Field "Konfirmasi password"
          KcFormField(
            label: 'Konfirmasi password',
            controller: _confirmController,
            hintText: 'Ulangi password baru',
            errorText: widget.confirmPasswordErrorText,
            obscureText: true,
            enabled: !widget.isLoading,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            validator: _validateConfirmPassword,
            onFieldSubmitted: (_) => _handleSubmit(),
          ),

          if (hasError) ...[
            const SizedBox(height: KcSpacing.md),
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(KcSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: BorderRadius.circular(KcRadius.control),
                  border: Border.all(color: colors.error),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 20,
                      color: colors.onErrorContainer,
                      semanticLabel: 'Kesalahan',
                    ),
                    const SizedBox(width: KcSpacing.xs),
                    Expanded(
                      child: Text(
                        widget.errorMessage!.trim(),
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: KcSpacing.lg),

          // 6. Primary full-width "Simpan password baru"
          KcPrimaryButton(
            label: 'Simpan password baru',
            loadingLabel: 'Menyimpan...',
            isLoading: widget.isLoading,
            onPressed: widget.isLoading ? null : _handleSubmit,
          ),
        ],
      ),
    );
  }

  Widget _buildInvalidLink({
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    final message =
        widget.errorMessage != null && widget.errorMessage!.trim().isNotEmpty
        ? widget.errorMessage!.trim()
        : 'Tautan reset password tidak valid, sudah digunakan, atau telah kedaluwarsa.';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(KcSpacing.md),
            decoration: BoxDecoration(
              color: colors.errorContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.link_off_rounded,
              size: 32,
              color: colors.onErrorContainer,
              semanticLabel: 'Tautan tidak valid',
            ),
          ),
        ),
        const SizedBox(height: KcSpacing.lg),
        Text(
          'Tautan reset tidak valid',
          textAlign: TextAlign.center,
          style: textTheme.headlineLarge?.copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: KcSpacing.xs),
        Text(
          message,
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: KcSpacing.lg),
        KcPrimaryButton(
          label: 'Minta tautan baru',
          onPressed: widget.onRequestNewLinkPressed,
        ),
        const SizedBox(height: KcSpacing.sm),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: KcSizes.minimumTouchTarget,
              minHeight: KcSizes.minimumTouchTarget,
            ),
            child: TextButton(
              onPressed: widget.onBackToLoginPressed,
              child: const Text('Kembali ke Masuk'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSuccess({
    required ColorScheme colors,
    required KcStatusColors statusColors,
    required TextTheme textTheme,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(KcSpacing.md),
            decoration: BoxDecoration(
              color: statusColors.successContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.check_circle_outline_rounded,
              size: 32,
              color: statusColors.success,
              semanticLabel: 'Berhasil',
            ),
          ),
        ),
        const SizedBox(height: KcSpacing.lg),
        Text(
          'Password berhasil diperbarui',
          textAlign: TextAlign.center,
          style: textTheme.headlineLarge?.copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: KcSpacing.xs),
        Text(
          'Silakan masuk kembali menggunakan password barumu.',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: KcSpacing.lg),
        KcPrimaryButton(label: 'Masuk', onPressed: widget.onBackToLoginPressed),
      ],
    );
  }
}

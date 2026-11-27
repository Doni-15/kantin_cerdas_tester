import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/auth/presentation/widgets/auth_step_header.dart';
import 'package:kantin_cerdas/features/auth/presentation/widgets/google_sign_in_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-AUTH-002A — Pendaftaran Langkah 1: Identitas (STATUS: DRAFT).
///
/// Layar murni UI tanpa panggilan backend/HTTP/Supabase.
/// Seluruh aksi dan state eksternal diekspos melalui constructor.
class RegisterStep1Page extends StatefulWidget {
  const RegisterStep1Page({
    super.key,
    this.onBackPressed,
    this.onContinue,
    this.onGooglePressed,
    this.onLoginPressed,
    this.isLoading = false,
    this.isGoogleLoading = false,
    this.errorMessage,
    this.fullNameErrorText,
    this.emailErrorText,
    this.passwordErrorText,
    this.initialFullName,
    this.initialEmail,
    this.fullNameController,
    this.emailController,
    this.passwordController,
  });

  static const double maxContentWidth = 420;

  final VoidCallback? onBackPressed;
  final void Function(String fullName, String email, String password)?
  onContinue;
  final VoidCallback? onGooglePressed;
  final VoidCallback? onLoginPressed;
  final bool isLoading;
  final bool isGoogleLoading;
  final String? errorMessage;
  final String? fullNameErrorText;
  final String? emailErrorText;
  final String? passwordErrorText;
  final String? initialFullName;
  final String? initialEmail;
  final TextEditingController? fullNameController;
  final TextEditingController? emailController;
  final TextEditingController? passwordController;

  @override
  State<RegisterStep1Page> createState() => _RegisterStep1PageState();
}

class _RegisterStep1PageState extends State<RegisterStep1Page> {
  final _formKey = GlobalKey<FormState>();
  TextEditingController? _internalFullNameController;
  TextEditingController? _internalEmailController;
  TextEditingController? _internalPasswordController;

  TextEditingController get _fullNameController =>
      widget.fullNameController ?? _internalFullNameController!;

  TextEditingController get _emailController =>
      widget.emailController ?? _internalEmailController!;

  TextEditingController get _passwordController =>
      widget.passwordController ?? _internalPasswordController!;

  bool get _isBusy => widget.isLoading || widget.isGoogleLoading;

  @override
  void initState() {
    super.initState();
    if (widget.fullNameController == null) {
      _internalFullNameController = TextEditingController(
        text: widget.initialFullName ?? '',
      );
    }
    if (widget.emailController == null) {
      _internalEmailController = TextEditingController(
        text: widget.initialEmail ?? '',
      );
    }
    if (widget.passwordController == null) {
      _internalPasswordController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _internalFullNameController?.dispose();
    _internalEmailController?.dispose();
    _internalPasswordController?.dispose();
    super.dispose();
  }

  String? _validateFullName(String? value) {
    if ((value ?? '').trim().isEmpty) {
      return 'Nama lengkap wajib diisi.';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Email wajib diisi.';
    }
    final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailPattern.hasMatch(trimmed)) {
      return 'Masukkan alamat email yang valid.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password wajib diisi.';
    }
    return null;
  }

  void _handleContinue() {
    if (_isBusy) return;
    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) {
      return;
    }
    widget.onContinue?.call(
      _fullNameController.text.trim(),
      _emailController.text.trim(),
      _passwordController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isCompactHeight = MediaQuery.sizeOf(context).height < 640;

    final hasGeneralError =
        widget.errorMessage != null && widget.errorMessage!.trim().isNotEmpty;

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
                maxWidth: RegisterStep1Page.maxContentWidth,
              ),
              child: AutofillGroup(
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1 & 2. Panah Kembali + "Langkah 1 dari 2" + Progres 2 segmen
                      AuthStepHeader(
                        currentStep: 1,
                        onBackPressed: _isBusy ? null : widget.onBackPressed,
                      ),
                      SizedBox(
                        height: isCompactHeight ? KcSpacing.md : KcSpacing.lg,
                      ),

                      // 3. Heading "Buat akun"
                      Text(
                        'Buat akun',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineLarge?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: KcSpacing.xs),

                      // 4. Subtitle "Isi informasi dasar untuk memulai."
                      Text(
                        'Isi informasi dasar untuk memulai.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      SizedBox(
                        height: isCompactHeight ? KcSpacing.md : KcSpacing.lg,
                      ),

                      // 5. Field "Nama lengkap"
                      KcFormField(
                        label: 'Nama lengkap',
                        controller: _fullNameController,
                        hintText: 'Nama lengkap kamu',
                        errorText: widget.fullNameErrorText,
                        enabled: !_isBusy,
                        keyboardType: TextInputType.name,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        validator: _validateFullName,
                      ),
                      const SizedBox(height: KcSpacing.md),

                      // 6. Field "Email"
                      KcFormField(
                        label: 'Email',
                        controller: _emailController,
                        hintText: 'nama@email.com',
                        errorText: widget.emailErrorText,
                        enabled: !_isBusy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        validator: _validateEmail,
                      ),
                      const SizedBox(height: KcSpacing.md),

                      // 7. Field "Password"
                      KcFormField(
                        label: 'Password',
                        controller: _passwordController,
                        hintText: 'Buat password',
                        errorText: widget.passwordErrorText,
                        obscureText: true,
                        enabled: !_isBusy,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.newPassword],
                        validator: _validatePassword,
                        onFieldSubmitted: (_) => _handleContinue(),
                      ),

                      if (hasGeneralError) ...[
                        const SizedBox(height: KcSpacing.md),
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(KcSpacing.sm),
                            decoration: BoxDecoration(
                              color: colors.errorContainer,
                              borderRadius: BorderRadius.circular(
                                KcRadius.control,
                              ),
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

                      // 8. Primary CTA "Lanjutkan"
                      KcPrimaryButton(
                        label: 'Lanjutkan',
                        loadingLabel: 'Memproses...',
                        isLoading: widget.isLoading,
                        onPressed: _isBusy ? null : _handleContinue,
                      ),
                      const SizedBox(height: KcSpacing.md),

                      // 9. Divider "atau"
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: KcSpacing.sm,
                            ),
                            child: Text(
                              'atau',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: KcSpacing.md),

                      // 10. Reuse GoogleSignInButton ("Lanjutkan dengan Google")
                      GoogleSignInButton(
                        isLoading: widget.isGoogleLoading,
                        onPressed: _isBusy ? null : widget.onGooglePressed,
                      ),
                      const SizedBox(height: KcSpacing.lg),

                      // 11. Footer "Sudah punya akun? Masuk"
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Sudah punya akun?',
                            style: textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: KcSizes.minimumTouchTarget,
                              minHeight: KcSizes.minimumTouchTarget,
                            ),
                            child: TextButton(
                              onPressed: _isBusy ? null : widget.onLoginPressed,
                              child: const Text('Masuk'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

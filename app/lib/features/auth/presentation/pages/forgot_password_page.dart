import 'package:flutter/material.dart';

import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-AUTH-004A — Lupa Password / Permintaan Tautan Reset (STATUS: DRAFT).
///
/// Menampilkan pesan konfirmasi netral tanpa membocorkan keberadaan email.
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({
    super.key,
    this.onBackPressed,
    this.onSubmit,
    this.onBackToLoginPressed,
    this.isLoading = false,
    this.isSubmitted = false,
    this.errorMessage,
    this.emailErrorText,
    this.initialEmail,
    this.emailController,
  });

  static const double maxContentWidth = 420;
  static const String neutralSuccessMessage =
      'Jika alamat email terdaftar dan mendukung pemulihan password, '
      'instruksi pemulihan akan dikirim.';

  final VoidCallback? onBackPressed;
  final ValueChanged<String>? onSubmit;
  final VoidCallback? onBackToLoginPressed;
  final bool isLoading;
  final bool isSubmitted;
  final String? errorMessage;
  final String? emailErrorText;
  final String? initialEmail;
  final TextEditingController? emailController;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  TextEditingController? _internalController;

  TextEditingController get _emailController =>
      widget.emailController ?? _internalController!;

  @override
  void initState() {
    super.initState();
    if (widget.emailController == null) {
      _internalController = TextEditingController(
        text: widget.initialEmail ?? '',
      );
    }
  }

  @override
  void dispose() {
    _internalController?.dispose();
    super.dispose();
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

  void _handleSubmit() {
    if (widget.isLoading) return;
    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) {
      return;
    }
    widget.onSubmit?.call(_emailController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusColors = KcStatusColors.of(context);
    final textTheme = theme.textTheme;
    final isCompactHeight = MediaQuery.sizeOf(context).height < 640;

    final hasError =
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
                maxWidth: ForgotPasswordPage.maxContentWidth,
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Tombol kembali + konteks kecil "Pemulihan akun"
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
                            'Pemulihan akun',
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

                    // 2. Heading tengah "Lupa password?"
                    Text(
                      'Lupa password?',
                      textAlign: TextAlign.center,
                      style: textTheme.headlineLarge?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: KcSpacing.xs),

                    // 3. Deskripsi tengah
                    Text(
                      'Masukkan alamat email akunmu. Kami akan mengirim tautan untuk mengatur ulang password.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(
                      height: isCompactHeight ? KcSpacing.md : KcSpacing.lg,
                    ),

                    // 4. Field "Email"
                    KcFormField(
                      label: 'Email',
                      controller: _emailController,
                      hintText: 'nama@email.com',
                      errorText: widget.emailErrorText,
                      enabled: !widget.isLoading,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.email],
                      validator: _validateEmail,
                      onFieldSubmitted: (_) => _handleSubmit(),
                    ),

                    if (widget.isSubmitted) ...[
                      const SizedBox(height: KcSpacing.md),
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          padding: const EdgeInsets.all(KcSpacing.sm),
                          decoration: BoxDecoration(
                            color: statusColors.infoContainer,
                            borderRadius: BorderRadius.circular(
                              KcRadius.control,
                            ),
                          ),
                          child: Text(
                            ForgotPasswordPage.neutralSuccessMessage,
                            style: textTheme.bodyMedium?.copyWith(
                              color: statusColors.info,
                            ),
                          ),
                        ),
                      ),
                    ],

                    if (hasError) ...[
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

                    // 5. Primary full-width "Kirim tautan reset"
                    KcPrimaryButton(
                      label: 'Kirim tautan reset',
                      loadingLabel: 'Mengirim...',
                      isLoading: widget.isLoading,
                      onPressed: widget.isLoading ? null : _handleSubmit,
                    ),
                    const SizedBox(height: KcSpacing.lg),

                    // 6. Footer "Ingat password? Masuk"
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Ingat password?',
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
                            onPressed: widget.isLoading
                                ? null
                                : widget.onBackToLoginPressed,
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
    );
  }
}

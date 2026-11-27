import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/auth/presentation/widgets/google_sign_in_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-AUTH-001 — Halaman Login (STATUS: FINAL · LOCKED).
///
/// Layar murni UI tanpa panggilan backend/HTTP/Supabase.
/// Seluruh aksi dan state eksternal diekspos lewat parameter constructor.
class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    this.onSubmit,
    this.onGooglePressed,
    this.onForgotPasswordPressed,
    this.onRegisterPressed,
    this.isLoading = false,
    this.isGoogleLoading = false,
    this.errorMessage,
    this.emailErrorText,
    this.passwordErrorText,
    this.initialEmail,
    this.emailController,
    this.passwordController,
  });

  static const String appLogoAssetPath = 'assets/images/logos/app_logo.png';
  static const double maxContentWidth = 420;

  final void Function(String email, String password)? onSubmit;
  final VoidCallback? onGooglePressed;
  final VoidCallback? onForgotPasswordPressed;
  final VoidCallback? onRegisterPressed;
  final bool isLoading;
  final bool isGoogleLoading;
  final String? errorMessage;
  final String? emailErrorText;
  final String? passwordErrorText;
  final String? initialEmail;
  final TextEditingController? emailController;
  final TextEditingController? passwordController;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  TextEditingController? _internalEmailController;
  TextEditingController? _internalPasswordController;

  TextEditingController get _emailController =>
      widget.emailController ?? _internalEmailController!;

  TextEditingController get _passwordController =>
      widget.passwordController ?? _internalPasswordController!;

  bool get _isBusy => widget.isLoading || widget.isGoogleLoading;

  @override
  void initState() {
    super.initState();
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
    _internalEmailController?.dispose();
    _internalPasswordController?.dispose();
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

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password wajib diisi.';
    }
    return null;
  }

  void _handleSubmit() {
    if (_isBusy) return;
    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) {
      return;
    }
    widget.onSubmit?.call(
      _emailController.text.trim(),
      _passwordController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final isCompactHeight = viewportHeight < 640;

    final hasGeneralError =
        widget.errorMessage != null && widget.errorMessage!.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.symmetric(
                horizontal: KcSpacing.pageHorizontal,
                vertical: isCompactHeight ? KcSpacing.md : KcSpacing.lg,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      (constraints.maxHeight -
                              (isCompactHeight
                                  ? KcSpacing.md * 2
                                  : KcSpacing.lg * 2))
                          .clamp(0, double.infinity),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: LoginPage.maxContentWidth,
                    ),
                    child: AutofillGroup(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Logo asli Kantin Cerdas (rata tengah)
                            Center(
                              child: Image.asset(
                                LoginPage.appLogoAssetPath,
                                height: isCompactHeight ? 56 : 72,
                                fit: BoxFit.contain,
                                semanticLabel: 'Logo Kantin Cerdas',
                              ),
                            ),
                            SizedBox(
                              height: isCompactHeight
                                  ? KcSpacing.md
                                  : KcSpacing.lg,
                            ),

                            // 2. Heading (rata tengah)
                            Text(
                              'Selamat datang kembali',
                              textAlign: TextAlign.center,
                              style: textTheme.headlineLarge?.copyWith(
                                color: colors.onSurface,
                              ),
                            ),
                            const SizedBox(height: KcSpacing.xs),

                            // 3. Subtitle (rata tengah)
                            Text(
                              'Masuk ke akunmu',
                              textAlign: TextAlign.center,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            SizedBox(
                              height: isCompactHeight
                                  ? KcSpacing.md
                                  : KcSpacing.lg,
                            ),

                            // 4. Field Email (label rata kiri, tanpa ikon dekoratif)
                            KcFormField(
                              label: 'Email',
                              controller: _emailController,
                              hintText: 'nama@email.com',
                              errorText: widget.emailErrorText,
                              enabled: !_isBusy,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [
                                AutofillHints.email,
                                AutofillHints.username,
                              ],
                              validator: _validateEmail,
                            ),
                            const SizedBox(height: KcSpacing.md),

                            // 5. Field Password (label rata kiri, eye toggle kanan)
                            KcFormField(
                              label: 'Password',
                              controller: _passwordController,
                              hintText: 'Masukkan password',
                              errorText: widget.passwordErrorText,
                              obscureText: true,
                              enabled: !_isBusy,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              validator: _validatePassword,
                              onFieldSubmitted: (_) => _handleSubmit(),
                            ),

                            // 6. Link "Lupa password?" rata KANAN sebelum Masuk
                            Align(
                              alignment: Alignment.centerRight,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: KcSizes.minimumTouchTarget,
                                  minHeight: KcSizes.minimumTouchTarget,
                                ),
                                child: TextButton(
                                  onPressed: _isBusy
                                      ? null
                                      : widget.onForgotPasswordPressed,
                                  child: const Text('Lupa password?'),
                                ),
                              ),
                            ),

                            // Area error umum inline (sesudah Lupa password?, sebelum Masuk)
                            if (hasGeneralError) ...[
                              const SizedBox(height: KcSpacing.xs),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                              const SizedBox(height: KcSpacing.md),
                            ] else
                              const SizedBox(height: KcSpacing.xs),

                            // 7. Primary CTA "Masuk"
                            KcPrimaryButton(
                              label: 'Masuk',
                              loadingLabel: 'Sedang masuk...',
                              isLoading: widget.isLoading,
                              onPressed: _isBusy ? null : _handleSubmit,
                            ),
                            const SizedBox(height: KcSpacing.md),

                            // 8. Divider "atau"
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

                            // 9. Outlined CTA "Lanjutkan dengan Google"
                            GoogleSignInButton(
                              isLoading: widget.isGoogleLoading,
                              onPressed: _isBusy
                                  ? null
                                  : widget.onGooglePressed,
                            ),
                            const SizedBox(height: KcSpacing.lg),

                            // 10. Footer "Belum punya akun? Daftar" (hanya "Daftar" link aktif)
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Belum punya akun?',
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
                                    onPressed: _isBusy
                                        ? null
                                        : widget.onRegisterPressed,
                                    child: const Text('Daftar'),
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
          },
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-AUTH-003 — Verifikasi Email melalui tautan (STATUS: DRAFT).
///
/// Layar murni UI tanpa input OTP 6 digit dan tanpa menetapkan status
/// verifikasi secara lokal. Pengecekan selalu didelegasikan ke backend.
class VerifyEmailPage extends StatelessWidget {
  const VerifyEmailPage({
    super.key,
    required this.email,
    this.onBackPressed,
    this.onCheckVerifiedPressed,
    this.onResendPressed,
    this.onBackToLoginPressed,
    this.isChecking = false,
    this.isResending = false,
    this.resendCooldownSeconds = 0,
    this.statusMessage,
    this.errorMessage,
  });

  static const double maxContentWidth = 420;

  final String email;
  final VoidCallback? onBackPressed;
  final VoidCallback? onCheckVerifiedPressed;
  final VoidCallback? onResendPressed;
  final VoidCallback? onBackToLoginPressed;
  final bool isChecking;
  final bool isResending;
  final int resendCooldownSeconds;
  final String? statusMessage;
  final String? errorMessage;

  bool get _isBusy => isChecking || isResending;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusColors = KcStatusColors.of(context);
    final textTheme = theme.textTheme;
    final isCompactHeight = MediaQuery.sizeOf(context).height < 640;

    final hasStatus = statusMessage != null && statusMessage!.trim().isNotEmpty;
    final hasError = errorMessage != null && errorMessage!.trim().isNotEmpty;
    final canResend = !_isBusy && resendCooldownSeconds <= 0;
    final resendLabel = isResending
        ? 'Mengirim ulang...'
        : resendCooldownSeconds > 0
        ? 'Kirim ulang (${resendCooldownSeconds}d)'
        : 'Kirim ulang email';

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: KcSpacing.pageHorizontal,
            vertical: isCompactHeight ? KcSpacing.sm : KcSpacing.md,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: VerifyEmailPage.maxContentWidth,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Tombol kembali + konteks kecil "Verifikasi email"
                  Row(
                    children: [
                      IconButton(
                        onPressed: _isBusy ? null : onBackPressed,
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
                          'Verifikasi email',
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

                  // 2. Simbol status email kecil dalam container lembut tema
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(KcSpacing.md),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.mark_email_read_outlined,
                        size: 32,
                        color: colors.onPrimaryContainer,
                        semanticLabel: 'Status verifikasi email',
                      ),
                    ),
                  ),
                  const SizedBox(height: KcSpacing.lg),

                  // 3. Heading tengah "Cek email kamu"
                  Text(
                    'Cek email kamu',
                    textAlign: TextAlign.center,
                    style: textTheme.headlineLarge?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: KcSpacing.xs),

                  // 4. Deskripsi tengah
                  Text(
                    email.isEmpty
                        ? 'Konfirmasikan tautan verifikasi dari email kamu.'
                        : 'Kami telah mengirim tautan verifikasi ke alamat email berikut.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: KcSpacing.md),

                  // 5. Alamat email sesungguhnya dalam container outline ringkas
                  if (email.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: KcSpacing.md,
                        vertical: KcSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainer,
                        borderRadius: BorderRadius.circular(KcRadius.control),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Text(
                        email,
                        textAlign: TextAlign.center,
                        softWrap: true,
                        style: textTheme.titleSmall?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  const SizedBox(height: KcSpacing.md),

                  // 6. Instruksi tengah
                  Text(
                    'Buka email dan tekan tautan verifikasi untuk mengaktifkan akunmu.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),

                  if (hasStatus) ...[
                    const SizedBox(height: KcSpacing.md),
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.all(KcSpacing.sm),
                        decoration: BoxDecoration(
                          color: statusColors.infoContainer,
                          borderRadius: BorderRadius.circular(KcRadius.control),
                        ),
                        child: Text(
                          statusMessage!.trim(),
                          textAlign: TextAlign.center,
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
                                errorMessage!.trim(),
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

                  // 7. Tombol utama "Saya sudah verifikasi"
                  KcPrimaryButton(
                    label: 'Saya sudah verifikasi',
                    loadingLabel: 'Memeriksa...',
                    isLoading: isChecking,
                    onPressed: _isBusy ? null : onCheckVerifiedPressed,
                  ),
                  const SizedBox(height: KcSpacing.md),

                  // 8. "Belum menerima email?" + tautan "Kirim ulang email"
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Belum menerima email?',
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
                          onPressed: canResend ? onResendPressed : null,
                          child: Text(resendLabel),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KcSpacing.xs),

                  // 9. Tindakan bawah "Kembali ke Masuk"
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: KcSizes.minimumTouchTarget,
                        minHeight: KcSizes.minimumTouchTarget,
                      ),
                      child: TextButton(
                        onPressed: _isBusy ? null : onBackToLoginPressed,
                        child: const Text('Kembali ke Masuk'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

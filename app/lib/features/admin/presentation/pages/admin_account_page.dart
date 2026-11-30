import 'package:kantin_cerdas/shared/widgets/kc_credential_actions.dart';
import 'package:kantin_cerdas/shared/widgets/kc_logout_guard.dart';
import 'package:kantin_cerdas/shared/widgets/kc_password_reset_action.dart';
import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-ADMIN-005 — Akun Admin dan Pengaturan (STATUS: DRAFT).
///
/// Menampilkan identitas Admin, pilihan tema (`Ikuti sistem` / `Mode Terang` /
/// `Mode Gelap`), informasi keamanan login sesuai metode Auth aktual, info
/// Tentang Aplikasi, serta logout wajib melalui `KcConfirmSheet`.
/// Tanpa tombol ubah role Admin.
class AdminAccountPage extends StatelessWidget {
  const AdminAccountPage({
    super.key,
    required this.account,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.onLogout,
    this.isLoggingOut = false,
    this.onRequestPasswordReset,
    this.onChangeEmail,
    this.onChangePassword,
    this.appVersionLabel,
  });

  final AuthAccountDto account;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final VoidCallback onLogout;
  final bool isLoggingOut;
  final VoidCallback? onRequestPasswordReset;
  final KcChangeCredential? onChangeEmail;
  final KcChangeCredential? onChangePassword;
  final String? appVersionLabel;

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'A';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Keluar dari akun Admin?',
      description:
          'Sesi di perangkat ini akan diakhiri dan kamu perlu masuk kembali untuk mengakses panel Admin.',
      confirmLabel: 'Keluar',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (confirmed == true && context.mounted && !isLoggingOut) {
      onLogout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final rawName = (account.displayName ?? account.suggestedName ?? '').trim();
    final shownName = rawName.isEmpty ? 'Admin' : rawName;

    return KcLogoutGuard(
      isLoggingOut: isLoggingOut,
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(title: const Text('Akun Admin')),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Identitas Admin
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(KcSpacing.md),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: colors.primaryContainer,
                          foregroundColor: colors.onPrimaryContainer,
                          child: Text(
                            _initials(shownName),
                            style: textTheme.titleMedium?.copyWith(
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: KcSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(shownName, style: textTheme.titleLarge),
                              const SizedBox(height: 2),
                              Text(
                                account.email,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: KcSpacing.xs),
                              const KcStatusText(
                                label: 'Admin',
                                tone: KcStatusTone.info,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: KcSpacing.lg),

                // Pengaturan Tema
                Text('Tema Aplikasi', style: textTheme.titleMedium),
                const SizedBox(height: KcSpacing.xs),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: RadioGroup<ThemeMode>(
                    groupValue: themeMode,
                    onChanged: (value) {
                      if (value != null) onThemeModeChanged(value);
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

                // Keamanan login sesuai metode Auth aktual
                Text('Keamanan Akun', style: textTheme.titleMedium),
                const SizedBox(height: KcSpacing.xs),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(KcSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (account.canManageCredentials) ...[
                          Text(
                            'Akun ini menggunakan login email dan password.',
                            style: textTheme.bodyMedium,
                          ),
                          const SizedBox(height: KcSpacing.sm),
                          KcCredentialActions(
                            onChangeEmail: onChangeEmail,
                            onChangePassword: onChangePassword,
                            isDisabled: isLoggingOut,
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: KcSizes.minimumTouchTarget,
                            ),
                            child: KcPasswordResetAction(
                              isLoggingOut: isLoggingOut,
                              onConfirmed: onRequestPasswordReset,
                            ),
                          ),
                        ] else
                          Text(
                            'Akun ini terhubung dengan Google. Pengelolaan password dilakukan melalui akun Google kamu.',
                            style: textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: KcSpacing.lg),

                // Tentang Aplikasi
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.info_outline_rounded),
                    title: const Text('Tentang Aplikasi'),
                    subtitle: Text(
                      appVersionLabel != null &&
                              appVersionLabel!.trim().isNotEmpty
                          ? 'Kantin Cerdas · ${appVersionLabel!.trim()}'
                          : 'Kantin Cerdas',
                    ),
                  ),
                ),
                const SizedBox(height: KcSpacing.lg),

                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: KcSizes.minimumTouchTarget,
                  ),
                  child: OutlinedButton.icon(
                    onPressed: isLoggingOut
                        ? null
                        : () => _confirmLogout(context),
                    icon: isLoggingOut
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.error,
                            ),
                          )
                        : Icon(Icons.logout_rounded, color: colors.error),
                    label: Text(
                      isLoggingOut ? 'Keluar...' : 'Keluar',
                      style: textTheme.labelLarge?.copyWith(
                        color: colors.error,
                      ),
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

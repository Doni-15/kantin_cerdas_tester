import 'package:kantin_cerdas/shared/widgets/kc_logout_guard.dart';
import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-OWNER-008 — Akun Owner & Beralih ke Mode Customer (STATUS: DRAFT).
///
/// Menyediakan identitas akun Owner, tautan informasi akun & pengaturan,
/// tombol eksplisit `Beralih ke Customer` (berpindah shell UI tanpa mengubah
/// role DB atau memaksa logout), dan tombol `Keluar` dengan konfirmasi.
class OwnerAccountPage extends StatelessWidget {
  const OwnerAccountPage({
    super.key,
    required this.account,
    required this.onSwitchToCustomer,
    required this.onLogout,
    this.isLoggingOut = false,
    this.onOpenAccountInfo,
    this.onOpenSettings,
  });

  final AuthAccountDto account;
  final VoidCallback onSwitchToCustomer;
  final VoidCallback onLogout;
  final bool isLoggingOut;
  final VoidCallback? onOpenAccountInfo;
  final VoidCallback? onOpenSettings;

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'O';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Keluar dari akun?',
      description:
          'Kamu perlu masuk kembali dengan email atau akun Google untuk mengakses kantinmu.',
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

    final displayName = (account.displayName ?? account.suggestedName ?? '')
        .trim();
    final shownName = displayName.isEmpty ? 'Pemilik Kantin' : displayName;

    return KcLogoutGuard(
      isLoggingOut: isLoggingOut,
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: AppBar(title: const Text('Akun Owner')),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                                label: 'Pemilik Kantin',
                                tone: KcStatusTone.info,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: KcSpacing.md),

                Material(
                  color: colors.surfaceContainerLow,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KcRadius.card),
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.person_outline_rounded),
                        title: const Text('Informasi Akun'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: onOpenAccountInfo,
                      ),
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.settings_outlined),
                        title: const Text('Pengaturan'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: onOpenSettings,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: KcSpacing.lg),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(KcSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Mode Aplikasi', style: textTheme.titleMedium),
                        const SizedBox(height: KcSpacing.xs),
                        Text(
                          'Beralih ke tampilan Customer untuk memesan makanan di kantin lain tanpa keluar dari akun atau mengubah peran Pemilik Kantin.',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: KcSpacing.md),
                        KcPrimaryButton(
                          label: 'Beralih ke Customer',
                          onPressed: onSwitchToCustomer,
                        ),
                      ],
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

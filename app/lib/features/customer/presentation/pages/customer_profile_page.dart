import 'package:kantin_cerdas/shared/widgets/kc_logout_guard.dart';
import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-CUSTOMER-009 — Profil Customer (STATUS: DRAFT).
///
/// Profil ringkas (tanpa statistik belanja), pintu Edit Profil & Pengaturan,
/// kartu status Pengajuan Pemilik Kantin kontekstual, tombol "Masuk Area Owner"
/// bila role otoritatif backend adalah Owner, dan logout dengan konfirmasi.
class CustomerProfilePage extends StatelessWidget {
  const CustomerProfilePage({
    super.key,
    required this.account,
    required this.onOpenEditProfile,
    required this.onOpenSettings,
    required this.onOpenOwnerApplication,
    required this.onLogout,
    this.isLoggingOut = false,
    this.onEnterOwnerArea,
    this.applicationState,
    this.isLoadingApplication = false,
    this.photoProvider,
    this.applicationError,
    this.onRetryApplication,
  });

  final AuthAccountDto account;
  final VoidCallback onOpenEditProfile;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenOwnerApplication;
  final VoidCallback onLogout;
  final bool isLoggingOut;
  final VoidCallback? onEnterOwnerArea;
  final OwnerApplicationStateDto? applicationState;
  final bool isLoadingApplication;
  final ImageProvider<Object>? photoProvider;
  final String? applicationError;
  final VoidCallback? onRetryApplication;

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Keluar dari akun?',
      description:
          'Kamu perlu masuk kembali untuk mengakses pesanan dan keranjang.',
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
    final roleLabel = switch (account.role) {
      KcAccountRole.customer => 'Customer',
      KcAccountRole.owner => 'Owner',
      KcAccountRole.admin => 'Admin',
    };

    return KcLogoutGuard(
      isLoggingOut: isLoggingOut,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            KcSpacing.pageHorizontal,
            KcSpacing.md,
            KcSpacing.pageHorizontal,
            KcSpacing.lg * 2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Profil',
                style: textTheme.headlineLarge?.copyWith(
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: KcSpacing.md),

              // Identitas akun
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(KcSpacing.md),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: colors.surfaceContainer,
                        backgroundImage: photoProvider,
                        child: photoProvider == null
                            ? Icon(
                                Icons.person_outline_rounded,
                                color: colors.onSurfaceVariant,
                                semanticLabel: 'Avatar profil',
                              )
                            : null,
                      ),
                      const SizedBox(width: KcSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              account.displayName ??
                                  account.suggestedName ??
                                  'Pengguna',
                              style: textTheme.titleMedium?.copyWith(
                                color: colors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              account.email,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: KcSpacing.xs),
                            KcStatusText(
                              label: roleLabel,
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

              // Kelompok Akun
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.edit_outlined),
                      title: const Text('Edit Profil'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: onOpenEditProfile,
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
              const SizedBox(height: KcSpacing.md),

              // Kelompok Pemilik Kantin (kontekstual dari role & backend)
              _buildOwnerSection(colors: colors, textTheme: textTheme),
              const SizedBox(height: KcSpacing.lg),

              // Keluar dengan konfirmasi
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                child: OutlinedButton.icon(
                  onPressed: isLoggingOut
                      ? null
                      : () => _confirmLogout(context),
                  icon: isLoggingOut
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.logout_rounded),
                  label: Text(isLoggingOut ? 'Keluar...' : 'Keluar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOwnerSection({
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    if (account.role == KcAccountRole.owner) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(KcSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Pemilik Kantin', style: textTheme.titleMedium),
                  const KcStatusText(
                    label: 'Disetujui',
                    tone: KcStatusTone.success,
                  ),
                ],
              ),
              const SizedBox(height: KcSpacing.xs),
              Text(
                'Akun kamu memiliki akses Area Owner untuk mengelola kantin dan pesanan.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: KcSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                child: FilledButton(
                  onPressed: onEnterOwnerArea,
                  child: const Text('Masuk Area Owner'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (isLoadingApplication) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(KcSpacing.md),
          child: Text(
            'Memuat status pengajuan pemilik kantin...',
            style: textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    if (applicationError != null) {
      return Column(
        children: [
          Text(applicationError!),
          TextButton(
            onPressed: onRetryApplication,
            child: const Text('Coba lagi'),
          ),
        ],
      );
    }
    final latest = applicationState?.latestApplication;
    if (latest == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(KcSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Punya kantin?', style: textTheme.titleMedium),
              const SizedBox(height: KcSpacing.xs),
              Text(
                'Ajukan akunmu menjadi Pemilik Kantin untuk membuka kantin di Kantin Cerdas.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: KcSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                child: OutlinedButton(
                  onPressed: onOpenOwnerApplication,
                  child: const Text('Ajukan Jadi Pemilik Kantin'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(KcSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Pengajuan Pemilik Kantin', style: textTheme.titleMedium),
                KcStatusText(
                  label: latest.status.label,
                  tone: latest.status.tone,
                ),
              ],
            ),
            const SizedBox(height: KcSpacing.xs),
            if (latest.status == OwnerApplicationStatus.rejected &&
                latest.rejectionReason != null &&
                latest.rejectionReason!.isNotEmpty)
              Text(
                'Alasan penolakan: ${latest.rejectionReason}',
                style: textTheme.bodySmall?.copyWith(color: colors.error),
              )
            else
              Text(
                latest.plannedStallName,
                style: textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: KcSpacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: KcSizes.minimumTouchTarget,
              ),
              child: OutlinedButton(
                onPressed: onOpenOwnerApplication,
                child: Text(
                  latest.status == OwnerApplicationStatus.rejected
                      ? 'Ajukan Kembali'
                      : 'Lihat Detail Pengajuan',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

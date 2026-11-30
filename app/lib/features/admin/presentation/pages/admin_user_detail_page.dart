import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_reason_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-ADMIN-003 — Detail Pengguna & Aktivasi/Nonaktifkan Akun (STATUS: DRAFT).
///
/// Menampilkan identitas dasar, role sah, status Aktif/Nonaktif, indikator
/// pesanan aktif read-only (tanpa rincian order), serta riwayat tindakan admin.
/// - Jika `Aktif`: `Nonaktifkan Akun` WAJIB `KcReasonSheet`.
/// - Jika `Nonaktif`: `Aktifkan Kembali` via `KcConfirmSheet` (`ADMIN-003`).
/// - Menampilkan error guard backend secara eksplisit (anti self-deactivation,
///   anti last-admin, proteksi pesanan aktif).
class AdminUserDetailPage extends StatelessWidget {
  const AdminUserDetailPage({
    super.key,
    required this.user,
    required this.onDeactivate,
    required this.onReactivate,
    this.isMutating = false,
    this.errorMessage,
  });

  final AdminUserDto user;
  final ValueChanged<String> onDeactivate;
  final VoidCallback onReactivate;
  final bool isMutating;
  final String? errorMessage;

  Future<void> _confirmDeactivate(BuildContext context) async {
    final reason = await KcReasonSheet.show(
      context,
      title: 'Nonaktifkan akun ${user.displayName}?',
      description:
          'Pengguna tidak akan dapat masuk atau bertransaksi sampai diaktifkan kembali. '
          'Alasan penonaktifan akan dicatat pada log audit.',
      fieldLabel: 'Alasan Penonaktifan *',
      hintText: 'Contoh: Pelanggaran tata tertib kantin',
      confirmLabel: 'Nonaktifkan Akun',
    );
    if (reason != null &&
        reason.trim().isNotEmpty &&
        context.mounted &&
        !isMutating) {
      onDeactivate(reason.trim());
    }
  }

  Future<void> _confirmReactivate(BuildContext context) async {
    final confirmed = await KcConfirmSheet.show(
      context,
      title: 'Aktifkan kembali akun ${user.displayName}?',
      description:
          'Akun akan kembali berstatus Aktif dan tindakan ini dicatat pada log audit Admin.',
      confirmLabel: 'Aktifkan Kembali',
      cancelLabel: 'Batal',
    );
    if (confirmed == true && context.mounted && !isMutating) {
      onReactivate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final hasActiveOrders = user.activeOrderIndicator.hasActiveOrders;
    final canDeactivate = user.isActive && !hasActiveOrders;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Detail Pengguna')),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Identitas dasar & status akun
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(KcSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: KcSpacing.xs,
                              runSpacing: KcSpacing.xs,
                              children: [
                                KcStatusText(
                                  label: user.isActive ? 'Aktif' : 'Nonaktif',
                                  tone: user.isActive
                                      ? KcStatusTone.success
                                      : KcStatusTone.error,
                                ),
                                KcStatusText(
                                  label: user.roleLabel,
                                  tone: KcStatusTone.info,
                                ),
                              ],
                            ),
                            const SizedBox(height: KcSpacing.sm),
                            Text(user.displayName, style: textTheme.titleLarge),
                            const SizedBox(height: 2),
                            Text(
                              user.email,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: KcSpacing.xs),
                            Text(
                              'Terdaftar ${KcFormatters.wibDateTime(user.createdAt)}',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: KcSpacing.md),

                    // Indikator pesanan aktif read-only (tanpa rincian pesanan)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(KcSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Indikator Pesanan Aktif',
                                    style: textTheme.titleMedium,
                                  ),
                                ),
                                KcStatusText(
                                  label: user.activeOrderIndicator.displayLabel,
                                  tone: hasActiveOrders
                                      ? KcStatusTone.warning
                                      : KcStatusTone.success,
                                ),
                              ],
                            ),
                            const SizedBox(height: KcSpacing.xs),
                            Text(
                              hasActiveOrders
                                  ? 'Akun masih memiliki pesanan aktif sehingga tidak dapat dinonaktifkan sampai seluruh pesanan selesai.'
                                  : 'Tidak ada pesanan aktif yang menghalangi penonaktifan. Validasi akhir tetap diperiksa di server.',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (errorMessage != null &&
                        errorMessage!.trim().isNotEmpty) ...[
                      const SizedBox(height: KcSpacing.md),
                      Container(
                        padding: const EdgeInsets.all(KcSpacing.sm),
                        decoration: BoxDecoration(
                          color: colors.errorContainer,
                          borderRadius: BorderRadius.circular(KcRadius.control),
                        ),
                        child: Text(
                          errorMessage!.trim(),
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                        ),
                      ),
                    ],

                    if (user.recentLogs.isNotEmpty) ...[
                      const SizedBox(height: KcSpacing.lg),
                      Text(
                        'Riwayat Tindakan Admin',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: KcSpacing.xs),
                      Material(
                        color: colors.surfaceContainerLow,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(KcRadius.card),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: Column(
                          children: [
                            for (
                              var i = 0;
                              i < user.recentLogs.length;
                              i++
                            ) ...[
                              if (i > 0) const Divider(),
                              ListTile(
                                dense: true,
                                title: Text(user.recentLogs[i].summary),
                                subtitle: Text(
                                  user.recentLogs[i].reason != null &&
                                          user.recentLogs[i].reason!
                                              .trim()
                                              .isNotEmpty
                                      ? '${user.recentLogs[i].adminName} · ${KcFormatters.wibDateTime(user.recentLogs[i].createdAt)}\nAlasan: ${user.recentLogs[i].reason!.trim()}'
                                      : '${user.recentLogs[i].adminName} · ${KcFormatters.wibDateTime(user.recentLogs[i].createdAt)}',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Footer aksi: Nonaktifkan Akun (jika Aktif) atau Aktifkan Kembali (jika Nonaktif)
            Container(
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              padding: const EdgeInsets.fromLTRB(
                KcSpacing.pageHorizontal,
                KcSpacing.sm,
                KcSpacing.pageHorizontal,
                KcSpacing.md,
              ),
              child: user.isActive
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: KcSizes.minimumTouchTarget,
                      ),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.error,
                          foregroundColor: colors.onError,
                        ),
                        onPressed: isMutating || !canDeactivate
                            ? null
                            : () => _confirmDeactivate(context),
                        child: Text(
                          isMutating ? 'Memproses...' : 'Nonaktifkan Akun',
                        ),
                      ),
                    )
                  : KcPrimaryButton(
                      label: 'Aktifkan Kembali',
                      loadingLabel: 'Mengaktifkan...',
                      isLoading: isMutating,
                      onPressed: () => _confirmReactivate(context),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-CUSTOMER-010 — Pengajuan Pemilik Kantin (STATUS: DRAFT).
///
/// Identitas read-only + 3 field wajib (Nama rencana kantin, Rencana lokasi usaha,
/// Alasan singkat pengajuan) + 3 status resmi (Menunggu Review / Disetujui / Ditolak).
class OwnerApplicationPage extends StatefulWidget {
  const OwnerApplicationPage({
    super.key,
    required this.account,
    required this.applicationState,
    required this.onSubmit,
    this.onEnterOwnerArea,
    this.onRetry,
  });

  final AuthAccountDto account;
  final CustomerOwnerApplicationState applicationState;
  final Future<bool> Function({
    required String plannedStallName,
    required String plannedLocation,
    required String reason,
  })
  onSubmit;
  final VoidCallback? onEnterOwnerArea;
  final VoidCallback? onRetry;

  @override
  State<OwnerApplicationPage> createState() => _OwnerApplicationPageState();
}

class _OwnerApplicationPageState extends State<OwnerApplicationPage> {
  final _formKey = GlobalKey<FormState>();
  final _stallNameController = TextEditingController();
  final _locationController = TextEditingController();
  final _reasonController = TextEditingController();
  bool _reapplyMode = false;

  @override
  void dispose() {
    _stallNameController.dispose();
    _locationController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (widget.applicationState.isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ok = await widget.onSubmit(
      plannedStallName: _stallNameController.text.trim(),
      plannedLocation: _locationController.text.trim(),
      reason: _reasonController.text.trim(),
    );
    if (ok && mounted) {
      setState(() => _reapplyMode = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final appState = widget.applicationState;
    final latest = appState.data?.latestApplication;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Pengajuan Pemilik Kantin')),
      body: SafeArea(
        top: false,
        child: appState.isLoading && appState.data == null
            ? const KcLoadingState(message: 'Memuat status pengajuan...')
            : appState.data == null &&
                  appState.errorMessage != null &&
                  appState.errorMessage!.trim().isNotEmpty
            ? KcEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Gagal memuat status pengajuan',
                description: appState.errorMessage!.trim(),
                actionLabel: widget.onRetry != null ? 'Coba Lagi' : null,
                onAction: widget.onRetry,
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (latest != null && !_reapplyMode)
                      _buildStatusView(
                        latest: latest,
                        colors: colors,
                        textTheme: textTheme,
                      )
                    else
                      _buildForm(colors: colors, textTheme: textTheme),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildStatusView({
    required OwnerApplicationDto latest,
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    final isOwnerNow = widget.account.role == KcAccountRole.owner;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(KcSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Status Pengajuan', style: textTheme.titleMedium),
                KcStatusText(
                  label: latest.status.label,
                  tone: latest.status.tone,
                ),
              ],
            ),
            const SizedBox(height: KcSpacing.md),
            Text(
              'Nama rencana kantin: ${latest.plannedStallName}',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Rencana lokasi usaha: ${latest.plannedLocation}',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Alasan pengajuan: ${latest.reason}',
              style: textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (latest.status == OwnerApplicationStatus.rejected &&
                latest.rejectionReason != null &&
                latest.rejectionReason!.isNotEmpty) ...[
              const SizedBox(height: KcSpacing.md),
              Container(
                padding: const EdgeInsets.all(KcSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: BorderRadius.circular(KcRadius.control),
                ),
                child: Text(
                  'Alasan penolakan: ${latest.rejectionReason}',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
              ),
            ],
            const SizedBox(height: KcSpacing.lg),
            if (latest.status == OwnerApplicationStatus.pending)
              Text(
                'Pengajuan kamu sedang menunggu pemeriksaan Admin. Kamu tetap dapat menggunakan area Customer.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else if (latest.status == OwnerApplicationStatus.approved &&
                isOwnerNow)
              KcPrimaryButton(
                label: 'Masuk Area Owner',
                onPressed: widget.onEnterOwnerArea,
              )
            else if (latest.status == OwnerApplicationStatus.rejected)
              KcPrimaryButton(
                label: 'Ajukan Kembali',
                onPressed: () => setState(() => _reapplyMode = true),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm({
    required ColorScheme colors,
    required TextTheme textTheme,
  }) {
    final err = widget.applicationState.errorMessage;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ajukan Menjadi Pemilik Kantin',
            style: textTheme.titleLarge?.copyWith(color: colors.onSurface),
          ),
          const SizedBox(height: KcSpacing.xs),
          Text(
            'Pengajuan akan diperiksa oleh Admin. Persetujuan tidak membuat kantin secara otomatis—kamu akan membuat profil kantin setelah disetujui.',
            style: textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: KcSpacing.md),

          // Identitas pemohon read-only dari Auth
          Card(
            child: Padding(
              padding: const EdgeInsets.all(KcSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Identitas Pemohon',
                    style: textTheme.labelLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: KcSpacing.xs),
                  Text(
                    widget.account.displayName ??
                        widget.account.suggestedName ??
                        '-',
                    style: textTheme.titleSmall,
                  ),
                  Text(
                    widget.account.email,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: KcSpacing.md),

          // 3 field wajib
          KcFormField(
            label: 'Nama rencana kantin',
            controller: _stallNameController,
            hintText: 'Contoh: Kantin Bu Sari',
            maxLength: 120,
            enabled: !widget.applicationState.isSubmitting,
            validator: (v) => (v ?? '').trim().isEmpty
                ? 'Nama rencana kantin wajib diisi.'
                : null,
          ),
          const SizedBox(height: KcSpacing.md),
          KcFormField(
            label: 'Rencana lokasi usaha',
            controller: _locationController,
            hintText: 'Contoh: Kantin Barat Blok B',
            maxLength: 120,
            enabled: !widget.applicationState.isSubmitting,
            validator: (v) => (v ?? '').trim().isEmpty
                ? 'Rencana lokasi usaha wajib diisi.'
                : null,
          ),
          const SizedBox(height: KcSpacing.md),
          KcFormField(
            label: 'Alasan singkat pengajuan',
            controller: _reasonController,
            hintText: 'Jelaskan singkat usaha kantin yang akan dikelola',
            maxLines: 3,
            minLines: 2,
            maxLength: 500,
            enabled: !widget.applicationState.isSubmitting,
            validator: (v) => (v ?? '').trim().isEmpty
                ? 'Alasan singkat pengajuan wajib diisi.'
                : null,
          ),

          if (err != null && err.trim().isNotEmpty) ...[
            const SizedBox(height: KcSpacing.md),
            Container(
              padding: const EdgeInsets.all(KcSpacing.sm),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(KcRadius.control),
              ),
              child: Text(
                err.trim(),
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),
            ),
          ],

          const SizedBox(height: KcSpacing.lg),
          KcPrimaryButton(
            label: 'Kirim Pengajuan',
            loadingLabel: 'Mengirim...',
            isLoading: widget.applicationState.isSubmitting,
            onPressed: _handleSubmit,
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-OWNER-007 — Pencarian & Pemindaian Nomor Pesanan / Code 128 (STATUS: DRAFT).
///
/// Pemindaian Code 128 maupun input manual nomor pesanan bersifat **lookup-only**:
/// hanya mencari pesanan milik kantin sendiri (mempertahankan leading zero
/// sebagai `String`) dan membuka `Detail Pesanan` — TIDAK PERNAH mengubah status
/// atau menyelesaikan pesanan secara otomatis.
class OwnerOrderScanPage extends StatefulWidget {
  const OwnerOrderScanPage({
    super.key,
    required this.onLookupCode,
    required this.onOpenOrderDetail,
    this.lookupResult,
    this.isLookingUp = false,
    this.lookupError,
    this.cameraPermissionDenied = false,
    this.onTriggerCameraScan,
    this.onClearLookup,
  });

  final ValueChanged<String> onLookupCode;
  final ValueChanged<OwnerOrderDetailDto> onOpenOrderDetail;
  final OwnerOrderDetailDto? lookupResult;
  final bool isLookingUp;
  final String? lookupError;
  final bool cameraPermissionDenied;
  final Future<String?> Function()? onTriggerCameraScan;
  final VoidCallback? onClearLookup;

  @override
  State<OwnerOrderScanPage> createState() => _OwnerOrderScanPageState();
}

class _OwnerOrderScanPageState extends State<OwnerOrderScanPage> {
  final _codeController = TextEditingController();
  String? _inlineError;
  String? _cameraError;
  bool _cameraRouteOpen = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _submitLookup([String? overrideCode]) {
    if (widget.isLookingUp) return;
    // Pertahankan nomor pesanan apa adanya sebagai String (termasuk leading zero).
    final raw = overrideCode ?? _codeController.text.trim();
    if (raw.trim().isEmpty) {
      setState(() => _inlineError = 'Masukkan nomor pesanan terlebih dahulu.');
      return;
    }
    setState(() => _inlineError = null);
    widget.onLookupCode(raw);
  }

  Future<void> _handleCameraScan() async {
    final trigger = widget.onTriggerCameraScan;
    if (trigger == null || widget.isLookingUp || _cameraRouteOpen) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _cameraRouteOpen = true;
      _cameraError = null;
    });
    try {
      final scanned = await trigger();
      if (!mounted ||
          ModalRoute.of(context)?.isCurrent != true ||
          scanned == null ||
          scanned.trim().isEmpty) {
        return;
      }
      _codeController.text = scanned;
      _submitLookup(scanned);
    } catch (_) {
      if (mounted) {
        setState(
          () => _cameraError =
              'Pemindai belum dapat dibuka. Gunakan input manual nomor pesanan.',
        );
      }
    } finally {
      if (mounted) setState(() => _cameraRouteOpen = false);
    }
  }

  void _handleReset() {
    _codeController.clear();
    setState(() => _inlineError = null);
    widget.onClearLookup?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final result = widget.lookupResult;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Cari & Pindai Pesanan')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Area pemindaian Code 128 (lookup-only)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(KcSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.qr_code_scanner_rounded,
                            color: colors.primary,
                          ),
                          const SizedBox(width: KcSpacing.xs),
                          Expanded(
                            child: Text(
                              'Pindai Barcode Code 128',
                              style: textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KcSpacing.xs),
                      Text(
                        'Pemindaian hanya mencocokkan nomor pesanan milik kantinmu dan tidak menyelesaikan pesanan secara otomatis.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: KcSpacing.sm),
                      if (widget.cameraPermissionDenied)
                        Container(
                          padding: const EdgeInsets.all(KcSpacing.sm),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainer,
                            borderRadius: BorderRadius.circular(
                              KcRadius.control,
                            ),
                          ),
                          child: Text(
                            'Izin kamera tidak tersedia. Gunakan input manual nomor pesanan di bawah.',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: KcSizes.minimumTouchTarget,
                          ),
                          child: OutlinedButton.icon(
                            onPressed:
                                widget.isLookingUp ||
                                    _cameraRouteOpen ||
                                    widget.onTriggerCameraScan == null
                                ? null
                                : _handleCameraScan,
                            icon: const Icon(Icons.camera_alt_outlined),
                            label: const Text('Buka Pemindai Code 128'),
                          ),
                        ),
                      if (_cameraError case final error?) ...[
                        const SizedBox(height: KcSpacing.xs),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            error,
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.error,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: KcSpacing.lg),

              // Input manual nomor pesanan (String persis, tidak menghapus leading zero)
              KcFormField(
                label: 'Nomor Pesanan',
                controller: _codeController,
                hintText: 'Contoh: 00042 atau KC-20261127-0001',
                helperText:
                    'Masukkan nomor pesanan persis seperti yang ditampilkan Customer.',
                errorText: _inlineError,
                enabled: !widget.isLookingUp,
                textInputAction: TextInputAction.search,
                onFieldSubmitted: (_) => _submitLookup(),
              ),
              const SizedBox(height: KcSpacing.md),
              KcPrimaryButton(
                label: 'Cari Pesanan',
                loadingLabel: 'Mencari pesanan...',
                isLoading: widget.isLookingUp,
                onPressed: _submitLookup,
              ),

              if (widget.lookupError != null &&
                  widget.lookupError!.trim().isNotEmpty) ...[
                const SizedBox(height: KcSpacing.md),
                Container(
                  padding: const EdgeInsets.all(KcSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(KcRadius.control),
                  ),
                  child: Text(
                    widget.lookupError!.trim(),
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                ),
              ],

              if (result != null) ...[
                const SizedBox(height: KcSpacing.lg),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(KcSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '#${result.summary.orderNumber}',
                              style: textTheme.titleLarge,
                            ),
                            KcStatusText(
                              label: result.summary.status.label,
                              tone: result.summary.status.statusTone,
                            ),
                          ],
                        ),
                        const SizedBox(height: KcSpacing.xs),
                        Text(
                          result.summary.customerName,
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          result.summary.itemSummary.isNotEmpty
                              ? '${result.summary.itemSummary} · ${KcFormatters.idr(result.summary.totalAmount)}'
                              : '${result.summary.itemCount} item · ${KcFormatters.idr(result.summary.totalAmount)}',
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: KcSpacing.xs),
                        Text(
                          'Status pesanan belum berubah. Buka detail untuk memverifikasi dan menindaklanjuti pesanan.',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: KcSpacing.md),
                        KcPrimaryButton(
                          label: 'Lihat Detail Pesanan',
                          onPressed: () => widget.onOpenOrderDetail(result),
                        ),
                        const SizedBox(height: KcSpacing.xs),
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: KcSizes.minimumTouchTarget,
                          ),
                          child: OutlinedButton(
                            onPressed: _handleReset,
                            child: const Text('Cari Ulang'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Bottom sheet alasan wajib (penolakan/kegagalan pesanan Owner atau
/// penolakan/penonaktifan oleh Admin). Tombol konfirmasi nonaktif jika alasan kosong.
class KcReasonSheet extends StatefulWidget {
  const KcReasonSheet({
    super.key,
    required this.title,
    this.description,
    this.fieldLabel = 'Alasan',
    this.hintText = 'Tulis alasan singkat',
    this.confirmLabel = 'Konfirmasi',
    this.cancelLabel = 'Batal',
    this.isDestructive = true,
    this.maxLength = 300,
    this.initialReason,
    this.onConfirm,
    this.onCancel,
  });

  final String title;
  final String? description;
  final String fieldLabel;
  final String hintText;
  final String confirmLabel;
  final String cancelLabel;
  final bool isDestructive;
  final int maxLength;
  final String? initialReason;
  final ValueChanged<String>? onConfirm;
  final VoidCallback? onCancel;

  static Future<String?> show(
    BuildContext context, {
    required String title,
    String? description,
    String fieldLabel = 'Alasan',
    String hintText = 'Tulis alasan singkat',
    String confirmLabel = 'Konfirmasi',
    String cancelLabel = 'Batal',
    bool isDestructive = true,
    int maxLength = 300,
    String? initialReason,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return KcReasonSheet(
          title: title,
          description: description,
          fieldLabel: fieldLabel,
          hintText: hintText,
          confirmLabel: confirmLabel,
          cancelLabel: cancelLabel,
          isDestructive: isDestructive,
          maxLength: maxLength,
          initialReason: initialReason,
          onCancel: () => Navigator.of(sheetContext).pop(),
          onConfirm: (reason) => Navigator.of(sheetContext).pop(reason),
        );
      },
    );
  }

  @override
  State<KcReasonSheet> createState() => _KcReasonSheetState();
}

class _KcReasonSheetState extends State<KcReasonSheet> {
  late final TextEditingController _controller;

  bool get _hasReason => _controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialReason ?? '');
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _handleConfirm() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;
    widget.onConfirm?.call(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final confirmStyle = widget.isDestructive
        ? FilledButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
          )
        : null;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          KcSpacing.pageHorizontal,
          KcSpacing.xs,
          KcSpacing.pageHorizontal,
          KcSpacing.lg + bottomInset,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: textTheme.titleLarge?.copyWith(color: colors.onSurface),
            ),
            if (widget.description != null) ...[
              const SizedBox(height: KcSpacing.xs),
              Text(
                widget.description!,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: KcSpacing.md),
            KcFormField(
              label: widget.fieldLabel,
              controller: _controller,
              hintText: widget.hintText,
              maxLines: 3,
              minLines: 2,
              maxLength: widget.maxLength,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleConfirm(),
            ),
            const SizedBox(height: KcSpacing.md),
            Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: KcSizes.minimumTouchTarget,
                    ),
                    child: OutlinedButton(
                      onPressed: widget.onCancel,
                      child: Text(widget.cancelLabel),
                    ),
                  ),
                ),
                const SizedBox(width: KcSpacing.sm),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: KcSizes.minimumTouchTarget,
                    ),
                    child: FilledButton(
                      style: confirmStyle,
                      onPressed: _hasReason ? _handleConfirm : null,
                      child: Text(widget.confirmLabel),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

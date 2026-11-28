import 'package:flutter/material.dart';

import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Modal bottom sheet informasi saat login ditolak karena akun dinonaktifkan Admin.
///
/// Menggunakan token [KcTheme] sepenuhnya (tanpa warna hex hardcoded),
/// rapi di Light Mode & Dark Mode, dan tidak mengubah hierarki `UI-AUTH-001`.
class AccountInactiveSheet extends StatelessWidget {
  const AccountInactiveSheet({
    super.key,
    this.message = defaultMessage,
    this.reason,
    this.onAcknowledge,
  });

  static const String titleText = 'Akun Dinonaktifkan';
  static const String defaultMessage =
      'Akun ini sedang dinonaktifkan dan tidak dapat digunakan untuk masuk.';
  static const String acknowledgeLabel = 'Mengerti';

  final String message;
  final String? reason;
  final VoidCallback? onAcknowledge;

  static Future<void> show(
    BuildContext context, {
    String message = defaultMessage,
    String? reason,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return AccountInactiveSheet(
          message: message,
          reason: reason,
          onAcknowledge: () => Navigator.of(sheetContext).pop(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final trimmedMessage = message.trim().isNotEmpty
        ? message.trim()
        : defaultMessage;
    final trimmedReason = reason?.trim();
    final hasReason = trimmedReason != null && trimmedReason.isNotEmpty;

    return SafeArea(
      top: false,
      child: Semantics(
        liveRegion: true,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            KcSpacing.pageHorizontal,
            KcSpacing.xs,
            KcSpacing.pageHorizontal,
            KcSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(KcRadius.control),
                    ),
                    child: Icon(
                      Icons.block_rounded,
                      color: colors.onErrorContainer,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: KcSpacing.sm),
                  Expanded(
                    child: Text(
                      titleText,
                      style: textTheme.titleLarge?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: KcSpacing.sm),
              Text(
                trimmedMessage,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (hasReason) ...[
                const SizedBox(height: KcSpacing.md),
                Container(
                  padding: const EdgeInsets.all(KcSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(KcRadius.control),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Text(
                    'Alasan: $trimmedReason',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: KcSpacing.lg),
              KcPrimaryButton(
                label: acknowledgeLabel,
                onPressed: onAcknowledge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

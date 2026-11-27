import 'package:flutter/material.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Tone semantik untuk [KcStatusText] yang dipetakan ke `KcStatusColors`
/// dan `ColorScheme` aktif.
enum KcStatusTone {
  neutral,
  waiting,
  processing,
  ready,
  completed,
  success,
  warning,
  info,
  error,
}

/// Penampil status bisnis resmi. Warna bukan satu-satunya pembeda:
/// teks status eksplisit selalu ditampilkan.
class KcStatusText extends StatelessWidget {
  const KcStatusText({
    super.key,
    required this.label,
    this.tone = KcStatusTone.neutral,
    this.icon,
  });

  final String label;
  final KcStatusTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final statusColors = KcStatusColors.of(context);
    final textTheme = theme.textTheme;

    final (Color foreground, Color background) = switch (tone) {
      KcStatusTone.neutral => (
        colors.onSurfaceVariant,
        colors.surfaceContainer,
      ),
      KcStatusTone.waiting => (
        statusColors.waiting,
        statusColors.waitingContainer,
      ),
      KcStatusTone.processing => (
        statusColors.processing,
        statusColors.processingContainer,
      ),
      KcStatusTone.ready => (statusColors.ready, statusColors.readyContainer),
      KcStatusTone.completed => (
        statusColors.completed,
        statusColors.completedContainer,
      ),
      KcStatusTone.success => (
        statusColors.success,
        statusColors.successContainer,
      ),
      KcStatusTone.warning => (
        statusColors.warning,
        statusColors.warningContainer,
      ),
      KcStatusTone.info => (statusColors.info, statusColors.infoContainer),
      KcStatusTone.error => (colors.onErrorContainer, colors.errorContainer),
    };

    return Semantics(
      label: 'Status: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: KcSpacing.xs,
          vertical: KcSpacing.xs / 2,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(KcRadius.small),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: foreground),
              const SizedBox(width: KcSpacing.xs / 2),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelMedium?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

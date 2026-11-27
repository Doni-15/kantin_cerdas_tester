import 'package:flutter/material.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Header navigasi kembali + label langkah + indikator progres segmen
/// khusus alur pendaftaran 2 langkah pada modul Auth.
class AuthStepHeader extends StatelessWidget {
  const AuthStepHeader({
    super.key,
    required this.currentStep,
    this.totalSteps = 2,
    this.onBackPressed,
  }) : assert(currentStep >= 1 && currentStep <= totalSteps);

  final int currentStep;
  final int totalSteps;
  final VoidCallback? onBackPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: onBackPressed,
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
                'Langkah $currentStep dari $totalSteps',
                textAlign: TextAlign.end,
                style: textTheme.labelLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: KcSpacing.xs),
        Semantics(
          label: 'Progres pendaftaran langkah $currentStep dari $totalSteps',
          child: Row(
            children: [
              for (var i = 0; i < totalSteps; i++) ...[
                if (i > 0) const SizedBox(width: KcSpacing.xs),
                Expanded(
                  child: Container(
                    key: ValueKey<String>('auth-step-segment-${i + 1}'),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < currentStep
                          ? colors.primary
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(KcRadius.pill),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

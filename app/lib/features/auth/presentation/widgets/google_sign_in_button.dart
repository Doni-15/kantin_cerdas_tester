import 'package:flutter/material.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Tombol secondary outlined full-width untuk autentikasi Google
/// menggunakan aset logo Google resmi.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    this.label = 'Lanjutkan dengan Google',
    this.isLoading = false,
  });

  static const String googleLogoAssetPath =
      'assets/images/logos/google_logo.png';

  final VoidCallback? onPressed;
  final String label;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final effectiveOnPressed = isLoading ? null : onPressed;

    return SizedBox(
      width: double.infinity,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: KcSizes.minimumTouchTarget,
        ),
        child: OutlinedButton(
          onPressed: effectiveOnPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading)
                SizedBox(
                  width: KcSpacing.md,
                  height: KcSpacing.md,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.onSurfaceVariant,
                  ),
                )
              else
                Image.asset(
                  googleLogoAssetPath,
                  height: 20,
                  fit: BoxFit.contain,
                  semanticLabel: 'Logo Google',
                ),
              const SizedBox(width: KcSpacing.sm),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/auth/presentation/pages/login_page.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Layar pemuatan awal minimalis (`AppLoadingScreen` — Temuan 04).
///
/// Menampilkan logo asli Kantin Cerdas dengan animasi masuk tenang (fade +
/// subtle scale) serta indikator loading ringan di atas `colorScheme.surface`
/// (Light/Dark) tanpa slogan atau banner promosi.
/// Mendukung state gagal/timeout dengan tombol **Coba Lagi** (`>= 48dp`).
class AppLoadingScreen extends StatefulWidget {
  const AppLoadingScreen({
    super.key,
    this.statusMessage = 'Memeriksa sesi akun...',
    this.errorMessage,
    this.onRetry,
    this.onFallbackToLogin,
  });

  final String statusMessage;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onFallbackToLogin;

  @override
  State<AppLoadingScreen> createState() => _AppLoadingScreenState();
}

class _AppLoadingScreenState extends State<AppLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _logoScaleAnimation;
  bool _animationStarted = false;

  bool get _isFailed =>
      widget.errorMessage != null && widget.errorMessage!.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    final curved = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOutCubic,
    );
    _fadeAnimation = curved;
    _logoScaleAnimation = Tween<double>(begin: 0.92, end: 1.0).animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_animationStarted) {
      _animationStarted = true;
      if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
        _entranceController.value = 1.0;
      } else {
        _entranceController.forward();
      }
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: KcSpacing.lg,
              vertical: KcSpacing.lg,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Semantics(
                liveRegion: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    FadeTransition(
                      opacity: _fadeAnimation,
                      child: ScaleTransition(
                        scale: _logoScaleAnimation,
                        child: Image.asset(
                          LoginPage.appLogoAssetPath,
                          height: 72,
                          fit: BoxFit.contain,
                          semanticLabel: 'Logo Kantin Cerdas',
                        ),
                      ),
                    ),
                    const SizedBox(height: KcSpacing.lg),
                    if (!_isFailed) ...[
                      FadeTransition(
                        opacity: _fadeAnimation,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(height: KcSpacing.md),
                            Text(
                              widget.statusMessage,
                              textAlign: TextAlign.center,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Icon(
                        Icons.cloud_off_outlined,
                        size: 36,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(height: KcSpacing.sm),
                      Text(
                        'Gagal menyiapkan aplikasi',
                        textAlign: TextAlign.center,
                        style: textTheme.titleMedium?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: KcSpacing.xs),
                      Text(
                        widget.errorMessage!.trim(),
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: KcSpacing.lg),
                      if (widget.onRetry != null)
                        KcPrimaryButton(
                          label: 'Coba Lagi',
                          onPressed: widget.onRetry,
                        ),
                      if (widget.onFallbackToLogin != null) ...[
                        const SizedBox(height: KcSpacing.xs),
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: KcSizes.minimumTouchTarget,
                            minHeight: KcSizes.minimumTouchTarget,
                          ),
                          child: TextButton(
                            onPressed: widget.onFallbackToLogin,
                            child: const Text('Kembali ke Login'),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

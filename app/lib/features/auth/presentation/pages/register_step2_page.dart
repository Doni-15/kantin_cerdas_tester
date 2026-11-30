import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/auth/presentation/widgets/auth_step_header.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-AUTH-002B — Pendaftaran Langkah 2: Foto Profil Wajib (STATUS: DRAFT).
///
/// Layar murni UI tanpa panggilan layanan eksternal atau pemilih berkas perangkat.
/// Avatar placeholder tidak dihitung sebagai foto profil yang valid dan
/// tidak tersedia tombol Lewati/Skip.
class RegisterStep2Page extends StatefulWidget {
  const RegisterStep2Page({
    super.key,
    this.onBackPressed,
    this.onPickPhotoPressed,
    this.onCompletePressed,
    this.photoProvider,
    this.isGooglePhoto = false,
    this.isLoading = false,
    this.isPickingPhoto = false,
    this.photoErrorText,
    this.errorMessage,
  });

  static const double maxContentWidth = 420;

  final VoidCallback? onBackPressed;
  final VoidCallback? onPickPhotoPressed;
  final VoidCallback? onCompletePressed;
  final ImageProvider<Object>? photoProvider;
  final bool isGooglePhoto;
  final bool isLoading;
  final bool isPickingPhoto;
  final String? photoErrorText;
  final String? errorMessage;

  @override
  State<RegisterStep2Page> createState() => _RegisterStep2PageState();
}

class _RegisterStep2PageState extends State<RegisterStep2Page> {
  bool _photoLoadFailed = false;
  String? _localPhotoError;
  bool _isConfirmingReplace = false;

  bool get _isBusy => widget.isLoading || widget.isPickingPhoto;

  bool get _hasValidPhoto => widget.photoProvider != null && !_photoLoadFailed;

  @override
  void didUpdateWidget(covariant RegisterStep2Page oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photoProvider != widget.photoProvider) {
      _photoLoadFailed = false;
      _localPhotoError = null;
    }
  }

  Future<void> _handlePickPhoto() async {
    if (_isBusy || _isConfirmingReplace) return;

    if (_hasValidPhoto && widget.isGooglePhoto) {
      _isConfirmingReplace = true;
      bool? confirmed;
      try {
        confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text('Ganti foto profil dari Google?'),
              content: const Text(
                'Foto profil dari Google akan diganti dengan foto baru yang kamu pilih.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Ganti Foto'),
                ),
              ],
            );
          },
        );
      } finally {
        _isConfirmingReplace = false;
      }
      if (confirmed != true || !mounted || _isBusy) {
        return;
      }
    }

    setState(() {
      _localPhotoError = null;
    });
    widget.onPickPhotoPressed?.call();
  }

  void _handleComplete() {
    if (_isBusy) return;
    if (!_hasValidPhoto) {
      setState(() {
        _localPhotoError =
            'Tambahkan foto profil yang valid terlebih dahulu untuk menyelesaikan pendaftaran.';
      });
      return;
    }
    setState(() {
      _localPhotoError = null;
    });
    widget.onCompletePressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isCompactHeight = MediaQuery.sizeOf(context).height < 640;
    final avatarSize = isCompactHeight ? 96.0 : 112.0;

    final displayedError = _resolveErrorText();

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: KcSpacing.pageHorizontal,
            vertical: isCompactHeight ? KcSpacing.sm : KcSpacing.md,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: RegisterStep2Page.maxContentWidth,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1 & 2. Panah Kembali + "Langkah 2 dari 2" + Progres 2 segmen aktif
                  AuthStepHeader(
                    currentStep: 2,
                    onBackPressed: _isBusy ? null : widget.onBackPressed,
                  ),
                  SizedBox(
                    height: isCompactHeight ? KcSpacing.md : KcSpacing.lg,
                  ),

                  // 3. Heading "Lengkapi profil"
                  Text(
                    'Lengkapi profil',
                    textAlign: TextAlign.center,
                    style: textTheme.headlineLarge?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: KcSpacing.xs),

                  // 4. Subtitle "Satu langkah lagi, tambahkan foto profilmu."
                  Text(
                    'Satu langkah lagi, tambahkan foto profilmu.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  SizedBox(
                    height: isCompactHeight ? KcSpacing.md : KcSpacing.lg,
                  ),

                  // 5. Preview avatar bulat (foto terpilih / Google / placeholder netral)
                  Center(
                    child: Container(
                      key: const ValueKey<String>('register-avatar-preview'),
                      width: avatarSize,
                      height: avatarSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.surfaceContainer,
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: ClipOval(
                        child: _hasValidPhoto
                            ? Image(
                                image: widget.photoProvider!,
                                width: avatarSize,
                                height: avatarSize,
                                fit: BoxFit.cover,
                                semanticLabel: widget.isGooglePhoto
                                    ? 'Foto profil dari Google'
                                    : 'Foto profil terpilih',
                                errorBuilder: (_, _, _) {
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (mounted && !_photoLoadFailed) {
                                      setState(() {
                                        _photoLoadFailed = true;
                                      });
                                    }
                                  });
                                  return _AvatarPlaceholder(colors: colors);
                                },
                              )
                            : _AvatarPlaceholder(colors: colors),
                      ),
                    ),
                  ),
                  const SizedBox(height: KcSpacing.md),

                  // 6. Tombol outlined "Pilih foto profil" (ikon kamera)
                  SizedBox(
                    width: double.infinity,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: KcSizes.minimumTouchTarget,
                      ),
                      child: OutlinedButton(
                        onPressed: _isBusy ? null : _handlePickPhoto,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (widget.isPickingPhoto)
                              SizedBox(
                                width: KcSpacing.md,
                                height: KcSpacing.md,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colors.onSurfaceVariant,
                                ),
                              )
                            else
                              const Icon(
                                Icons.camera_alt_outlined,
                                size: 20,
                                semanticLabel: 'Kamera',
                              ),
                            const SizedBox(width: KcSpacing.xs),
                            const Flexible(
                              child: Text(
                                'Pilih foto profil',
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: KcSpacing.sm),

                  // 7. Keterangan "Foto profil wajib untuk menyelesaikan pendaftaran."
                  Text(
                    'Foto profil wajib untuk menyelesaikan pendaftaran.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),

                  if (displayedError != null) ...[
                    const SizedBox(height: KcSpacing.md),
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.all(KcSpacing.sm),
                        decoration: BoxDecoration(
                          color: colors.errorContainer,
                          borderRadius: BorderRadius.circular(KcRadius.control),
                          border: Border.all(color: colors.error),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 20,
                              color: colors.onErrorContainer,
                              semanticLabel: 'Kesalahan',
                            ),
                            const SizedBox(width: KcSpacing.xs),
                            Expanded(
                              child: Text(
                                displayedError,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: colors.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: KcSpacing.lg),

                  // 8. Primary CTA "Selesaikan Pendaftaran"
                  KcPrimaryButton(
                    label: 'Selesaikan Pendaftaran',
                    loadingLabel: 'Menyelesaikan...',
                    isLoading: widget.isLoading,
                    onPressed: _isBusy ? null : _handleComplete,
                  ),
                  const SizedBox(height: KcSpacing.sm),

                  // 9. Keterangan "Foto dapat diubah kembali melalui profil."
                  Text(
                    'Foto dapat diubah kembali melalui profil.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _resolveErrorText() {
    for (final candidate in [
      widget.photoErrorText,
      widget.errorMessage,
      _localPhotoError,
    ]) {
      if (candidate != null && candidate.trim().isNotEmpty) {
        return candidate.trim();
      }
    }
    return null;
  }
}

class _AvatarPlaceholder extends StatelessWidget {
  const _AvatarPlaceholder({required this.colors});

  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Icon(
        Icons.person_outline_rounded,
        size: 48,
        color: colors.onSurfaceVariant,
        semanticLabel: 'Belum ada foto profil',
      ),
    );
  }
}

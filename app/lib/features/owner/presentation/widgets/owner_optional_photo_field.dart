import 'package:flutter/material.dart';

import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Optional photo preview and controls for the Owner's stall and menu forms.
/// The caller keeps a pending selection until save succeeds or it is discarded.
class OwnerOptionalPhotoField extends StatelessWidget {
  const OwnerOptionalPhotoField({
    super.key,
    required this.subject,
    required this.fallbackIcon,
    this.photo,
    this.onPick,
    this.onDiscard,
    this.hasPendingPhoto = false,
    this.isPicking = false,
    this.isSaving = false,
    this.errorMessage,
  });

  final String subject;
  final IconData fallbackIcon;
  final ImageProvider<Object>? photo;
  final VoidCallback? onPick;
  final VoidCallback? onDiscard;
  final bool hasPendingPhoto;
  final bool isPicking;
  final bool isSaving;
  final String? errorMessage;

  static Future<bool> confirmSave(
    BuildContext context, {
    required String subject,
    required bool replacesExisting,
  }) async {
    return await KcConfirmSheet.show(
          context,
          title: replacesExisting
              ? 'Ganti foto $subject?'
              : 'Simpan foto $subject?',
          description: replacesExisting
              ? 'Foto yang kamu pilih akan menggantikan foto $subject saat ini.'
              : 'Foto yang kamu pilih akan disimpan bersama data $subject.',
          confirmLabel: 'Simpan',
          cancelLabel: 'Batal',
        ) ==
        true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final capitalizedSubject = subject[0].toUpperCase() + subject.substring(1);
    final disabled = isPicking || isSaving;

    Widget fallback() => Icon(
      fallbackIcon,
      size: 40,
      color: colors.onSurfaceVariant,
      semanticLabel: 'Foto $subject belum tersedia',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(KcRadius.card),
            child: Container(
              width: 112,
              height: 112,
              color: colors.surfaceContainer,
              child: photo == null
                  ? fallback()
                  : Image(
                      image: ResizeImage(
                        photo!,
                        width: 512,
                        height: 512,
                        policy: ResizeImagePolicy.fit,
                      ),
                      fit: BoxFit.cover,
                      semanticLabel: hasPendingPhoto
                          ? 'Pratinjau foto $subject'
                          : 'Foto $subject',
                      errorBuilder: (_, _, _) => fallback(),
                    ),
            ),
          ),
        ),
        if (onPick != null) ...[
          const SizedBox(height: KcSpacing.xs),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: KcSizes.minimumTouchTarget,
              ),
              child: OutlinedButton.icon(
                onPressed: disabled ? null : onPick,
                icon: const Icon(Icons.camera_alt_outlined, size: 18),
                label: Text(
                  isPicking
                      ? 'Memilih Foto...'
                      : 'Pilih Foto $capitalizedSubject (Opsional)',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
        if (hasPendingPhoto) ...[
          Padding(
            padding: const EdgeInsets.only(top: KcSpacing.xs),
            child: Text(
              'Foto baru belum disimpan.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
          if (onDiscard != null)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                child: TextButton(
                  onPressed: disabled ? null : onDiscard,
                  child: const Text('Batalkan pilihan foto'),
                ),
              ),
            ),
        ],
        if (errorMessage case final message?) ...[
          const SizedBox(height: KcSpacing.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ),
        ],
      ],
    );
  }
}

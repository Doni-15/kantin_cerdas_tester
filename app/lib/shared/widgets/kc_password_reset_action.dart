import 'package:flutter/material.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';

class KcPasswordResetAction extends StatelessWidget {
  const KcPasswordResetAction({
    super.key,
    required this.isLoggingOut,
    this.onConfirmed,
  });

  final bool isLoggingOut;
  final VoidCallback? onConfirmed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: isLoggingOut || onConfirmed == null
        ? null
        : () async {
            final confirmed = await KcConfirmSheet.show(
              context,
              title: 'Keluar untuk mengatur ulang password?',
              description:
                  'Sesi di perangkat ini akan diakhiri sebelum kamu meminta tautan pemulihan.',
              confirmLabel: 'Keluar dan lanjutkan',
            );

            if (context.mounted && confirmed == true) onConfirmed?.call();
          },
    child: Text(isLoggingOut ? 'Keluar...' : 'Atur Ulang Password'),
  );
}

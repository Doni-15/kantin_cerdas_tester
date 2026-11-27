import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/shared/widgets/kc_checkout_action_bar.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_reason_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _wrap(ThemeData theme, Widget child) {
  return MaterialApp(
    theme: theme,
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets(
    'KcStatusText menampilkan teks status eksplisit pada semua tone di Light & Dark',
    (WidgetTester tester) async {
      for (final theme in [KcTheme.light, KcTheme.dark]) {
        await tester.pumpWidget(
          _wrap(
            theme,
            Wrap(
              children: [
                for (final tone in KcStatusTone.values)
                  KcStatusText(
                    label: 'Status ${tone.name}',
                    tone: tone,
                    icon: Icons.circle,
                  ),
              ],
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        for (final tone in KcStatusTone.values) {
          expect(find.text('Status ${tone.name}'), findsOneWidget);
        }
      }
    },
  );

  testWidgets(
    'KcConfirmSheet menampilkan judul, penjelasan, Batal & Konfirmasi >= 48dp',
    (WidgetTester tester) async {
      bool? result;

      await tester.pumpWidget(
        _wrap(
          KcTheme.light,
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await KcConfirmSheet.show(
                  context,
                  title: 'Batalkan pesanan?',
                  description:
                      'Pesanan yang dibatalkan tidak dapat dipulihkan.',
                  confirmLabel: 'Ya, Batalkan',
                  isDestructive: true,
                );
              },
              child: const Text('Buka'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();

      expect(find.text('Batalkan pesanan?'), findsOneWidget);
      expect(
        tester.getSize(find.byType(OutlinedButton)).height,
        greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
      );
      expect(
        tester.getSize(find.byType(FilledButton)).height,
        greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
      );

      await tester.tap(find.text('Ya, Batalkan'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    },
  );

  testWidgets(
    'KcReasonSheet menonaktifkan tombol konfirmasi saat alasan kosong/spasi dan aktif saat terisi',
    (WidgetTester tester) async {
      String? capturedReason;

      await tester.pumpWidget(
        _wrap(
          KcTheme.dark,
          KcReasonSheet(
            title: 'Tolak pesanan',
            description: 'Berikan alasan singkat untuk pembeli.',
            confirmLabel: 'Tolak',
            onConfirm: (reason) => capturedReason = reason,
          ),
        ),
      );

      FilledButton confirmBtn() =>
          tester.widget<FilledButton>(find.byType(FilledButton));

      expect(confirmBtn().onPressed, isNull);
      expect(
        tester.getSize(find.byType(FilledButton)).height,
        greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
      );

      await tester.enterText(find.byType(TextFormField), '   ');
      await tester.pump();
      expect(confirmBtn().onPressed, isNull);

      await tester.enterText(find.byType(TextFormField), '  Stok lauk habis  ');
      await tester.pump();
      expect(confirmBtn().onPressed, isNotNull);

      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(capturedReason, 'Stok lauk habis');
    },
  );

  testWidgets(
    'KcCheckoutActionBar memformat total IDR dan memblokir CTA saat ada blocker',
    (WidgetTester tester) async {
      var tapped = 0;

      await tester.pumpWidget(
        _wrap(
          KcTheme.light,
          KcCheckoutActionBar(
            totalAmount: 27500,
            actionLabel: 'Buat Pesanan',
            blockerMessage: 'Kantin sedang tutup.',
            onAction: () => tapped++,
          ),
        ),
      );

      expect(find.text('Rp27.500'), findsOneWidget);
      expect(find.text('Kantin sedang tutup.'), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(tapped, 0);

      await tester.pumpWidget(
        _wrap(
          KcTheme.dark,
          KcCheckoutActionBar(
            totalAmount: 27500,
            actionLabel: 'Buat Pesanan',
            onAction: () => tapped++,
          ),
        ),
      );

      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(tapped, 1);
    },
  );
}

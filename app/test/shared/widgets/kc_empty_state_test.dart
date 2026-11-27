import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _wrapWithTheme(ThemeData theme, Widget child, {double textScale = 1.0}) {
  return MaterialApp(
    theme: theme,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets(
    'KcEmptyState menampilkan ikon, judul, deskripsi, dan aksi >= 48dp',
    (WidgetTester tester) async {
      var retried = 0;

      await tester.pumpWidget(
        _wrapWithTheme(
          KcTheme.light,
          KcEmptyState(
            icon: Icons.storefront_outlined,
            title: 'Belum ada kantin ditemukan',
            description: 'Coba ubah kata kunci pencarian Anda.',
            actionLabel: 'Atur Ulang',
            onAction: () => retried++,
          ),
        ),
      );

      expect(find.byIcon(Icons.storefront_outlined), findsOneWidget);
      expect(find.text('Belum ada kantin ditemukan'), findsOneWidget);
      expect(find.text('Coba ubah kata kunci pencarian Anda.'), findsOneWidget);

      final actionButton = find.byType(OutlinedButton);
      expect(actionButton, findsOneWidget);
      expect(
        tester.getSize(actionButton).height,
        greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
      );

      await tester.tap(actionButton);
      await tester.pump();
      expect(retried, 1);
    },
  );

  testWidgets(
    'KcEmptyState tetap rapi tanpa deskripsi/aksi di Light & Dark mode serta font scale besar',
    (WidgetTester tester) async {
      for (final theme in [KcTheme.light, KcTheme.dark]) {
        await tester.pumpWidget(
          _wrapWithTheme(
            theme,
            const KcEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Belum ada pesanan',
            ),
            textScale: 1.5,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.receipt_long_outlined), findsOneWidget);
        expect(find.text('Belum ada pesanan'), findsOneWidget);
        expect(find.byType(OutlinedButton), findsNothing);
      }
    },
  );
}

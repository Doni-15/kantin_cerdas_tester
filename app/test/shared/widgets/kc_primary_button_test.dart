import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _wrapWithTheme(ThemeData theme, Widget child) {
  return MaterialApp(
    theme: theme,
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(KcSpacing.md), child: child),
    ),
  );
}

void main() {
  testWidgets(
    'KcPrimaryButton bersifat full-width, tinggi >= 48dp, dan memicu aksi',
    (WidgetTester tester) async {
      var tapCount = 0;

      await tester.pumpWidget(
        _wrapWithTheme(
          KcTheme.light,
          SizedBox(
            width: 320,
            child: KcPrimaryButton(label: 'Masuk', onPressed: () => tapCount++),
          ),
        ),
      );

      final buttonFinder = find.byType(FilledButton);
      final size = tester.getSize(buttonFinder);
      expect(size.width, 320);
      expect(size.height, greaterThanOrEqualTo(KcSizes.minimumTouchTarget));

      await tester.tap(buttonFinder);
      await tester.pump();
      expect(tapCount, 1);
    },
  );

  testWidgets(
    'KcPrimaryButton mencegah double-tap saat isLoading=true dan menampilkan spinner',
    (WidgetTester tester) async {
      var tapCount = 0;

      await tester.pumpWidget(
        _wrapWithTheme(
          KcTheme.light,
          KcPrimaryButton(
            label: 'Simpan',
            loadingLabel: 'Menyimpan...',
            isLoading: true,
            onPressed: () => tapCount++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Menyimpan...'), findsOneWidget);

      await tester.tap(find.byType(FilledButton));
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(tapCount, 0);
    },
  );

  testWidgets('KcPrimaryButton merender dengan benar di Light & Dark mode', (
    WidgetTester tester,
  ) async {
    for (final theme in [KcTheme.light, KcTheme.dark]) {
      await tester.pumpWidget(
        _wrapWithTheme(
          theme,
          KcPrimaryButton(
            label: 'Pesan Sekarang',
            icon: Icons.shopping_bag_outlined,
            onPressed: () {},
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Pesan Sekarang'), findsOneWidget);
      expect(find.byIcon(Icons.shopping_bag_outlined), findsOneWidget);
    }
  });
}

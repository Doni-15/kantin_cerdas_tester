import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _wrapWithTheme(ThemeData theme, Widget child) {
  return MaterialApp(
    theme: theme,
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets(
    'KcLoadingState menampilkan indikator ringkas tanpa angka/data palsu',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          KcTheme.light,
          const KcLoadingState(message: 'Memuat daftar kantin...'),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Memuat daftar kantin...'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.text('Rp0'), findsNothing);
    },
  );

  testWidgets(
    'KcLoadingState mendukung mode tanpa pesan pada Light & Dark mode',
    (WidgetTester tester) async {
      for (final theme in [KcTheme.light, KcTheme.dark]) {
        await tester.pumpWidget(_wrapWithTheme(theme, const KcLoadingState()));

        expect(tester.takeException(), isNull);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.byType(Text), findsNothing);
      }
    },
  );
}

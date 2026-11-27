import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/shared/widgets/kc_search_field.dart';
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
    'KcSearchField menampilkan ikon cari, tombol clear >= 48dp saat terisi, '
    'dan membersihkan teks saat ditekan',
    (WidgetTester tester) async {
      final changes = <String>[];
      var clearedCount = 0;

      await tester.pumpWidget(
        _wrapWithTheme(
          KcTheme.light,
          KcSearchField(
            hintText: 'Cari menu favorit',
            onChanged: changes.add,
            onCleared: () => clearedCount++,
          ),
        ),
      );

      expect(find.byIcon(Icons.search_rounded), findsOneWidget);
      expect(find.text('Cari menu favorit'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
      expect(
        tester.getSize(find.byType(TextField)).height,
        greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
      );

      await tester.enterText(find.byType(TextField), 'Nasi Goreng');
      await tester.pump();

      final clearButton = find.byType(IconButton);
      expect(clearButton, findsOneWidget);
      final clearSize = tester.getSize(clearButton);
      expect(clearSize.width, greaterThanOrEqualTo(KcSizes.minimumTouchTarget));
      expect(
        clearSize.height,
        greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
      );

      await tester.tap(clearButton);
      await tester.pump();

      expect(find.byIcon(Icons.close_rounded), findsNothing);
      expect(clearedCount, 1);
      expect(changes.last, isEmpty);
    },
  );

  testWidgets(
    'KcSearchField berfungsi dengan controller eksternal di Light & Dark mode',
    (WidgetTester tester) async {
      final controller = TextEditingController(text: 'Soto');
      addTearDown(controller.dispose);

      for (final theme in [KcTheme.light, KcTheme.dark]) {
        await tester.pumpWidget(
          _wrapWithTheme(theme, KcSearchField(controller: controller)),
        );

        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.search_rounded), findsOneWidget);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      }
    },
  );
}

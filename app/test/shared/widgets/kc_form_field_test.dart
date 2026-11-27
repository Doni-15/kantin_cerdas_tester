import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _wrapWithTheme(ThemeData theme, Widget child, {double textScale = 1.0}) {
  return MaterialApp(
    theme: theme,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(KcSpacing.md),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'KcFormField menampilkan label eksplisit, hint, error inline, dan '
    'tidak menghapus input saat validasi gagal',
    (WidgetTester tester) async {
      final formKey = GlobalKey<FormState>();
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapWithTheme(
          KcTheme.light,
          Form(
            key: formKey,
            child: KcFormField(
              label: 'Email',
              controller: controller,
              hintText: 'nama@kampus.ac.id',
              helperText: 'Gunakan email aktif Anda',
              validator: (value) {
                if (value == null || !value.contains('@')) {
                  return 'Format email tidak valid';
                }
                return null;
              },
            ),
          ),
        ),
      );

      expect(find.text('Email'), findsOneWidget);
      expect(find.text('nama@kampus.ac.id'), findsOneWidget);
      expect(find.text('Gunakan email aktif Anda'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'bukan-email');
      expect(formKey.currentState!.validate(), isFalse);
      await tester.pump();

      expect(find.text('Format email tidak valid'), findsOneWidget);
      expect(controller.text, 'bukan-email');
      expect(
        tester.getSize(find.byType(TextFormField)).height,
        greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
      );
    },
  );

  testWidgets('KcFormField mendukung obscureText dengan toggle mata >= 48dp', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _wrapWithTheme(
        KcTheme.light,
        const KcFormField(
          label: 'Kata Sandi',
          hintText: 'Masukkan kata sandi',
          obscureText: true,
        ),
      ),
    );

    EditableText editable() =>
        tester.widget<EditableText>(find.byType(EditableText));
    expect(editable().obscureText, isTrue);

    final toggleFinder = find.byType(IconButton);
    expect(toggleFinder, findsOneWidget);
    final toggleSize = tester.getSize(toggleFinder);
    expect(toggleSize.width, greaterThanOrEqualTo(KcSizes.minimumTouchTarget));
    expect(toggleSize.height, greaterThanOrEqualTo(KcSizes.minimumTouchTarget));

    await tester.tap(toggleFinder);
    await tester.pump();
    expect(editable().obscureText, isFalse);

    await tester.tap(toggleFinder);
    await tester.pump();
    expect(editable().obscureText, isTrue);
  });

  testWidgets('KcFormField lolos Light & Dark mode serta font scale besar', (
    WidgetTester tester,
  ) async {
    for (final theme in [KcTheme.light, KcTheme.dark]) {
      await tester.pumpWidget(
        _wrapWithTheme(
          theme,
          const KcFormField(
            label: 'Nama Lengkap',
            hintText: 'Masukkan nama',
            errorText: 'Nama wajib diisi',
          ),
          textScale: 1.5,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Nama Lengkap'), findsOneWidget);
      expect(find.text('Nama wajib diisi'), findsOneWidget);
    }
  });
}

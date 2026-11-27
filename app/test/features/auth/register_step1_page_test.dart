import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/auth/presentation/pages/register_step1_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/widgets/google_sign_in_button.dart';
import 'package:kantin_cerdas/shared/widgets/kc_form_field.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _buildTestApp(Widget child, {ThemeData? theme, double textScale = 1.0}) {
  return MaterialApp(
    theme: theme ?? KcTheme.light,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: child,
    ),
  );
}

void main() {
  testWidgets(
    'UI-AUTH-002A merender tepat urutan elemen 1-11, progres 1/2 aktif primary, '
    'tanpa Card, tanpa logo besar, dan tanpa field tambahan terlarang',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_buildTestApp(const RegisterStep1Page()));

      expect(find.byType(Card), findsNothing);
      expect(find.byType(KcFormField), findsNWidgets(3));
      expect(find.byType(KcPrimaryButton), findsOneWidget);
      expect(find.byType(GoogleSignInButton), findsOneWidget);

      // Tidak ada logo besar aplikasi pada Langkah 1
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName.contains('app_logo'),
        ),
        findsNothing,
      );

      // Tidak ada field terlarang (nomor HP, role, NIM, fakultas, universitas)
      for (final forbidden in [
        'Nomor HP',
        'Role',
        'NIM',
        'Fakultas',
        'Universitas',
      ]) {
        expect(find.textContaining(forbidden), findsNothing);
      }

      // Verifikasi warna 2 segmen progres: 1 aktif primary, 2 netral
      final seg1 = tester.widget<Container>(
        find.byKey(const ValueKey<String>('auth-step-segment-1')),
      );
      final seg2 = tester.widget<Container>(
        find.byKey(const ValueKey<String>('auth-step-segment-2')),
      );
      expect(
        (seg1.decoration! as BoxDecoration).color,
        KcTheme.light.colorScheme.primary,
      );
      expect(
        (seg2.decoration! as BoxDecoration).color,
        KcTheme.light.colorScheme.surfaceContainerHighest,
      );

      final orderedFinders = <Finder>[
        find.text('Langkah 1 dari 2'),
        find.byKey(const ValueKey<String>('auth-step-segment-1')),
        find.text('Buat akun'),
        find.text('Isi informasi dasar untuk memulai.'),
        find.text('Nama lengkap'),
        find.text('Email'),
        find.text('Password'),
        find.text('Lanjutkan'),
        find.text('atau'),
        find.text('Lanjutkan dengan Google'),
        find.text('Masuk'),
      ];

      final ys = orderedFinders.map((f) => tester.getTopLeft(f).dy).toList();
      for (var i = 1; i < ys.length; i++) {
        expect(
          ys[i],
          greaterThan(ys[i - 1]),
          reason: 'Elemen urutan ${i + 1} harus berada di bawah elemen $i',
        );
      }

      expect(find.text('Nama lengkap kamu'), findsOneWidget);
      expect(find.text('nama@email.com'), findsOneWidget);
      expect(find.text('Buat password'), findsOneWidget);
      expect(find.text('Sudah punya akun?'), findsOneWidget);
    },
  );

  testWidgets(
    'RegisterStep1Page menangani validasi, submit, kembali, Google, dan link Masuk',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? capturedName;
      String? capturedEmail;
      String? capturedPassword;
      var backCount = 0;
      var googleCount = 0;
      var loginCount = 0;

      await tester.pumpWidget(
        _buildTestApp(
          RegisterStep1Page(
            onBackPressed: () => backCount++,
            onContinue: (name, email, password) {
              capturedName = name;
              capturedEmail = email;
              capturedPassword = password;
            },
            onGooglePressed: () => googleCount++,
            onLoginPressed: () => loginCount++,
          ),
        ),
      );

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Doni Pratama');
      await tester.enterText(fields.at(1), 'salah-format');
      await tester.enterText(fields.at(2), 'sandiRahasia');

      await tester.tap(find.text('Lanjutkan'));
      await tester.pump();

      expect(find.text('Masukkan alamat email yang valid.'), findsOneWidget);
      expect(capturedEmail, isNull);
      // Input lain tetap dipertahankan
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        'Doni Pratama',
      );

      await tester.enterText(fields.at(1), 'doni@kampus.ac.id');
      await tester.tap(find.text('Lanjutkan'));
      await tester.pump();

      expect(capturedName, 'Doni Pratama');
      expect(capturedEmail, 'doni@kampus.ac.id');
      expect(capturedPassword, 'sandiRahasia');

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.tap(find.text('Lanjutkan dengan Google'));
      await tester.tap(find.text('Sudah punya akun?'));
      await tester.pump();
      expect(loginCount, 0);

      await tester.tap(find.text('Masuk'));
      await tester.pump();
      expect(backCount, 1);
      expect(googleCount, 1);
      expect(loginCount, 1);
    },
  );

  testWidgets(
    'RegisterStep1Page lulus Light & Dark mode, lebar 320dp, text scale 1.5x, dan loading anti double-tap',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final scenario in [
        (theme: KcTheme.light, size: const Size(320, 568), scale: 1.0),
        (theme: KcTheme.dark, size: const Size(320, 640), scale: 1.5),
        (theme: KcTheme.dark, size: const Size(1024, 768), scale: 1.0),
      ]) {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1.0;

        var calls = 0;
        await tester.pumpWidget(
          _buildTestApp(
            RegisterStep1Page(
              isLoading: true,
              errorMessage:
                  'Koneksi bermasalah. Periksa internetmu, lalu coba lagi.',
              onContinue: (_, _, _) => calls++,
            ),
            theme: scenario.theme,
            textScale: scenario.scale,
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(FilledButton)).width,
          lessThanOrEqualTo(RegisterStep1Page.maxContentWidth),
        );

        await tester.ensureVisible(find.byType(FilledButton));
        await tester.pump();
        await tester.tap(find.byType(FilledButton));
        await tester.pump();
        expect(calls, 0);
      }
    },
  );
}

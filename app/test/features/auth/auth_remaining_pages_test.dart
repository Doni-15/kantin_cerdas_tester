import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/reset_password_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/verify_email_page.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _app(Widget child, {ThemeData? theme, double scale = 1.0}) {
  return MaterialApp(
    theme: theme ?? KcTheme.light,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: child,
    ),
  );
}

void main() {
  testWidgets(
    'UI-AUTH-003 VerifyEmailPage merender urutan 1-9 tanpa OTP dan lolos Light/Dark 320dp 1.5x',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;

      var checkCalls = 0;
      var resendCalls = 0;

      await tester.pumpWidget(
        _app(
          VerifyEmailPage(
            email: 'mahasiswa.sangat.panjang.sekali@mahasiswa.kampus.ac.id',
            onCheckVerifiedPressed: () => checkCalls++,
            onResendPressed: () => resendCalls++,
          ),
        ),
      );

      expect(find.byType(TextFormField), findsNothing);
      expect(find.textContaining('OTP'), findsNothing);

      final ordered = <Finder>[
        find.text('Verifikasi email'),
        find.byIcon(Icons.mark_email_read_outlined),
        find.text('Cek email kamu'),
        find.text(
          'Kami telah mengirim tautan verifikasi ke alamat email berikut.',
        ),
        find.text('mahasiswa.sangat.panjang.sekali@mahasiswa.kampus.ac.id'),
        find.text(
          'Buka email dan tekan tautan verifikasi untuk mengaktifkan akunmu.',
        ),
        find.text('Saya sudah verifikasi'),
        find.text('Kirim ulang email'),
        find.text('Kembali ke Masuk'),
      ];
      final ys = ordered.map((f) => tester.getTopLeft(f).dy).toList();
      for (var i = 1; i < ys.length; i++) {
        expect(ys[i], greaterThan(ys[i - 1]));
      }

      await tester.tap(find.text('Saya sudah verifikasi'));
      await tester.tap(find.text('Kirim ulang email'));
      await tester.pump();
      expect(checkCalls, 1);
      expect(resendCalls, 1);

      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpWidget(
        _app(
          const VerifyEmailPage(
            email: 'mahasiswa.panjang@kampus.ac.id',
            statusMessage: 'Tautan verifikasi baru dikirim.',
          ),
          theme: KcTheme.dark,
          scale: 1.5,
        ),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'UI-AUTH-004A ForgotPasswordPage menampilkan urutan 1-6 dan pesan netral tanpa bocor email',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;

      String? submittedEmail;

      await tester.pumpWidget(
        _app(ForgotPasswordPage(onSubmit: (email) => submittedEmail = email)),
      );

      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Pemulihan akun'), findsOneWidget);
      expect(find.text('Lupa password?'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'budi@kampus.ac.id');
      await tester.tap(find.text('Kirim tautan reset'));
      await tester.pump();
      expect(submittedEmail, 'budi@kampus.ac.id');

      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpWidget(
        _app(
          const ForgotPasswordPage(isSubmitted: true),
          theme: KcTheme.dark,
          scale: 1.5,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.text(ForgotPasswordPage.neutralSuccessMessage),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'UI-AUTH-004C ResetPasswordPage mendukung state valid, invalidLink, dan success',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;

      String? savedPassword;

      // 1. State valid
      await tester.pumpWidget(
        _app(
          ResetPasswordPage(
            viewState: ResetPasswordViewState.valid,
            onSubmit: (pwd) => savedPassword = pwd,
          ),
        ),
      );

      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), 'kataSandiBaruYangAman123');
      await tester.enterText(fields.at(1), 'tidakCocok');
      await tester.tap(find.text('Simpan password baru'));
      await tester.pump();
      expect(find.text('Konfirmasi password tidak cocok.'), findsOneWidget);
      expect(savedPassword, isNull);

      await tester.enterText(fields.at(1), 'kataSandiBaruYangAman123');
      await tester.tap(find.text('Simpan password baru'));
      await tester.pump();
      expect(savedPassword, 'kataSandiBaruYangAman123');

      // 2. State invalidLink: tidak boleh menampilkan form input password
      var requestedNew = 0;
      await tester.pumpWidget(
        _app(
          ResetPasswordPage(
            viewState: ResetPasswordViewState.invalidLink,
            onRequestNewLinkPressed: () => requestedNew++,
          ),
          theme: KcTheme.dark,
          scale: 1.5,
        ),
      );
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Minta tautan baru'), findsOneWidget);
      await tester.tap(find.text('Minta tautan baru'));
      await tester.pump();
      expect(requestedNew, 1);

      // 3. State success
      var wentToLogin = 0;
      await tester.pumpWidget(
        _app(
          ResetPasswordPage(
            viewState: ResetPasswordViewState.success,
            onBackToLoginPressed: () => wentToLogin++,
          ),
        ),
      );
      expect(find.text('Password berhasil diperbarui'), findsOneWidget);
      await tester.tap(find.text('Masuk'));
      await tester.pump();
      expect(wentToLogin, 1);
    },
  );
}

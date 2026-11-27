import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/auth/presentation/pages/login_page.dart';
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
    'UI-AUTH-001 merender tepat urutan elemen 1-10, tanpa Card pembungkus, '
    'tanpa ikon dekoratif input, dan Lupa password? rata kanan sebelum Masuk',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_buildTestApp(const LoginPage()));

      expect(find.byType(Card), findsNothing);
      expect(find.byType(KcFormField), findsNWidgets(2));
      expect(find.byType(KcPrimaryButton), findsOneWidget);
      expect(find.byType(GoogleSignInButton), findsOneWidget);

      final appLogoFinder = find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == LoginPage.appLogoAssetPath,
      );
      final googleLogoFinder = find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName ==
                GoogleSignInButton.googleLogoAssetPath,
      );

      final headingFinder = find.text('Selamat datang kembali');
      final subtitleFinder = find.text('Masuk ke akunmu');
      final emailLabelFinder = find.text('Email');
      final emailHintFinder = find.text('nama@email.com');
      final passwordLabelFinder = find.text('Password');
      final passwordHintFinder = find.text('Masukkan password');
      final forgotFinder = find.text('Lupa password?');
      final submitFinder = find.text('Masuk');
      final dividerTextFinder = find.text('atau');
      final googleTextFinder = find.text('Lanjutkan dengan Google');
      final footerPromptFinder = find.text('Belum punya akun?');
      final registerFinder = find.text('Daftar');

      for (final finder in [
        appLogoFinder,
        headingFinder,
        subtitleFinder,
        emailLabelFinder,
        emailHintFinder,
        passwordLabelFinder,
        passwordHintFinder,
        forgotFinder,
        submitFinder,
        dividerTextFinder,
        googleLogoFinder,
        googleTextFinder,
        footerPromptFinder,
        registerFinder,
      ]) {
        expect(finder, findsOneWidget);
      }

      // Tidak ada prefixIcon dekoratif pada kedua KcFormField
      final formFields = tester
          .widgetList<KcFormField>(find.byType(KcFormField))
          .toList();
      expect(formFields[0].prefixIcon, isNull);
      expect(formFields[1].prefixIcon, isNull);
      expect(formFields[1].obscureText, isTrue);

      // Verifikasi urutan vertikal ketat 1 -> 10
      final orderedYs = <double>[
        tester.getTopLeft(appLogoFinder).dy,
        tester.getTopLeft(headingFinder).dy,
        tester.getTopLeft(subtitleFinder).dy,
        tester.getTopLeft(emailLabelFinder).dy,
        tester.getTopLeft(passwordLabelFinder).dy,
        tester.getTopLeft(forgotFinder).dy,
        tester.getTopLeft(submitFinder).dy,
        tester.getTopLeft(dividerTextFinder).dy,
        tester.getTopLeft(googleTextFinder).dy,
        tester.getTopLeft(registerFinder).dy,
      ];
      for (var i = 1; i < orderedYs.length; i++) {
        expect(
          orderedYs[i],
          greaterThan(orderedYs[i - 1]),
          reason: 'Elemen urutan ${i + 1} harus berada di bawah elemen $i',
        );
      }

      // Verifikasi "Lupa password?" rata kanan di bawah field Password & >= 48dp
      final passwordRect = tester.getRect(find.byType(KcFormField).last);
      final forgotButtonFinder = find.ancestor(
        of: forgotFinder,
        matching: find.byType(TextButton),
      );
      final forgotRect = tester.getRect(forgotButtonFinder);
      expect(forgotRect.center.dx, greaterThan(passwordRect.center.dx));
      expect(
        forgotRect.height,
        greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
      );
    },
  );

  testWidgets(
    'Validasi form, submit, toggle mata, Lupa password?, Google, dan hanya Daftar yang aktif',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? submittedEmail;
      String? submittedPassword;
      var forgotCount = 0;
      var googleCount = 0;
      var registerCount = 0;

      await tester.pumpWidget(
        _buildTestApp(
          LoginPage(
            onSubmit: (email, password) {
              submittedEmail = email;
              submittedPassword = password;
            },
            onForgotPasswordPressed: () => forgotCount++,
            onGooglePressed: () => googleCount++,
            onRegisterPressed: () => registerCount++,
          ),
        ),
      );

      // Input email tidak valid tidak dihapus saat validasi gagal
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'email-salah');
      await tester.enterText(fields.at(1), 'rahasia123');
      await tester.tap(find.text('Masuk'));
      await tester.pump();

      expect(find.text('Masukkan alamat email yang valid.'), findsOneWidget);
      expect(submittedEmail, isNull);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        'email-salah',
      );

      // Toggle eye tidak menghapus isi password
      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      expect(
        tester.widget<EditableText>(find.byType(EditableText).last).obscureText,
        isFalse,
      );
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).last)
            .controller
            .text,
        'rahasia123',
      );

      // Submit valid
      await tester.enterText(fields.at(0), '  budi@kampus.ac.id ');
      await tester.tap(find.text('Masuk'));
      await tester.pump();
      expect(submittedEmail, 'budi@kampus.ac.id');
      expect(submittedPassword, 'rahasia123');

      // Link "Lupa password?" dan tombol Google
      await tester.tap(find.text('Lupa password?'));
      await tester.tap(find.text('Lanjutkan dengan Google'));
      await tester.pump();
      expect(forgotCount, 1);
      expect(googleCount, 1);

      // Hanya "Daftar" yang menjadi link aktif, bukan teks "Belum punya akun?"
      await tester.tap(find.text('Belum punya akun?'));
      await tester.pump();
      expect(registerCount, 0);

      await tester.tap(find.text('Daftar'));
      await tester.pump();
      expect(registerCount, 1);
    },
  );

  testWidgets(
    'L03: Error umum inline tampil setelah Lupa password? dan sebelum Masuk',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const errText =
          'Email atau password tidak sesuai. Periksa kembali dan coba lagi.';

      await tester.pumpWidget(
        _buildTestApp(const LoginPage(errorMessage: errText)),
      );

      expect(find.text(errText), findsOneWidget);
      final forgotY = tester.getTopLeft(find.text('Lupa password?')).dy;
      final errorY = tester.getTopLeft(find.text(errText)).dy;
      final submitY = tester.getTopLeft(find.text('Masuk')).dy;

      expect(errorY, greaterThan(forgotY));
      expect(submitY, greaterThan(errorY));
    },
  );

  testWidgets(
    'L05: State isLoading menampilkan Sedang masuk... dan mencegah double-tap',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var submitCalls = 0;
      var googleCalls = 0;

      await tester.pumpWidget(
        _buildTestApp(
          LoginPage(
            initialEmail: 'budi@kampus.ac.id',
            isLoading: true,
            onSubmit: (_, _) => submitCalls++,
            onGooglePressed: () => googleCalls++,
          ),
        ),
      );

      expect(find.text('Sedang masuk...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.tap(find.byType(FilledButton));
      await tester.tap(find.byType(FilledButton));
      await tester.tap(find.byType(OutlinedButton));
      await tester.pump();

      expect(submitCalls, 0);
      expect(googleCalls, 0);
    },
  );

  testWidgets(
    'L01, L02, G01, G02, G04: Lolos Light & Dark mode, layar sempit 320dp, '
    'text scale 1.5x, dan lebar form tablet <= 420dp',
    (WidgetTester tester) async {
      final scenarios =
          <({String name, ThemeData theme, Size size, double scale})>[
            (
              name: '320dp Light',
              theme: KcTheme.light,
              size: const Size(320, 568),
              scale: 1.0,
            ),
            (
              name: '320dp Dark + text scale 1.5x',
              theme: KcTheme.dark,
              size: const Size(320, 640),
              scale: 1.5,
            ),
            (
              name: 'Landscape pendek Light',
              theme: KcTheme.light,
              size: const Size(640, 320),
              scale: 1.0,
            ),
            (
              name: 'Tablet lebar Dark',
              theme: KcTheme.dark,
              size: const Size(1024, 768),
              scale: 1.0,
            ),
          ];

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final s in scenarios) {
        tester.view.physicalSize = s.size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          _buildTestApp(
            const LoginPage(
              errorMessage:
                  'Koneksi bermasalah. Periksa internetmu, lalu coba lagi.',
            ),
            theme: s.theme,
            textScale: s.scale,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: s.name);

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(
          scaffold.backgroundColor,
          s.theme.colorScheme.surface,
          reason: '${s.name}: background harus memakai colorScheme.surface',
        );

        // Pastikan tombol Masuk berada dalam batas maxWidth ~420dp
        final buttonWidth = tester.getSize(find.byType(FilledButton)).width;
        expect(
          buttonWidth,
          lessThanOrEqualTo(LoginPage.maxContentWidth),
          reason: '${s.name}: lebar form tidak boleh melebihi 420dp',
        );
      }
    },
  );
}

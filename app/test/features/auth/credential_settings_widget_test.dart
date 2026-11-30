import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/admin/presentation/pages/admin_account_page.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/edit_profile_settings_page.dart';
import 'package:kantin_cerdas/shared/widgets/kc_credential_actions.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

AuthAccountDto _account(
  KcAccountRole role, {
  bool canManageCredentials = true,
}) => AuthAccountDto(
  id: 'qa-account',
  email: 'qa@example.test',
  displayName: 'Akun QA',
  role: role,
  hasPhoto: false,
  canManageCredentials: canManageCredentials,
  profileComplete: true,
);

Widget _settings({
  KcAccountRole role = KcAccountRole.customer,
  bool canManageCredentials = true,
  KcChangeCredential? onChangeEmail,
  KcChangeCredential? onChangePassword,
}) {
  final account = _account(role, canManageCredentials: canManageCredentials);
  return MaterialApp(
    theme: KcTheme.light,
    home: role == KcAccountRole.admin
        ? AdminAccountPage(
            account: account,
            themeMode: ThemeMode.system,
            onThemeModeChanged: (_) {},
            onLogout: () {},
            onRequestPasswordReset: () {},
            onChangeEmail: onChangeEmail,
            onChangePassword: onChangePassword,
          )
        : EditProfileSettingsPage(
            account: account,
            themeMode: ThemeMode.system,
            initialSection: ProfileSettingsSection.settings,
            onThemeModeChanged: (_) {},
            onRequestPasswordReset: () {},
            onChangeEmail: onChangeEmail,
            onChangePassword: onChangePassword,
          ),
  );
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
}

void main() {
  testWidgets('Email baru meminta password dan menunggu penerimaan server', (
    tester,
  ) async {
    final response = Completer<String?>();
    final requests = <(String, String)>[];
    await tester.pumpWidget(
      _settings(
        role: KcAccountRole.owner,
        onChangeEmail: (current, next) {
          requests.add((current, next));
          return response.future;
        },
      ),
    );
    expect(find.text('Atur Ulang Password'), findsOneWidget);
    await _tapVisible(
      tester,
      find.widgetWithText(OutlinedButton, 'Ubah Email Login'),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));
    expect(
      tester.widget<EditableText>(find.byType(EditableText).first).obscureText,
      isTrue,
    );
    await tester.enterText(fields.at(1), ' qa-new@example.test ');
    await _tapVisible(tester, find.text('Kirim Permintaan'));
    await tester.pumpAndSettle();
    expect(find.text('Password saat ini wajib diisi.'), findsOneWidget);
    expect(requests, isEmpty);

    await tester.enterText(fields.first, 'fixture-current');
    await _tapVisible(tester, find.text('Kirim Permintaan'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(requests, [('fixture-current', 'qa-new@example.test')]);
    expect(find.text('Memproses...'), findsOneWidget);
    expect(find.textContaining('Permintaan diterima.'), findsNothing);

    response.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('Memproses...'), findsNothing);
    expect(
      find.textContaining('Periksa email lama dan email baru'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Form password Admin memeriksa konfirmasi dan mempertahankan input saat gagal',
    (tester) async {
      final requests = <(String, String)>[];
      await tester.pumpWidget(
        _settings(
          role: KcAccountRole.admin,
          onChangePassword: (current, next) async {
            requests.add((current, next));
            return 'Perubahan password ditolak.';
          },
        ),
      );
      await _tapVisible(
        tester,
        find.widgetWithText(OutlinedButton, 'Ubah Password'),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'fixture-current');
      await tester.enterText(fields.at(1), 'fixture-new-password');
      await tester.enterText(fields.at(2), 'beda');
      await _tapVisible(tester, find.text('Simpan Password'));
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi password tidak cocok.'), findsOneWidget);
      expect(requests, isEmpty);

      await tester.enterText(fields.at(2), 'fixture-new-password');
      await _tapVisible(tester, find.text('Simpan Password'));
      await tester.pumpAndSettle();
      expect(requests, [('fixture-current', 'fixture-new-password')]);
      expect(find.text('Perubahan password ditolak.'), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        'fixture-current',
      );
      await _tapVisible(tester, find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
    },
  );

  testWidgets('Pengaturan Google-only menyembunyikan semua aksi kredensial', (
    tester,
  ) async {
    for (final role in [KcAccountRole.customer, KcAccountRole.admin]) {
      await tester.pumpWidget(
        _settings(
          role: role,
          canManageCredentials: false,
          onChangeEmail: (_, _) async => null,
          onChangePassword: (_, _) async => null,
        ),
      );
      expect(find.text('Ubah Email Login'), findsNothing);
      expect(find.text('Ubah Password'), findsNothing);
      expect(find.text('Atur Ulang Password'), findsNothing);
      expect(find.textContaining('terhubung dengan Google'), findsOneWidget);
    }
  });
}

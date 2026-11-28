import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/auth_flow_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/login_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/register_step2_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/verify_email_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/widgets/account_inactive_sheet.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

typedef _StubHandler =
    KcHttpResponse Function(
      String method,
      Uri uri,
      Map<String, String> headers,
      Uint8List? body,
    );

class _FakeTransport implements KcHttpTransport {
  _FakeTransport(this._handler);

  final _StubHandler _handler;
  final List<({String method, String path, Map<String, String> headers})>
  calls = [];

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  }) async {
    calls.add((method: method, path: uri.path, headers: headers));
    return _handler(method, uri, headers, body);
  }

  @override
  void close() {}
}

KcHttpResponse _jsonOk(Object? data, {int statusCode = 200}) {
  return KcHttpResponse(
    statusCode: statusCode,
    headers: const {'content-type': 'application/json'},
    bodyBytes: Uint8List.fromList(
      utf8.encode(jsonEncode({'success': true, 'data': data})),
    ),
  );
}

KcHttpResponse _jsonErr(
  int statusCode,
  String code,
  String message, {
  String? reason,
}) {
  return KcHttpResponse(
    statusCode: statusCode,
    headers: const {'content-type': 'application/json'},
    bodyBytes: Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'success': false,
          'error': {'code': code, 'message': message, 'reason': ?reason},
        }),
      ),
    ),
  );
}

Map<String, Object?> _sessionJson({
  String role = 'customer',
  bool hasPhoto = true,
  bool profileComplete = true,
  String? googlePhoto,
}) {
  return {
    'access_token': 'jwt-access-token',
    'refresh_token': 'jwt-refresh-token',
    'expires_at': DateTime.utc(2027, 1, 1).toIso8601String(),
    'account': {
      'id': 'user-1',
      'email': 'budi@kampus.ac.id',
      'role': role,
      'display_name': 'Budi',
      'suggested_name': 'Budi',
      'has_photo': hasPhoto,
      'google_photo': googlePhoto,
      'can_manage_credentials': true,
      'profile_complete': profileComplete,
    },
  };
}

void main() {
  test(
    'Login mengambil role otoritatif dari backend, menyimpan token, dan logout menghapus sesi',
    () async {
      final storage = InMemoryKcSessionStorage();
      final transport = _FakeTransport((method, uri, headers, body) {
        if (method == 'POST' && uri.path == '/v1/auth/login') {
          return _jsonOk(_sessionJson(role: 'owner'));
        }
        if (method == 'POST' && uri.path == '/v1/auth/logout') {
          return _jsonOk(null);
        }
        return _jsonErr(404, 'ROUTE_NOT_FOUND', 'Not found');
      });

      final container = ProviderContainer(
        overrides: [
          kcAppConfigProvider.overrideWithValue(
            const KcAppConfig(
              apiBaseUrl: 'http://127.0.0.1:8080',
              supabaseUrl: 'https://demo.supabase.co',
              authGoogleEnabled: false,
            ),
          ),
          kcHttpTransportProvider.overrideWithValue(transport),
          kcSessionStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(authControllerProvider.notifier);
      await ctrl.login(
        email: 'budi@kampus.ac.id',
        password: 'passwordBenar123',
      );

      final loggedIn = container.read(authControllerProvider);
      expect(loggedIn.isAuthenticated, isTrue);
      expect(loggedIn.verifiedRole, KcAccountRole.owner);
      expect((await storage.read())?.accessToken, 'jwt-access-token');

      await ctrl.logout();
      final loggedOut = container.read(authControllerProvider);
      expect(loggedOut.isAuthenticated, isFalse);
      expect(loggedOut.screen, AuthScreen.login);
      expect(loggedOut.account, isNull);
      expect(await storage.read(), isNull);
    },
  );

  test(
    'Register -> VerifyEmail (tidak flip lokal) -> verifyEmailLink -> upload foto wajib -> authenticated',
    () async {
      final storage = InMemoryKcSessionStorage();
      var photoUploaded = false;

      final transport = _FakeTransport((method, uri, headers, body) {
        if (method == 'POST' && uri.path == '/v1/auth/register') {
          return _jsonOk({'next': 'verify_email'}, statusCode: 202);
        }
        if (method == 'POST' && uri.path == '/v1/auth/verify-email/link') {
          return _jsonOk(_sessionJson(hasPhoto: false, profileComplete: false));
        }
        if (method == 'PUT' && uri.path == '/v1/auth/profile/photo') {
          photoUploaded = true;
          return KcHttpResponse(
            statusCode: 200,
            headers: const {'content-type': 'image/jpeg'},
            bodyBytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
          );
        }
        if (method == 'GET' && uri.path == '/v1/auth/me') {
          return _jsonOk(
            _sessionJson(
              hasPhoto: photoUploaded,
              profileComplete: photoUploaded,
            )['account'],
          );
        }
        return _jsonErr(404, 'ROUTE_NOT_FOUND', 'Not found');
      });

      final container = ProviderContainer(
        overrides: [
          kcHttpTransportProvider.overrideWithValue(transport),
          kcSessionStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(authControllerProvider.notifier);
      await ctrl.registerWithEmail(
        fullName: 'Budi',
        email: 'budi@kampus.ac.id',
        password: 'passwordSangatAman12345',
      );
      expect(
        container.read(authControllerProvider).screen,
        AuthScreen.verifyEmail,
      );

      // Menekan "Saya sudah verifikasi" sebelum ada sesi tidak boleh memalsukan verified
      await ctrl.checkEmailVerificationStatus();
      expect(
        container.read(authControllerProvider).screen,
        AuthScreen.verifyEmail,
      );
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);

      // Tautan verifikasi valid -> profil belum ada foto -> masuk Langkah 2
      ctrl.openVerificationLink('a' * 40);
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
      await ctrl.checkEmailVerificationStatus();
      expect(
        container.read(authControllerProvider).screen,
        AuthScreen.registerStep2,
      );

      // Tanpa foto, completeProfileSetup gagal
      await ctrl.completeProfileSetup();
      expect(
        container.read(authControllerProvider).screen,
        AuthScreen.registerStep2,
      );
      expect(container.read(authControllerProvider).errorMessage, isNotNull);

      // Pilih foto lalu selesaikan -> upload + /auth/me -> authenticated
      ctrl.selectLocalProfilePhoto(
        bytes: Uint8List.fromList([1, 2, 3]),
        mimeType: 'image/jpeg',
      );
      await ctrl.completeProfileSetup();
      expect(container.read(authControllerProvider).isAuthenticated, isTrue);
      expect(
        container.read(authControllerProvider).verifiedRole,
        KcAccountRole.customer,
      );
    },
  );

  test(
    'Google PKCE exchange dan Forgot/Reset Password (valid vs invalidLink) sesuai kontrak backend',
    () async {
      final storage = InMemoryKcSessionStorage();
      var failCheckOnce = true;
      final transport = _FakeTransport((method, uri, headers, body) {
        if (method == 'POST' && uri.path == '/v1/auth/google/exchange') {
          return _jsonOk(
            _sessionJson(
              role: 'customer',
              hasPhoto: false,
              profileComplete: false,
              googlePhoto: 'https://lh3.googleusercontent.com/photo.jpg',
            ),
          );
        }
        if (method == 'POST' && uri.path == '/v1/auth/password-reset') {
          return _jsonOk({'next': 'check_email'}, statusCode: 202);
        }
        if (method == 'POST' && uri.path == '/v1/auth/password-reset/check') {
          final parsed = jsonDecode(utf8.decode(body!)) as Map;
          if (failCheckOnce &&
              parsed['token_hash'] == 'valid-token-hash-12345678901234567890') {
            failCheckOnce = false;
            return _jsonErr(503, 'AUTH_UNAVAILABLE', 'Coba lagi.');
          }
          if (parsed['token_hash'] == 'valid-token-hash-12345678901234567890') {
            return _jsonOk(null);
          }
          return _jsonErr(400, 'INVALID_CODE', 'Kode salah atau kedaluwarsa.');
        }
        if (method == 'POST' && uri.path == '/v1/auth/password-reset/confirm') {
          return _jsonOk(null);
        }
        return _jsonErr(404, 'ROUTE_NOT_FOUND', 'Not found');
      });

      final container = ProviderContainer(
        overrides: [
          kcAppConfigProvider.overrideWithValue(
            const KcAppConfig(
              apiBaseUrl: 'http://127.0.0.1:8080',
              supabaseUrl: 'https://demo.supabase.co',
              authGoogleEnabled: true,
            ),
          ),
          kcHttpTransportProvider.overrideWithValue(transport),
          kcSessionStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(authControllerProvider.notifier);

      await ctrl.exchangeGooglePkce(
        code: 'oauth-code-123',
        codeVerifier: 'v' * 48,
      );
      final afterGoogle = container.read(authControllerProvider);
      expect(afterGoogle.screen, AuthScreen.registerStep2);
      expect(afterGoogle.usingGoogleDefaultPhoto, isTrue);

      await ctrl.requestPasswordReset('budi@kampus.ac.id');
      expect(
        container.read(authControllerProvider).forgotPasswordSubmitted,
        isTrue,
      );

      await ctrl.openPasswordResetLink('expired-token-hash-12345678901234567');
      expect(
        container.read(authControllerProvider).resetPasswordViewState,
        ResetPasswordViewState.invalidLink,
      );

      await ctrl.openPasswordResetLink('valid-token-hash-12345678901234567890');
      expect(
        container.read(authControllerProvider).resetPasswordViewState,
        ResetPasswordViewState.checkFailed,
      );
      await ctrl.retryPasswordResetLink();
      expect(
        container.read(authControllerProvider).resetPasswordViewState,
        ResetPasswordViewState.valid,
      );

      await ctrl.confirmPasswordReset('kataSandiBaruSangatAman999');
      expect(
        container.read(authControllerProvider).resetPasswordViewState,
        ResetPasswordViewState.success,
      );
    },
  );

  testWidgets(
    'AuthFlowPage menyambungkan LoginPage, VerifyEmailPage, dan RegisterStep2Page via Riverpod',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = InMemoryKcSessionStorage();
      final transport = _FakeTransport((method, uri, headers, body) {
        if (method == 'POST' && uri.path == '/v1/auth/login') {
          return _jsonErr(
            403,
            'EMAIL_NOT_VERIFIED',
            'Verifikasi email untuk melanjutkan.',
          );
        }
        return _jsonOk(_sessionJson(hasPhoto: false, profileComplete: false));
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            kcSessionStorageProvider.overrideWithValue(storage),
          ],
          child: MaterialApp(
            theme: KcTheme.light,
            darkTheme: KcTheme.dark,
            home: const AuthFlowPage(),
          ),
        ),
      );

      expect(find.byType(LoginPage), findsOneWidget);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'budi@kampus.ac.id');
      await tester.enterText(fields.at(1), 'passwordRahasia');
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();

      // EMAIL_NOT_VERIFIED otomatis mengarahkan ke VerifyEmailPage
      expect(find.byType(VerifyEmailPage), findsOneWidget);
      expect(find.text('budi@kampus.ac.id'), findsOneWidget);
      expect(find.byType(RegisterStep2Page), findsNothing);
    },
  );

  testWidgets(
    'ACCOUNT_INACTIVE memunculkan bottom sheet Akun Dinonaktifkan + alasan, tidak menampilkan pesan kredensial salah, dan menjaga email saat ditutup',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? currentReason = 'Pelanggaran tata tertib kantin kampus.';
      final storage = InMemoryKcSessionStorage();
      final transport = _FakeTransport((method, uri, headers, body) {
        if (method == 'POST' && uri.path == '/v1/auth/login') {
          return _jsonErr(
            403,
            'ACCOUNT_INACTIVE',
            'Akun ini sedang dinonaktifkan dan tidak dapat digunakan untuk masuk.',
            reason: currentReason,
          );
        }
        return _jsonErr(404, 'ROUTE_NOT_FOUND', 'Not found');
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            kcSessionStorageProvider.overrideWithValue(storage),
          ],
          child: MaterialApp(
            theme: KcTheme.light,
            darkTheme: KcTheme.dark,
            home: const AuthFlowPage(),
          ),
        ),
      );

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'nonaktif@kampus.ac.id');
      await tester.enterText(fields.at(1), 'passwordBenar123');
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();

      // Sheet muncul dengan judul, pesan utama, alasan, dan tombol Mengerti >= 48dp
      expect(find.byType(AccountInactiveSheet), findsOneWidget);
      expect(find.text('Akun Dinonaktifkan'), findsOneWidget);
      expect(
        find.text(
          'Akun ini sedang dinonaktifkan dan tidak dapat digunakan untuk masuk.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Alasan: Pelanggaran tata tertib kantin kampus.'),
        findsOneWidget,
      );
      expect(find.text('Mengerti'), findsOneWidget);
      expect(
        find.textContaining('Email atau password tidak sesuai'),
        findsNothing,
      );

      final acknowledgeButton = find.ancestor(
        of: find.text('Mengerti'),
        matching: find.byType(FilledButton),
      );
      expect(
        tester.getSize(acknowledgeButton).height,
        greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
      );

      // Tutup sheet -> kembali ke LoginPage dengan input email tetap terjaga
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountInactiveSheet), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        'nonaktif@kampus.ac.id',
      );

      // Submit ulang tanpa alasan -> sheet muncul kembali tanpa blok Alasan:
      currentReason = null;
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountInactiveSheet), findsOneWidget);
      expect(find.text('Akun Dinonaktifkan'), findsOneWidget);
      expect(find.textContaining('Alasan:'), findsNothing);

      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountInactiveSheet), findsNothing);
    },
  );

  testWidgets(
    'AccountInactiveSheet merender rapi di Light & Dark mode serta layar sempit 320dp text scale 1.5x',
    (WidgetTester tester) async {
      final scenarios =
          <({String name, ThemeData theme, Size size, double scale})>[
            (
              name: 'Light 320dp',
              theme: KcTheme.light,
              size: const Size(320, 568),
              scale: 1.0,
            ),
            (
              name: 'Dark 320dp + text scale 1.5x',
              theme: KcTheme.dark,
              size: const Size(320, 640),
              scale: 1.5,
            ),
          ];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final s in scenarios) {
        tester.view.physicalSize = s.size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: s.theme,
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(s.scale)),
              child: const Scaffold(
                body: AccountInactiveSheet(
                  reason: 'Akun melanggar ketentuan penggunaan aplikasi.',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: s.name);
        expect(find.text('Akun Dinonaktifkan'), findsOneWidget);
        expect(
          find.text('Alasan: Akun melanggar ketentuan penggunaan aplikasi.'),
          findsOneWidget,
        );
        expect(find.text('Mengerti'), findsOneWidget);
      }
    },
  );
}

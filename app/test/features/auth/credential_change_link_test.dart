import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kantin_cerdas/app/app_bootstrap_controller.dart';
import 'package:kantin_cerdas/app/kantin_cerdas_app.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/login_page.dart';
import 'package:kantin_cerdas/shared/widgets/kc_credential_actions.dart';

class _Request {
  _Request(this.method, this.path, this.bearer, this.body);

  final String method;
  final String path;
  final String? bearer;
  final Map<String, Object?>? body;
}

class _Transport implements KcHttpTransport {
  _Transport(this.handler);

  final FutureOr<KcHttpResponse> Function(_Request) handler;
  final requests = <_Request>[];

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    required Duration timeout,
    Uint8List? body,
  }) async {
    final request = _Request(
      method,
      uri.path,
      headers['authorization'],
      body == null
          ? null
          : Map<String, Object?>.from(jsonDecode(utf8.decode(body)) as Map),
    );
    requests.add(request);
    return handler(request);
  }

  @override
  void close() {}
}

KcHttpResponse _response(Object? data, {int status = 200, String? error}) =>
    KcHttpResponse(
      statusCode: status,
      headers: const {},
      bodyBytes: Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'success': error == null,
            if (error == null) 'data': data,
            if (error != null) 'error': {'code': error},
          }),
        ),
      ),
    );

Map<String, Object?> _account({
  String id = 'account-qa',
  String email = 'lama@example.test',
  bool canManageCredentials = true,
}) => {
  'id': id,
  'email': email,
  'role': 'customer',
  'display_name': 'Akun QA',
  'profile_complete': true,
  'has_photo': false,
  'can_manage_credentials': canManageCredentials,
};

KcHttpResponse _session(Map<String, Object?> account) => _response({
  'access_token': 'qa-access',
  'refresh_token': 'qa-refresh',
  'expires_at': DateTime.now()
      .toUtc()
      .add(const Duration(hours: 2))
      .toIso8601String(),
  'account': account,
});

Future<void> _login(AuthController auth) =>
    auth.login(email: 'lama@example.test', password: 'PasswordSyntetis1!');

void main() {
  const host = 'auth.example.test';
  const token = 'abcdefghijklmnopqrstuvwxyz0123456789';

  test(
    'QC-005 membuka perubahan email hanya pada origin HTTPS yang dikonfigurasi',
    () {
      final intent = parseAppDeepLink(
        Uri.parse('https://$host/auth/change-email?token_hash=$token'),
        emailHost: host,
      );
      expect(intent?.type.name, 'emailChange');
      expect(intent?.tokenHash, token);

      for (final url in [
        'http://$host/auth/change-email?token_hash=$token',
        'https://other.example.test/auth/change-email?token_hash=$token',
        'https://$host:8443/auth/change-email?token_hash=$token',
        'https://user@$host/auth/change-email?token_hash=$token',
        'https://$host/change-email?token_hash=$token',
        'id.kantincerdas.oauth://auth/change-email?token_hash=$token',
      ]) {
        expect(parseAppDeepLink(Uri.parse(url), emailHost: host), isNull);
      }
    },
  );

  test('QC-005 menolak token perubahan email invalid dan parameter ganda', () {
    for (final suffix in [
      '',
      '?token_hash=pendek',
      '?token_hash=$token&token_hash=$token',
      '?token_hash=%20$token',
      '?token_hash=%FF',
      '?token_hash=$token#ignored',
    ]) {
      final intent = parseAppDeepLink(
        Uri.parse('https://$host/auth/change-email$suffix'),
        emailHost: host,
      );
      expect(intent?.type.name, 'emailChange');
      expect(intent?.tokenHash, isNull);
    }
  });
  test(
    'QC-005 memakai kontrak Shelf dan email berubah hanya setelah backend mengembalikan akun baru',
    () async {
      var confirmCount = 0;
      final transport = _Transport((request) {
        if (request.path == '/v1/auth/account/email/confirm') {
          confirmCount++;
          return _response(null);
        }
        return switch (request.path) {
          '/v1/auth/login' => _session(_account()),
          '/v1/auth/account/email' => _response({
            'next': 'check_email',
          }, status: 202),
          '/v1/auth/account/password' => _response(null),
          '/v1/auth/me' => _response(
            _account(
              email: confirmCount == 1
                  ? 'lama@example.test'
                  : 'baru@example.test',
            ),
          ),
          _ => throw StateError('Unexpected path'),
        };
      });
      final storage = InMemoryKcSessionStorage();
      final container = ProviderContainer(
        overrides: [
          kcHttpTransportProvider.overrideWithValue(transport),
          kcSessionStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);
      final auth = container.read(authControllerProvider.notifier);
      await _login(auth);
      expect(
        await auth.changeAccountEmail(
          'PasswordSaatIni!',
          ' baru@example.test ',
        ),
        isNull,
      );
      expect(
        await auth.changeAccountPassword(
          'PasswordSaatIni!',
          'PasswordBaruUji123!',
        ),
        isNull,
      );
      expect(
        container.read(authControllerProvider).account?.email,
        'lama@example.test',
      );
      expect(await auth.confirmAccountEmailChange(token), isNull);
      expect(
        container.read(authControllerProvider).account?.email,
        'lama@example.test',
      );
      expect(await auth.confirmAccountEmailChange('x$token'), isNull);
      final state = container.read(authControllerProvider);
      expect(state.account?.email, 'baru@example.test');
      expect(state.account?.id, 'account-qa');
      expect(state.session?.accessToken, 'qa-access');
      expect((await storage.read())?.refreshToken, 'qa-refresh');
      expect(
        transport.requests.map((request) => (request.method, request.path)),
        [
          ('POST', '/v1/auth/login'),
          ('POST', '/v1/auth/account/email'),
          ('POST', '/v1/auth/account/password'),
          ('POST', '/v1/auth/account/email/confirm'),
          ('GET', '/v1/auth/me'),
          ('POST', '/v1/auth/account/email/confirm'),
          ('GET', '/v1/auth/me'),
        ],
      );
      expect(transport.requests[1].body, {
        'password': 'PasswordSaatIni!',
        'email': 'baru@example.test',
      });
      expect(transport.requests[2].body, {
        'password': 'PasswordSaatIni!',
        'new_password': 'PasswordBaruUji123!',
      });
      expect(transport.requests[1].bearer, 'Bearer qa-access');
      expect(transport.requests[2].bearer, 'Bearer qa-access');
      for (final (index, expectedToken) in [(3, token), (5, 'x$token')]) {
        expect(transport.requests[index].bearer, isNull);
        expect(transport.requests[index].body, {'token_hash': expectedToken});
      }
    },
  );

  test(
    'QC-005 salah password tidak mengulang mutasi atau mengakhiri sesi, Google-only tidak mengirim request',
    () async {
      for (final canManage in [true, false]) {
        final transport = _Transport((request) {
          return switch (request.path) {
            '/v1/auth/login' => _session(
              _account(canManageCredentials: canManage),
            ),
            '/v1/auth/account/password' => _response(
              null,
              status: 401,
              error: 'INVALID_CREDENTIALS',
            ),
            _ => throw StateError('Unexpected path'),
          };
        });
        final container = ProviderContainer(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            kcSessionStorageProvider.overrideWithValue(
              InMemoryKcSessionStorage(),
            ),
          ],
        );
        addTearDown(container.dispose);
        final auth = container.read(authControllerProvider.notifier);
        await _login(auth);
        expect(
          await auth.changeAccountPassword(
            'PasswordSalah!',
            'PasswordBaruUji123!',
          ),
          contains(
            canManage ? 'saat ini tidak cocok' : 'dikelola melalui Google',
          ),
        );
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);
        expect(transport.requests.map((request) => request.path), [
          '/v1/auth/login',
          if (canManage) '/v1/auth/account/password',
        ]);
      }
    },
  );

  test(
    'QC-005 completion setelah logout tidak mengubah state sesi atau mengulangi aksi',
    () async {
      final confirmation = Completer<KcHttpResponse>();
      final transport = _Transport((request) {
        return switch (request.path) {
          '/v1/auth/login' => _session(_account()),
          '/v1/auth/account/email/confirm' => confirmation.future,
          _ => throw StateError('Unexpected path'),
        };
      });
      final storage = InMemoryKcSessionStorage();
      final container = ProviderContainer(
        overrides: [
          kcHttpTransportProvider.overrideWithValue(transport),
          kcSessionStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);
      final auth = container.read(authControllerProvider.notifier);
      await _login(auth);
      final pending = auth.confirmAccountEmailChange(token);
      expect(await auth.confirmAccountEmailChange(token), isNotNull);
      await auth.forceSessionExpired();
      confirmation.complete(_response(null));
      expect(await pending, isNotNull);
      expect(container.read(authControllerProvider).account, isNull);
      expect(await storage.read(), isNull);
      expect(transport.requests.map((request) => request.path), [
        '/v1/auth/login',
        '/v1/auth/account/email/confirm',
      ]);
    },
  );

  for (final (linkToken, confirm) in [
    (token, false),
    (token, true),
    ('%FF', false),
  ]) {
    final malformed = linkToken != token;
    testWidgets(
      malformed
          ? 'QC-005 tautan rusak saat cold start memuat login tanpa POST'
          : 'QC-005 tautan cold start meminta persetujuan sebelum POST ($confirm)',
      (tester) async {
        final transport = _Transport((request) {
          expect(request.path, '/v1/auth/account/email/confirm');
          expect(request.bearer, isNull);
          return _response(null);
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              kcAppConfigProvider.overrideWithValue(
                const KcAppConfig(
                  apiBaseUrl: 'http://127.0.0.1:8000',
                  supabaseUrl: '',
                  authGoogleEnabled: false,
                  authEmailLinkHost: host,
                ),
              ),
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(
                InMemoryKcSessionStorage(),
              ),
              kcBootstrapConfigProvider.overrideWithValue(
                const KcBootstrapConfig(minimumDisplayDuration: Duration.zero),
              ),
            ],
            child: KantinCerdasApp(
              initialDeepLink: Uri.parse(
                'https://$host/auth/change-email?token_hash=$linkToken',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsOneWidget);
        if (malformed) {
          expect(
            find.text('Tautan perubahan email tidak valid.'),
            findsOneWidget,
          );
          expect(find.text('Konfirmasi perubahan email?'), findsNothing);
          expect(transport.requests, isEmpty);
          return;
        }
        expect(find.text('Konfirmasi perubahan email?'), findsOneWidget);
        expect(transport.requests, isEmpty);
        await tester.tap(find.text(confirm ? 'Konfirmasi Email' : 'Batal'));
        await tester.pumpAndSettle();
        expect(transport.requests, hasLength(confirm ? 1 : 0));
        expect(find.byType(LoginPage), findsOneWidget);
        if (confirm) {
          expect(find.textContaining('Konfirmasi diterima.'), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'QC-005 password editor validates, masks and preserves input after failure',
    (tester) async {
      final requests = <(String, String)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: KcCredentialActions(
              onChangePassword: (current, next) async {
                requests.add((current, next));
                return requests.length == 1
                    ? 'Kata sandi saat ini tidak cocok.'
                    : null;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ubah Password'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(3));
      expect(
        tester
            .widgetList<TextField>(fields)
            .every((field) => field.obscureText),
        isTrue,
      );
      await tester.enterText(fields.at(0), 'current pass');
      await tester.enterText(fields.at(1), 'short');
      await tester.enterText(fields.at(2), 'short');
      final submit = find.text('Simpan Password');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.text('Gunakan password minimal 15 karakter.'),
        findsOneWidget,
      );
      expect(requests, isEmpty);

      const password = 'longer password#42';
      await tester.enterText(fields.at(1), password);
      await tester.enterText(fields.at(2), password);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Kata sandi saat ini tidak cocok.'), findsOneWidget);
      expect(tester.widget<TextField>(fields.at(1)).controller?.text, password);
      expect(requests, [('current pass', password)]);

      await tester.enterText(fields.at(0), 'different current pass');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(fields, findsNothing);
      expect(find.text('Password telah diubah.'), findsOneWidget);
      expect(requests, [
        ('current pass', password),
        ('different current pass', password),
      ]);
    },
  );
}

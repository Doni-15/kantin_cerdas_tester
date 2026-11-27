import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';

void main() {
  group('KcAppConfig', () {
    test('menormalisasi apiBaseUrl dengan prefix /v1 tanpa duplikasi', () {
      const cfg1 = KcAppConfig(
        apiBaseUrl: 'https://api.kantincerdas.id/',
        supabaseUrl: 'https://demo.supabase.co',
        authGoogleEnabled: false,
      );
      expect(
        cfg1.resolveApiUri('/auth/login').toString(),
        'https://api.kantincerdas.id/v1/auth/login',
      );

      const cfg2 = KcAppConfig(
        apiBaseUrl: 'http://10.0.2.2:8080/v1/',
        supabaseUrl: '',
        authGoogleEnabled: true,
      );
      expect(
        cfg2.resolveApiUri('auth/me').toString(),
        'http://10.0.2.2:8080/v1/auth/me',
      );
      expect(cfg2.parsedSupabaseUri, isNull);
    });
  });

  group('KcHttpClient & IoKcHttpTransport', () {
    test(
      'tidak mengikuti redirect 303 sehingga token bearer tidak bocor',
      () async {
        final targetServer = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        var targetHits = 0;
        targetServer.listen((req) async {
          targetHits++;
          req.response.statusCode = 200;
          await req.response.close();
        });

        final primaryServer = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        var primaryHits = 0;
        primaryServer.listen((req) async {
          primaryHits++;
          req.response.statusCode = 303;
          req.response.headers.set(
            'location',
            'http://localhost:${targetServer.port}/steal',
          );
          await req.response.close();
        });

        final transport = IoKcHttpTransport();
        final client = KcHttpClient(
          config: KcAppConfig(
            apiBaseUrl: 'http://127.0.0.1:${primaryServer.port}',
            supabaseUrl: '',
            authGoogleEnabled: false,
          ),
          transport: transport,
        );

        try {
          await expectLater(
            () =>
                client.getJson('/auth/me', bearerToken: 'secret-bearer-token'),
            throwsA(
              isA<KcApiException>().having(
                (e) => e.statusCode,
                'statusCode',
                303,
              ),
            ),
          );
          expect(primaryHits, 1);
          expect(targetHits, 0);
        } finally {
          client.close();
          await primaryServer.close(force: true);
          await targetServer.close(force: true);
        }
      },
    );

    test('mem-parsing respons envelope sukses, error, dan biner 204', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        if (req.uri.path == '/v1/auth/me') {
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'success': true,
                'data': {'id': 'u-1'},
              }),
            );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/v1/auth/profile/photo') {
          req.response.statusCode = 204;
          await req.response.close();
          return;
        }
        req.response
          ..statusCode = 401
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'success': false,
              'error': {
                'code': 'INVALID_CREDENTIALS',
                'message': 'Kredensial masuk tidak valid.',
              },
            }),
          );
        await req.response.close();
      });

      final client = KcHttpClient(
        config: KcAppConfig(
          apiBaseUrl: 'http://127.0.0.1:${server.port}',
          supabaseUrl: '',
          authGoogleEnabled: false,
        ),
      );

      try {
        final data = await client.getJson('/auth/me', bearerToken: 'tok');
        expect(data, {'id': 'u-1'});

        final emptyPhoto = await client.getBytes(
          '/auth/profile/photo',
          bearerToken: 'tok',
        );
        expect(emptyPhoto, isNull);

        await expectLater(
          () => client.postJson('/auth/login', body: {'email': 'a@b.c'}),
          throwsA(
            isA<KcApiException>()
                .having((e) => e.code, 'code', 'INVALID_CREDENTIALS')
                .having((e) => e.isUnauthorized, 'isUnauthorized', isTrue),
          ),
        );
      } finally {
        client.close();
        await server.close(force: true);
      }
    });
  });

  group('KcSessionStorage', () {
    test(
      'menyimpan, membaca, dan menghapus sesi tanpa menyimpan password',
      () async {
        final storage = InMemoryKcSessionStorage();
        final session = KcStoredSession(
          accessToken: 'acc-1',
          refreshToken: 'ref-1',
          expiresAt: DateTime.utc(2026, 12, 1, 10, 0),
        );

        expect(await storage.read(), isNull);
        await storage.write(session);
        final loaded = await storage.read();
        expect(loaded?.accessToken, 'acc-1');
        expect(loaded?.refreshToken, 'ref-1');
        expect(loaded?.toJson().containsKey('password'), isFalse);

        await storage.clear();
        expect(await storage.read(), isNull);
      },
    );

    test(
      'MethodChannelKcSessionStorage aman fallback ke memori saat tanpa plugin',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final storage = MethodChannelKcSessionStorage();
        final session = KcStoredSession(
          accessToken: 'acc-2',
          refreshToken: 'ref-2',
          expiresAt: DateTime.utc(2026, 12, 1, 10, 0),
        );

        await storage.write(session);
        expect((await storage.read())?.accessToken, 'acc-2');
        await storage.clear();
        expect(await storage.read(), isNull);
      },
    );
  });

  test('KcHttpResponse mendekode UTF-8 dengan aman', () {
    final res = KcHttpResponse(
      statusCode: 200,
      headers: const {},
      bodyBytes: Uint8List.fromList(utf8.encode('halo')),
    );
    expect(res.bodyText, 'halo');
  });
}

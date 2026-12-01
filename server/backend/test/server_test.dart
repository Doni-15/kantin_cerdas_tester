import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart';
import 'package:test/test.dart';

import 'support/valid_environment.dart' show validEnvironment;

void main() {
  final bindAddress = InternetAddress.loopbackIPv4.address;
  final entrypoint = File('bin/server.dart').absolute.path;
  final packages = File('.dart_tool/package_config.json').absolute.path;
  final portLine = RegExp(r'^Port\s*:\s*(\d+)$');
  late Process process;
  late StreamSubscription<String> stdoutSubscription;
  late StreamSubscription<String> stderrSubscription;
  late Uri origin;
  final testFingerprint = List.filled(32, 'AB').join(':');
  late List<String> serverLogs;
  late Completer<void> fallbackLogged;

  setUp(() async {
    serverLogs = <String>[];
    fallbackLogged = Completer<void>();
    final scratch = await Directory('.dart_tool').createTemp('shelf-test-');
    addTearDown(() => scratch.delete(recursive: true));
    final serverReady = Completer<int>();

    process = await Process.start(
      Platform.resolvedExecutable,
      ['--packages=$packages', entrypoint],
      workingDirectory: scratch.absolute.path,
      environment: validEnvironment(
        overrides: {
          'SERVER_HOST': bindAddress,
          'SERVER_PORT': '0',
          'AUTH_ANDROID_CERT_SHA256_FINGERPRINTS': testFingerprint,
        },
      ),
      includeParentEnvironment: false,
    );

    // Terus baca stdout agar proses server dapat menulis log.
    stdoutSubscription = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          print('[SERVER] $line');

          serverLogs.add(line);
          if (line.contains('GET /auth/change-email') &&
              !fallbackLogged.isCompleted) {
            fallbackLogged.complete();
          }

          final value = portLine.firstMatch(line)?.group(1);
          if (value != null && !serverReady.isCompleted) {
            serverReady.complete(int.parse(value));
          }
        });

    // Terus baca stderr agar buffer tidak penuh.
    stderrSubscription = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          print('[SERVER ERROR] $line');
          serverLogs.add(line);
        });

    final port = await serverReady.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () {
        process.kill();
        throw TimeoutException('Server tidak berhasil dijalankan.');
      },
    );
    origin = Uri(scheme: 'http', host: bindAddress, port: port);
  });

  tearDown(() async {
    process.kill();

    await process.exitCode;

    await stdoutSubscription.cancel();
    await stderrSubscription.cancel();
  });

  test('Digital Asset Links works through the HTTP pipeline', () async {
    final client = Client();
    addTearDown(client.close);

    final request = Request(
      'GET',
      origin.resolve('/.well-known/assetlinks.json'),
    )..followRedirects = false;

    final response = await Response.fromStream(await client.send(request));

    expect(response.statusCode, 200);
    expect(response.headers['content-type'], startsWith('application/json'));
    expect(response.headers['location'], isNull);
    expect(response.headers['cache-control'], 'no-store');
    expect(response.headers['x-content-type-options'], 'nosniff');

    expect(jsonDecode(response.body), [
      {
        'relation': ['delegate_permission/common.handle_all_urls'],
        'target': {
          'namespace': 'android_app',
          'package_name': 'id.kantincerdas.app',
          'sha256_cert_fingerprints': [testFingerprint],
        },
      },
    ]);
  });

  test(
    'Authentication fallback preserves security through HTTP pipeline',
    () async {
      const syntheticToken = 'synthetic-integration-token';

      const paths = {
        '/auth/verify-email': 'Verifikasi alamat email',
        '/auth/reset-password': 'Reset password',
        '/auth/change-email': 'Konfirmasi perubahan email',
      };

      final client = Client();
      addTearDown(client.close);

      for (final entry in paths.entries) {
        final uri = origin
            .resolve(entry.key)
            .replace(queryParameters: {'token_hash': syntheticToken});

        final request = Request('GET', uri)..followRedirects = false;

        final response = await Response.fromStream(await client.send(request));

        expect(response.statusCode, 200);
        expect(response.headers['location'], isNull);
        expect(response.headers['content-type'], startsWith('text/html'));

        expect(response.headers['cache-control'], 'no-store');
        expect(response.headers['referrer-policy'], 'no-referrer');
        expect(response.headers['x-frame-options'], 'DENY');
        expect(response.headers['x-content-type-options'], 'nosniff');

        final csp = response.headers['content-security-policy'];

        expect(csp, contains("frame-ancestors 'self'"));
        expect(csp, contains("frame-ancestors 'none'"));
        expect(csp, contains("default-src 'none'"));
        expect(csp, contains("base-uri 'none'"));
        expect(csp, contains("form-action 'none'"));

        expect(response.body, contains(entry.value));
        expect(response.body, isNot(contains(syntheticToken)));
        expect(
          response.headers.values.join(' '),
          isNot(contains(syntheticToken)),
        );
      }

      await fallbackLogged.future.timeout(const Duration(seconds: 5));

      final capturedLogs = serverLogs.join('\n');

      for (final path in paths.keys) {
        expect(capturedLogs, contains('GET $path'));
      }

      expect(capturedLogs, isNot(contains(syntheticToken)));
      expect(capturedLogs, isNot(contains('token_hash')));

      final healthResponse = await get(origin.resolve('/v1/health'));

      expect(healthResponse.statusCode, 200);
    },
  );

  test('Health endpoint returns application status', () async {
    final response = await get(origin.resolve('/v1/health'));

    expect(response.statusCode, 200);

    final body = jsonDecode(response.body) as Map<String, dynamic>;

    expect(body['success'], isTrue);

    final data = body['data'] as Map<String, dynamic>;

    expect(data['status'], 'ok');
    expect(data['application'], isNotEmpty);
    expect(data['version'], isNotEmpty);
    expect(data['environment'], isNotEmpty);
  });

  test('Chunked request within body limit reaches router', () async {
    final client = HttpClient();

    try {
      final request = await client.postUrl(origin.resolve('/v1/not-found'));

      request.add(List<int>.filled(1024, 65));

      final response = await request.close();

      expect(response.statusCode, 404);
      await response.drain<void>();
    } finally {
      client.close(force: true);
    }
  });

  test(
    'Oversized chunked request is rejected and server stays responsive',
    () async {
      final result = await Process.run('bash', [
        '-c',
        r'''
head -c 10485761 /dev/zero | curl \
  --http1.1 \
  --silent \
  --show-error \
  --max-time 15 \
  -H 'Transfer-Encoding: chunked' \
  -H 'Expect:' \
  --data-binary @- \
  "$1" \
  -o /dev/null \
  -w '%{http_code}'
''',
        'shelf-test',
        origin.resolve('/v1/not-found').toString(),
      ]);

      expect(result.exitCode, 0, reason: 'curl failed: ${result.stderr}');

      expect(result.stdout.toString().trim(), '413');

      final healthResponse = await get(origin.resolve('/v1/health'));

      expect(healthResponse.statusCode, 200);
    },
  );

  test('Unknown endpoint returns 404', () async {
    final response = await get(origin.resolve('/v1/not-found'));

    expect(response.statusCode, 404);

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final error = body['error'] as Map<String, dynamic>;

    expect(body['success'], isFalse);
    expect(error['code'], 'ROUTE_NOT_FOUND');
    expect(error['message'], 'Route not found');
  });

  test(
    'Strict Railway SECURITY_ALLOWED_HOSTS allows healthcheck.railway.app and blocks unknown Host',
    () async {
      final scratch = await Directory('.dart_tool').createTemp('shelf-host-');
      addTearDown(() => scratch.delete(recursive: true));
      final ready = Completer<int>();

      final strictProcess = await Process.start(
        Platform.resolvedExecutable,
        ['--packages=$packages', entrypoint],
        workingDirectory: scratch.absolute.path,
        environment: validEnvironment(
          overrides: {
            'APP_ENV': 'staging',
            'APP_DEBUG': 'false',
            'SERVER_HOST': bindAddress,
            'SERVER_PORT': '0',
            'SECURITY_ALLOWED_HOSTS':
                'kantin-cerdas.up.railway.app,healthcheck.railway.app',
            'CORS_ENABLED': 'false',
          },
        ),
        includeParentEnvironment: false,
      );

      final outSub = strictProcess.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
            final value = portLine.firstMatch(line)?.group(1);
            if (value != null && !ready.isCompleted) {
              ready.complete(int.parse(value));
            }
          });
      final errSub = strictProcess.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((_) {});

      try {
        final strictPort = await ready.future.timeout(
          const Duration(seconds: 15),
        );
        final strictOrigin = Uri(
          scheme: 'http',
          host: bindAddress,
          port: strictPort,
        );

        Future<({int statusCode, Map<String, dynamic> body})> probe(
          String hostHeader,
        ) async {
          final client = HttpClient();
          try {
            final req = await client.getUrl(strictOrigin.resolve('/v1/health'));
            req.headers.set(HttpHeaders.hostHeader, hostHeader);
            final res = await req.close();
            final raw = await utf8.decodeStream(res);
            return (
              statusCode: res.statusCode,
              body: jsonDecode(raw) as Map<String, dynamic>,
            );
          } finally {
            client.close(force: true);
          }
        }

        final healthcheckProbe = await probe('healthcheck.railway.app');
        expect(healthcheckProbe.statusCode, 200);
        expect(healthcheckProbe.body['success'], isTrue);
        expect(
          (healthcheckProbe.body['data'] as Map<String, dynamic>)['status'],
          'ok',
        );

        final publicProbe = await probe('kantin-cerdas.up.railway.app');
        expect(publicProbe.statusCode, 200);
        expect(publicProbe.body['success'], isTrue);

        final blockedProbe = await probe('evil.example.com');
        expect(blockedProbe.statusCode, 403);
        expect(blockedProbe.body['success'], isFalse);
        expect(
          (blockedProbe.body['error'] as Map<String, dynamic>)['code'],
          'HOST_NOT_ALLOWED',
        );
      } finally {
        strictProcess.kill();
        await strictProcess.exitCode;
        await outSub.cancel();
        await errSub.cancel();
      }
    },
  );
}

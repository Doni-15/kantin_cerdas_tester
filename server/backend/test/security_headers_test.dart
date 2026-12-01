import 'package:kantin_cerdas_backend/src/core/config/env_config.dart';
import 'package:kantin_cerdas_backend/src/core/config/security_config.dart';
import 'package:kantin_cerdas_backend/src/core/middleware/security_headers.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  group('Security Headers Middleware', () {
    group('Handler security policies', () {
      final config = SecurityConfig.fromEnv(
        EnvConfig.fromMap({'SECURITY_ENABLE_SECURITY_HEADERS': 'true'}),
      );

      Future<Response> execute(Map<String, String> headers) async {
        final handler = Pipeline()
            .addMiddleware(securityHeaders(config))
            .addHandler((request) => Response.ok('OK', headers: headers));

        return await handler(Request('GET', Uri.parse('http://localhost/')));
      }

      test('preserves stricter frame protection', () async {
        final response = await execute({'x-frame-options': 'DENY'});

        expect(response.headers['x-frame-options'], 'DENY');
      });

      test('preserves stricter referrer policy', () async {
        final response = await execute({'referrer-policy': 'no-referrer'});

        expect(response.headers['referrer-policy'], 'no-referrer');
      });

      test('combines global and handler CSP policies', () async {
        const handlerCsp =
            "default-src 'none'; "
            "frame-ancestors 'none'; "
            "base-uri 'none'; "
            "form-action 'none'";

        final response = await execute({'content-security-policy': handlerCsp});

        expect(
          response.headers['content-security-policy'],
          "frame-ancestors 'self', $handlerCsp",
        );
      });

      test('does not allow weaker global security headers', () async {
        final response = await execute({
          'x-frame-options': 'ALLOWALL',
          'referrer-policy': 'unsafe-url',
          'x-content-type-options': 'invalid',
          'permissions-policy': 'camera=*',
          'content-security-policy': 'frame-ancestors *',
        });

        expect(response.headers['x-frame-options'], 'SAMEORIGIN');
        expect(
          response.headers['referrer-policy'],
          'strict-origin-when-cross-origin',
        );
        expect(response.headers['x-content-type-options'], 'nosniff');
        expect(
          response.headers['permissions-policy'],
          'camera=(), microphone=(), geolocation=()',
        );
        expect(
          response.headers['content-security-policy'],
          "frame-ancestors 'self', frame-ancestors *",
        );
      });

      test('preserves unrelated response headers', () async {
        final response = await execute({
          'cache-control': 'no-store',
          'content-type': 'text/html; charset=utf-8',
        });

        expect(response.headers['cache-control'], 'no-store');
        expect(response.headers['content-type'], 'text/html; charset=utf-8');
      });

      test('does not duplicate the default CSP', () async {
        final response = await execute({
          'content-security-policy': "frame-ancestors 'self'",
        });

        expect(
          response.headers['content-security-policy'],
          "frame-ancestors 'self'",
        );
      });

      test('uses default CSP when handler CSP is empty', () async {
        final response = await execute({'content-security-policy': ''});

        expect(
          response.headers['content-security-policy'],
          "frame-ancestors 'self'",
        );
      });

      test('normalizes strict security header values', () async {
        final response = await execute({
          'x-frame-options': ' deny ',
          'referrer-policy': ' NO-REFERRER ',
        });

        expect(response.headers['x-frame-options'], 'DENY');
        expect(response.headers['referrer-policy'], 'no-referrer');
      });
    });

    test('adds security headers when enabled', () async {
      final config = SecurityConfig.fromEnv(
        EnvConfig.fromMap({'SECURITY_ENABLE_SECURITY_HEADERS': 'true'}),
      );

      final handler = Pipeline()
          .addMiddleware(securityHeaders(config))
          .addHandler((request) => Response.ok('OK'));

      final response = await handler(
        Request('GET', Uri.parse('http://localhost/')),
      );

      expect(response.statusCode, 200);
      expect(response.headers['x-content-type-options'], 'nosniff');
      expect(response.headers['x-frame-options'], 'SAMEORIGIN');
      expect(
        response.headers['referrer-policy'],
        'strict-origin-when-cross-origin',
      );
      expect(
        response.headers['permissions-policy'],
        'camera=(), microphone=(), geolocation=()',
      );
      expect(
        response.headers['content-security-policy'],
        "frame-ancestors 'self'",
      );
    });

    test('does not add security headers when disabled', () async {
      final config = SecurityConfig.fromEnv(
        EnvConfig.fromMap({'SECURITY_ENABLE_SECURITY_HEADERS': 'false'}),
      );

      final handler = Pipeline()
          .addMiddleware(securityHeaders(config))
          .addHandler((request) => Response.ok('OK'));

      final response = await handler(
        Request('GET', Uri.parse('http://localhost/')),
      );

      expect(response.statusCode, 200);
      expect(response.headers.containsKey('x-frame-options'), isFalse);
      expect(response.headers.containsKey('content-security-policy'), isFalse);
    });
  });
}

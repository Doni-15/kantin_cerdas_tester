import 'dart:convert';
import 'package:kantin_cerdas_backend/src/modules/auth/presentation/auth_link_routes.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';

void main() {
  final fingerprintA = List.filled(32, 'AB').join(':');
  final fingerprintB = List.filled(32, 'CD').join(':');

  const assetLinksPath = '/.well-known/assetlinks.json';

  Router createRouter(List<String> fingerprints) {
    final router = Router();
    registerAuthLinkRoutes(router, certificateFingerprints: fingerprints);
    return router;
  }

  Request createRequest(String path, {String method = 'GET'}) {
    return Request(method, Uri.parse('https://example.test$path'));
  }

  group('Digital Asset Links', () {
    test('returns HTTP 200 with JSON content type', () async {
      final router = createRouter([fingerprintA]);

      final response = await router(createRequest(assetLinksPath));

      expect(response.statusCode, 200);
      expect(response.headers['content-type'], 'application/json');
      expect(response.headers['location'], isNull);
    });

    test('returns the correct Android association', () async {
      final router = createRouter([fingerprintA]);

      final response = await router(createRequest(assetLinksPath));

      final body = jsonDecode(await response.readAsString());

      expect(body, [
        {
          'relation': ['delegate_permission/common.handle_all_urls'],
          'target': {
            'namespace': 'android_app',
            'package_name': 'id.kantincerdas.app',
            'sha256_cert_fingerprints': [fingerprintA],
          },
        },
      ]);
    });

    test('supports multiple certificate fingerprints', () async {
      final router = createRouter([fingerprintA, fingerprintB]);
      final response = await router(createRequest(assetLinksPath));
      final body = jsonDecode(await response.readAsString());

      expect(body[0]['target']['sha256_cert_fingerprints'], [
        fingerprintA,
        fingerprintB,
      ]);
    });

    test('is unavailable without configured fingerprints', () async {
      final router = createRouter([]);
      final response = await router(createRequest(assetLinksPath));
      expect(response.statusCode, 404);
    });

    test('prevents caching', () async {
      final router = createRouter([fingerprintA]);
      final response = await router(createRequest(assetLinksPath));
      expect(response.headers['cache-control'], 'no-store');
    });

    test('does not accept POST requests', () async {
      final router = createRouter([fingerprintA]);
      final response = await router(
        createRequest(assetLinksPath, method: 'POST'),
      );
      expect(response.statusCode, anyOf(404, 405));
    });
  });

  group('Authentication fallback pages', () {
    const routes = {
      '/auth/verify-email': 'Verifikasi alamat email',
      '/auth/reset-password': 'Reset password',
      '/auth/change-email': 'Konfirmasi perubahan email',
    };

    for (final entry in routes.entries) {
      test('${entry.key} returns the correct page', () async {
        final router = createRouter([fingerprintA]);
        final response = await router(createRequest(entry.key));
        final body = await response.readAsString();

        expect(response.statusCode, 200);
        expect(response.headers['content-type'], 'text/html; charset=utf-8');
        expect(body, contains('Kantin Cerdas'));
        expect(body, contains(entry.value));
        expect(response.headers['location'], isNull);
      });

      test('${entry.key} does not expose request tokens', () async {
        const token = 'synthetic-sensitive-token';
        final router = createRouter([fingerprintA]);
        final response = await router(
          createRequest('${entry.key}?token_hash=$token'),
        );

        final body = await response.readAsString();

        expect(body, isNot(contains(token)));
        expect(body, isNot(contains('token_hash')));
        expect(response.headers.values.join(' '), isNot(contains(token)));
      });

      test('${entry.key} applies strict security headers', () async {
        final router = createRouter([fingerprintA]);
        final response = await router(createRequest(entry.key));

        expect(response.headers['cache-control'], 'no-store');
        expect(response.headers['referrer-policy'], 'no-referrer');
        expect(response.headers['x-content-type-options'], 'nosniff');
        expect(response.headers['x-frame-options'], 'DENY');

        final csp = response.headers['content-security-policy'];

        expect(csp, contains("default-src 'none'"));
        expect(csp, contains("frame-ancestors 'none'"));
        expect(csp, contains("base-uri 'none'"));
        expect(csp, contains("form-action 'none'"));
      });

      test('${entry.key} does not contain active content', () async {
        final router = createRouter([fingerprintA]);
        final response = await router(createRequest(entry.key));
        final body = (await response.readAsString()).toLowerCase();

        expect(body, isNot(contains('<script')));
        expect(body, isNot(contains('<iframe')));
        expect(body, isNot(contains('<form')));
        expect(body, isNot(contains('<link')));
        expect(body, isNot(contains('<img')));
      });

      test('${entry.key} does not accept POST requests', () async {
        final router = createRouter([fingerprintA]);
        final response = await router(createRequest(entry.key, method: 'POST'));
        expect(response.statusCode, anyOf(404, 405));
      });
    }

    test('fallback remains available without fingerprints', () async {
      final router = createRouter([]);

      for (final path in routes.keys) {
        final response = await router(createRequest(path));

        expect(response.statusCode, 200);
      }
    });
  });
}

import 'package:kantin_cerdas_backend/src/core/config/auth_config.dart';
import 'package:kantin_cerdas_backend/src/core/config/env_config.dart';
import 'package:test/test.dart';

void main() {
  const validValues = {
    'AUTH_JWKS_URL':
        'https://example.supabase.co/auth/v1/.well-known/jwks.json',
    'AUTH_JWT_ISSUER': 'https://example.supabase.co/auth/v1',
    'AUTH_JWT_AUDIENCE': 'authenticated',
    'AUTH_JWT_ALLOWED_ALGORITHMS': 'ES256',
  };

  group('AuthConfig', () {
    group('Android certificate fingerprints', () {
      const envKey = 'AUTH_ANDROID_CERT_SHA256_FINGERPRINTS';

      final fingerprintA = List.filled(32, 'AB').join(':');
      final fingerprintB = List.filled(32, 'CD').join(':');

      AuthConfig readConfig(String value) {
        return AuthConfig.fromEnv(
          EnvConfig.fromMap({...validValues, envKey: value}),
        );
      }

      test('defaults to an empty list when not configured', () {
        final config = AuthConfig.fromEnv(EnvConfig.fromMap(validValues));

        expect(config.androidCertSha256Fingerprints, isEmpty);
      });

      test('accepts an empty or whitespace-only value', () {
        for (final value in ['', '   ']) {
          expect(readConfig(value).androidCertSha256Fingerprints, isEmpty);
        }
      });

      test('accepts a valid SHA-256 fingerprint', () {
        expect(readConfig(fingerprintA).androidCertSha256Fingerprints, [
          fingerprintA,
        ]);
      });

      test('normalizes lowercase fingerprints to uppercase', () {
        expect(
          readConfig(fingerprintA.toLowerCase()).androidCertSha256Fingerprints,
          [fingerprintA],
        );
      });

      test('accepts multiple comma-separated fingerprints', () {
        expect(
          readConfig(
            ' $fingerprintA, $fingerprintB ',
          ).androidCertSha256Fingerprints,
          [fingerprintA, fingerprintB],
        );
      });

      test('rejects malformed fingerprints', () {
        final invalidValues = [
          'invalid-fingerprint',
          List.filled(20, 'AB').join(':'),
          List.filled(31, 'AB').join(':'),
          List.filled(33, 'AB').join(':'),
          List.filled(32, 'GG').join(':'),
          fingerprintA.replaceAll(':', ''),
          '$fingerprintA,',
          ',$fingerprintA',
          '$fingerprintA,,$fingerprintB',
        ];

        for (final value in invalidValues) {
          expect(
            () => readConfig(value),
            throwsFormatException,
            reason: 'Invalid fingerprint must be rejected: $value',
          );
        }
      });

      test('rejects duplicate fingerprints after normalization', () {
        expect(
          () => readConfig('$fingerprintA,${fingerprintA.toLowerCase()}'),
          throwsFormatException,
        );
      });

      test('exposes an immutable fingerprint list', () {
        final config = readConfig(fingerprintA);

        expect(
          () => config.androidCertSha256Fingerprints.add(fingerprintB),
          throwsUnsupportedError,
        );
      });
    });

    test('reads authentication configuration', () {
      final config = AuthConfig.fromEnv(EnvConfig.fromMap(validValues));

      expect(config.jwksUrl.toString(), validValues['AUTH_JWKS_URL']);
      expect(config.issuer.toString(), validValues['AUTH_JWT_ISSUER']);
      expect(config.audience, 'authenticated');
      expect(config.allowedAlgorithms, ['ES256']);
      expect(config.jwksCacheTtl, const Duration(seconds: 3600));
      expect(config.clockSkew, const Duration(seconds: 30));
      expect(config.requireEmailVerified, isTrue);
    });

    test('reads custom authentication settings', () {
      final config = AuthConfig.fromEnv(
        EnvConfig.fromMap({
          ...validValues,
          'AUTH_JWT_ALLOWED_ALGORITHMS': 'ES256,RS256',
          'AUTH_JWKS_CACHE_TTL_SECONDS': '1800',
          'AUTH_CLOCK_SKEW_SECONDS': '60',
          'AUTH_REQUIRE_EMAIL_VERIFIED': 'false',
        }),
      );

      expect(config.allowedAlgorithms, ['ES256', 'RS256']);
      expect(config.jwksCacheTtl, const Duration(seconds: 1800));
      expect(config.clockSkew, const Duration(seconds: 60));
      expect(config.requireEmailVerified, isFalse);
    });

    test('web sessions bind to a configured HTTPS origin', () {
      final config = AuthConfig.fromEnv(
        EnvConfig.fromMap({
          ...validValues,
          'AUTH_WEB_ORIGIN': 'https://app.example.test/',
        }),
      );
      expect(config.webOrigin, 'https://app.example.test');
      for (final invalid in [
        'http://app.example.test',
        'https://app.example.test/anything',
        'https://app.example.test/?foo=bar',
      ]) {
        expect(
          () => AuthConfig.fromEnv(
            EnvConfig.fromMap({...validValues, 'AUTH_WEB_ORIGIN': invalid}),
          ),
          throwsFormatException,
        );
      }
    });

    test('rejects missing JWKS URL', () {
      expect(
        () => AuthConfig.fromEnv(
          EnvConfig.fromMap({...validValues}..remove('AUTH_JWKS_URL')),
        ),
        throwsFormatException,
      );
    });

    test('rejects non-HTTPS issuer', () {
      expect(
        () => AuthConfig.fromEnv(
          EnvConfig.fromMap({
            ...validValues,
            'AUTH_JWT_ISSUER': 'http://example.com/auth/v1',
          }),
        ),
        throwsFormatException,
      );
    });

    test('rejects unsupported JWT algorithm', () {
      expect(
        () => AuthConfig.fromEnv(
          EnvConfig.fromMap({
            ...validValues,
            'AUTH_JWT_ALLOWED_ALGORITHMS': 'none',
          }),
        ),
        throwsFormatException,
      );
    });

    test('rejects duplicate JWT algorithms', () {
      expect(
        () => AuthConfig.fromEnv(
          EnvConfig.fromMap({
            ...validValues,
            'AUTH_JWT_ALLOWED_ALGORITHMS': 'ES256,ES256',
          }),
        ),
        throwsFormatException,
      );
    });

    test('rejects negative clock skew', () {
      expect(
        () => AuthConfig.fromEnv(
          EnvConfig.fromMap({...validValues, 'AUTH_CLOCK_SKEW_SECONDS': '-1'}),
        ),
        throwsFormatException,
      );
    });

    test('rejects invalid email verification boolean', () {
      expect(
        () => AuthConfig.fromEnv(
          EnvConfig.fromMap({
            ...validValues,
            'AUTH_REQUIRE_EMAIL_VERIFIED': 'yes',
          }),
        ),
        throwsFormatException,
      );
    });

    test('rejects empty audience', () {
      expect(
        () => AuthConfig.fromEnv(
          EnvConfig.fromMap({...validValues, 'AUTH_JWT_AUDIENCE': ''}),
        ),
        throwsFormatException,
      );
    });

    test('rejects empty allowed algorithms list value', () {
      expect(
        () => AuthConfig.fromEnv(
          EnvConfig.fromMap({
            ...validValues,
            'AUTH_JWT_ALLOWED_ALGORITHMS': '',
          }),
        ),
        throwsFormatException,
      );
    });

    test('rejects HS256 algorithm on Supabase Cloud HTTPS configuration', () {
      expect(
        () => AuthConfig.fromEnv(
          EnvConfig.fromMap({
            ...validValues,
            'AUTH_JWT_ALLOWED_ALGORITHMS': 'HS256',
          }),
        ),
        throwsFormatException,
      );
    });
  });
}

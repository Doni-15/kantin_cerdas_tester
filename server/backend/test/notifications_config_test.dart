import 'package:kantin_cerdas_backend/src/core/config/env_config.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/notifications_config.dart';
import 'package:test/test.dart';

void main() {
  Map<String, String> validFcmEnabledEnv({
    Map<String, String> overrides = const {},
  }) {
    return {
      'FCM_ENABLED': 'true',
      'FCM_PROJECT_ID': 'kantin-cerdas-test',
      'FCM_CLIENT_EMAIL': 'fcm-test@kantin-cerdas-test.iam.gserviceaccount.com',
      'FCM_PRIVATE_KEY': 'line-1\\nsynthetic-key-material\\nline-3',
      'FCM_TOKEN_URI': 'https://oauth2.googleapis.com/token',
      'FCM_API_BASE_URL': 'https://fcm.googleapis.com',
      'FCM_WORKER_ENABLED': 'true',
      ...overrides,
    };
  }

  group('NotificationsConfig disabled defaults & fail-fast parsers', () {
    test('allows disabled FCM configuration without any FCM credentials', () {
      final cfg = NotificationsConfig.fromEnv(EnvConfig.fromMap(const {}));

      expect(cfg.fcmEnabled, isFalse);
      expect(cfg.fcmWorkerEnabled, isFalse);
      expect(cfg.hasCompleteFcmCredentials, isFalse);
      expect(cfg.isFcmActive, isFalse);
      expect(cfg.fcmTokenUri, NotificationsConfig.officialFcmTokenUri);
      expect(cfg.fcmApiBaseUrl, NotificationsConfig.officialFcmApiBaseUrl);
      expect(cfg.fcmRequestTimeout, const Duration(seconds: 10));
      expect(cfg.fcmMaxRetryAttempts, 5);
      expect(cfg.fcmWorkerPollInterval, const Duration(seconds: 3));
      expect(cfg.supabaseBroadcastEnabled, isFalse);
      expect(cfg.realtimeSignalPollInterval, const Duration(milliseconds: 500));
      expect(cfg.realtimeStreamHeartbeat, const Duration(seconds: 15));
      expect(cfg.realtimeSessionRecheck, const Duration(seconds: 5));
    });

    test('fails fast on invalid booleans including 1/0', () {
      for (final key in [
        'FCM_ENABLED',
        'FCM_WORKER_ENABLED',
        'REALTIME_SUPABASE_BROADCAST_ENABLED',
      ]) {
        for (final invalid in ['1', '0', 'yes', 'no', 'on']) {
          expect(
            () =>
                NotificationsConfig.fromEnv(EnvConfig.fromMap({key: invalid})),
            throwsFormatException,
            reason: '$key=$invalid must throw FormatException',
          );
        }
      }
    });

    test('fails fast on invalid or out-of-range integers', () {
      final badInts = <String, List<String>>{
        'FCM_REQUEST_TIMEOUT_SECONDS': ['1', '31', 'abc'],
        'FCM_MAX_RETRY_ATTEMPTS': ['0', '11', 'abc'],
        'FCM_WORKER_POLL_INTERVAL_SECONDS': ['0', '61', 'abc'],
        'REALTIME_SIGNAL_POLL_INTERVAL_MS': ['99', '10001', 'abc'],
        'REALTIME_STREAM_HEARTBEAT_SECONDS': ['4', '61', 'abc'],
        'REALTIME_SESSION_RECHECK_SECONDS': ['0', '31', 'abc'],
      };

      for (final entry in badInts.entries) {
        for (final bad in entry.value) {
          expect(
            () => NotificationsConfig.fromEnv(
              EnvConfig.fromMap({entry.key: bad}),
            ),
            throwsFormatException,
            reason: '${entry.key}=$bad must throw FormatException',
          );
        }
      }
    });
  });

  group('NotificationsConfig FCM safety & endpoint allowlist', () {
    test(
      'accepts complete enabled FCM config and unescapes private key newlines',
      () {
        final cfg = NotificationsConfig.fromEnv(
          EnvConfig.fromMap(validFcmEnabledEnv()),
        );

        expect(cfg.fcmEnabled, isTrue);
        expect(cfg.fcmWorkerEnabled, isTrue);
        expect(cfg.hasCompleteFcmCredentials, isTrue);
        expect(cfg.isFcmActive, isTrue);
        expect(cfg.fcmPrivateKey, contains('\nsynthetic-key-material\n'));
      },
    );

    test(
      'rejects FCM_ENABLED=true when any required credential is missing without leaking secrets',
      () {
        const secretKey = 'synthetic_private_key_must_not_leak_98765';

        for (final missingKey in [
          'FCM_PROJECT_ID',
          'FCM_CLIENT_EMAIL',
          'FCM_PRIVATE_KEY',
        ]) {
          final values = validFcmEnabledEnv(
            overrides: {'FCM_PRIVATE_KEY': secretKey},
          )..[missingKey] = '';

          expect(
            () => NotificationsConfig.fromEnv(EnvConfig.fromMap(values)),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                allOf(contains(missingKey), isNot(contains(secretKey))),
              ),
            ),
          );
        }
      },
    );

    test('enforces FCM_WORKER_ENABLED consistency with FCM_ENABLED', () {
      expect(
        () => NotificationsConfig.fromEnv(
          EnvConfig.fromMap(const {
            'FCM_ENABLED': 'false',
            'FCM_WORKER_ENABLED': 'true',
          }),
        ),
        throwsFormatException,
      );

      // Worker defaults to true when FCM_ENABLED=true and worker is unset
      final defaultWorkerOn = NotificationsConfig.fromEnv(
        EnvConfig.fromMap(validFcmEnabledEnv()..remove('FCM_WORKER_ENABLED')),
      );
      expect(defaultWorkerOn.fcmWorkerEnabled, isTrue);

      // Worker can still be explicitly disabled even when FCM_ENABLED=true
      final explicitWorkerOff = NotificationsConfig.fromEnv(
        EnvConfig.fromMap(
          validFcmEnabledEnv(overrides: {'FCM_WORKER_ENABLED': 'false'}),
        ),
      );
      expect(explicitWorkerOff.fcmWorkerEnabled, isFalse);
    });

    test(
      'restricts FCM_TOKEN_URI and FCM_API_BASE_URL strictly to official Google HTTPS endpoints',
      () {
        for (final badTokenUri in [
          'http://oauth2.googleapis.com/token',
          'https://evil.example.test/token',
          'https://oauth2.googleapis.com/other',
          'https://user:pass@oauth2.googleapis.com/token',
          'https://oauth2.googleapis.com:8443/token',
          'https://oauth2.googleapis.com/token?foo=bar',
          'https://oauth2.googleapis.com/token#frag',
        ]) {
          expect(
            () => NotificationsConfig.fromEnv(
              EnvConfig.fromMap(
                validFcmEnabledEnv(overrides: {'FCM_TOKEN_URI': badTokenUri}),
              ),
            ),
            throwsFormatException,
            reason: 'FCM_TOKEN_URI=$badTokenUri must be rejected',
          );
        }

        for (final badApiUrl in [
          'http://fcm.googleapis.com',
          'https://fcm.example.invalid',
          'https://fcm.googleapis.com/v1',
          'https://user:pass@fcm.googleapis.com',
          'https://fcm.googleapis.com:8443',
          'https://fcm.googleapis.com?foo=bar',
          'https://fcm.googleapis.com#frag',
        ]) {
          expect(
            () => NotificationsConfig.fromEnv(
              EnvConfig.fromMap(
                validFcmEnabledEnv(overrides: {'FCM_API_BASE_URL': badApiUrl}),
              ),
            ),
            throwsFormatException,
            reason: 'FCM_API_BASE_URL=$badApiUrl must be rejected',
          );
        }
      },
    );
  });
}

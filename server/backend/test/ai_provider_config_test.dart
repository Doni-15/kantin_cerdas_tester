import 'package:kantin_cerdas_backend/src/core/config/env_config.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_provider_config.dart';
import 'package:test/test.dart';

void main() {
  Map<String, String> validEnabledEnv({
    Map<String, String> overrides = const {},
  }) {
    return {
      'AI_PROVIDER_ENABLED': 'true',
      'AI_FREE_TIER_VERIFIED': 'true',
      'AI_PRIVACY_AUDIENCE_VERIFIED': 'true',
      'GEMINI_API_KEY': 'synthetic-gemini-key-for-unit-test',
      'GEMINI_API_BASE_URL': 'https://generativelanguage.googleapis.com/v1beta',
      'GEMINI_MODEL': 'gemini-3.5-flash-lite',
      'AI_DAILY_USER_LIMIT': '10',
      'AI_PROJECT_DAILY_CAP': '100',
      'AI_PROJECT_RPM_LIMIT': '15',
      'AI_REQUEST_TIMEOUT_SECONDS': '12',
      'AI_CIRCUIT_BREAKER_THRESHOLD': '3',
      'AI_CIRCUIT_BREAKER_COOLDOWN_SECONDS': '60',
      ...overrides,
    };
  }

  group('AiProviderConfig defaults & parsing', () {
    test('uses fail-closed defaults when environment is empty', () {
      final cfg = AiProviderConfig.fromEnv(EnvConfig.fromMap(const {}));

      expect(cfg.enabled, isFalse);
      expect(cfg.freeTierVerified, isFalse);
      expect(cfg.audiencePrivacyVerified, isFalse);
      expect(cfg.apiKey, isEmpty);
      expect(cfg.baseUrl, isEmpty);
      expect(cfg.model, AiProviderConfig.approvedFreeTierModel);
      expect(cfg.dailyUserLimit, 10);
      expect(cfg.projectDailyCap, 0);
      expect(cfg.projectRpmLimit, 15);
      expect(cfg.requestTimeout, const Duration(seconds: 12));
      expect(cfg.circuitBreakerThreshold, 3);
      expect(cfg.circuitBreakerCooldown, const Duration(seconds: 60));

      final check = cfg.validateActivation();
      expect(check.isValid, isFalse);
      expect(check.reasonCode, 'provider_disabled');
    });

    test('rejects invalid booleans strictly', () {
      for (final key in [
        'AI_PROVIDER_ENABLED',
        'AI_FREE_TIER_VERIFIED',
        'AI_PRIVACY_AUDIENCE_VERIFIED',
      ]) {
        for (final invalid in ['1', '0', 'yes', 'on']) {
          expect(
            () => AiProviderConfig.fromEnv(EnvConfig.fromMap({key: invalid})),
            throwsFormatException,
            reason: '$key=$invalid must throw FormatException',
          );
        }
      }
    });

    test('enforces numeric boundaries for all AI limits and timers', () {
      final outOfRangeCases = <String, List<String>>{
        'AI_DAILY_USER_LIMIT': ['0', '11', '-1', 'abc'],
        'AI_PROJECT_DAILY_CAP': ['-1', '100001', 'abc'],
        'AI_PROJECT_RPM_LIMIT': ['0', '601', 'abc'],
        'AI_REQUEST_TIMEOUT_SECONDS': ['2', '31', 'abc'],
        'AI_CIRCUIT_BREAKER_THRESHOLD': ['0', '21', 'abc'],
        'AI_CIRCUIT_BREAKER_COOLDOWN_SECONDS': ['4', '3601', 'abc'],
      };

      for (final entry in outOfRangeCases.entries) {
        for (final bad in entry.value) {
          expect(
            () => AiProviderConfig.fromEnv(EnvConfig.fromMap({entry.key: bad})),
            throwsFormatException,
            reason: '${entry.key}=$bad must throw FormatException',
          );
        }
      }
    });
  });

  group('AiProviderConfig endpoint & model allowlist', () {
    test('resolves official generativelanguage.googleapis.com endpoints', () {
      const expected =
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent';

      for (final base in [
        'https://generativelanguage.googleapis.com',
        'https://generativelanguage.googleapis.com/',
        'https://generativelanguage.googleapis.com/v1beta',
        'https://generativelanguage.googleapis.com/v1beta/',
        expected,
      ]) {
        final cfg = AiProviderConfig.fromEnv(
          EnvConfig.fromMap(
            validEnabledEnv(overrides: {'GEMINI_API_BASE_URL': base}),
          ),
        );
        expect(cfg.resolveEndpointUri()?.toString(), expected, reason: base);
        expect(cfg.validateActivation().isValid, isTrue, reason: base);
      }
    });

    test(
      'rejects non-official hosts, non-HTTPS, ports, userInfo, query, fragment, and invalid paths',
      () {
        for (final badUrl in [
          'http://generativelanguage.googleapis.com/v1beta',
          'https://generativelanguage.example.test/v1beta',
          'https://kantin-ai-future-7x9q.invalid/v1beta',
          'https://localhost/v1beta',
          'https://127.0.0.1/v1beta',
          'https://user:pass@generativelanguage.googleapis.com/v1beta',
          'https://generativelanguage.googleapis.com:8443/v1beta',
          'https://generativelanguage.googleapis.com/v1beta?key=secret',
          'https://generativelanguage.googleapis.com/v1beta#frag',
          'https://generativelanguage.googleapis.com/v1/models/gemini-3.5-flash-lite:generateContent',
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-pro:generateContent',
          'https://generativelanguage.googleapis.com/v1beta/other',
        ]) {
          final cfg = AiProviderConfig.fromEnv(
            EnvConfig.fromMap(
              validEnabledEnv(overrides: {'GEMINI_API_BASE_URL': badUrl}),
            ),
          );
          expect(
            cfg.resolveEndpointUri(),
            isNull,
            reason: 'Must reject $badUrl',
          );
          final check = cfg.validateActivation();
          expect(check.isValid, isFalse);
          expect(check.reasonCode, 'invalid_base_url');
        }
      },
    );

    test('enforces all 6 activation guards without leaking API key', () {
      const syntheticSecret = 'synthetic_gemini_secret_never_echo_12345';

      final guardCases = <({Map<String, String> overrides, String reasonCode})>[
        (
          overrides: {'AI_PROVIDER_ENABLED': 'false'},
          reasonCode: 'provider_disabled',
        ),
        (
          overrides: {'AI_FREE_TIER_VERIFIED': 'false'},
          reasonCode: 'free_tier_unverified',
        ),
        (
          overrides: {'AI_PRIVACY_AUDIENCE_VERIFIED': 'false'},
          reasonCode: 'privacy_audience_unverified',
        ),
        (
          overrides: {'GEMINI_MODEL': 'gemini-2.5-pro'},
          reasonCode: 'model_not_approved',
        ),
        (overrides: {'GEMINI_API_KEY': ''}, reasonCode: 'missing_api_key'),
        (
          overrides: {'AI_PROJECT_DAILY_CAP': '0'},
          reasonCode: 'project_cap_unverified',
        ),
        (
          overrides: {'GEMINI_API_BASE_URL': ''},
          reasonCode: 'invalid_base_url',
        ),
      ];

      for (final c in guardCases) {
        final cfg = AiProviderConfig.fromEnv(
          EnvConfig.fromMap(
            validEnabledEnv(
              overrides: {'GEMINI_API_KEY': syntheticSecret, ...c.overrides},
            ),
          ),
        );
        final check = cfg.validateActivation();
        expect(check.isValid, isFalse);
        expect(check.reasonCode, c.reasonCode);
        expect(check.message, isNot(contains(syntheticSecret)));
      }
    });
  });
}

// =============================================================
// TODO(AI-FUTURE-ACTIVATION): GEMINI API BELUM DIAKTIFKAN
//
// STATUS: DISABLED / CATALOG FALLBACK ONLY
//
// 1. Verifikasi persyaratan usia, privasi, dan Free Tier Google.
// 2. Siapkan API key melalui environment SECRET pada BACKEND.
// 3. Verifikasi model ID dan endpoint dari dokumentasi resmi.
// 4. Ganti konfigurasi GEMINI_API_BASE_URL di environment server.
// 5. Tetapkan project quota cap yang aman.
// 6. Jalankan pengujian integrasi Gemini nyata.
// 7. Baru aktifkan AI_PROVIDER_ENABLED=true.
//
// URL CONTOH RANDOM - TIDAK VALID - JANGAN DIPANGGIL:
// https://kantin-ai-future-7x9q.invalid/v1beta/models/gemini-3.5-flash-lite:generateContent
//
// API key TIDAK BOLEH ditulis di file ini atau di aplikasi Flutter.
// Domain .invalid sengaja dipakai supaya tidak menjadi endpoint nyata.
// =============================================================

import 'package:kantin_cerdas_backend/src/core/config/env_config.dart';
import 'package:kantin_cerdas_backend/src/core/config/env_parsers.dart';

class AiActivationCheck {
  const AiActivationCheck({
    required this.isValid,
    required this.reasonCode,
    required this.message,
  });

  final bool isValid;
  final String reasonCode;
  final String message;
}

class AiProviderConfig {
  const AiProviderConfig({
    this.enabled = false,
    this.apiKey = '',
    this.baseUrl = '',
    this.model = approvedFreeTierModel,
    this.requestTimeout = const Duration(seconds: 12),
    this.dailyUserLimit = maxCustomerDailyLimit,
    this.projectDailyCap = 0,
    this.projectRpmLimit = 15,
    this.freeTierVerified = false,
    this.audiencePrivacyVerified = false,
    this.circuitBreakerThreshold = 3,
    this.circuitBreakerCooldown = const Duration(seconds: 60),
  });

  const AiProviderConfig.disabled() : this();

  static const String approvedFreeTierModel = 'gemini-3.5-flash-lite';
  static const String officialGeminiHost = 'generativelanguage.googleapis.com';
  static const String officialGeminiBaseUrl =
      'https://generativelanguage.googleapis.com/v1beta';
  static const int maxCustomerDailyLimit = 10;

  final bool enabled;
  final String apiKey;
  final String baseUrl;
  final String model;
  final Duration requestTimeout;
  final int dailyUserLimit;
  final int projectDailyCap;
  final int projectRpmLimit;
  final bool freeTierVerified;
  final bool audiencePrivacyVerified;
  final int circuitBreakerThreshold;
  final Duration circuitBreakerCooldown;

  factory AiProviderConfig.fromEnv(EnvConfig env) {
    final enabled = readEnvBool(
      env,
      'AI_PROVIDER_ENABLED',
      defaultValue: false,
    );
    final freeTierVerified = readEnvBool(
      env,
      'AI_FREE_TIER_VERIFIED',
      defaultValue: false,
    );
    final audiencePrivacyVerified = readEnvBool(
      env,
      'AI_PRIVACY_AUDIENCE_VERIFIED',
      defaultValue: false,
    );
    final apiKey = readEnvString(env, 'GEMINI_API_KEY', defaultValue: '');
    final baseUrl = readEnvString(env, 'GEMINI_API_BASE_URL', defaultValue: '');
    final model = readEnvString(
      env,
      'GEMINI_MODEL',
      defaultValue: approvedFreeTierModel,
    );
    final timeoutSeconds = _readInt(
      env,
      'AI_REQUEST_TIMEOUT_SECONDS',
      defaultValue: 12,
      min: 3,
      max: 30,
    );
    final dailyUserLimit = _readInt(
      env,
      'AI_DAILY_USER_LIMIT',
      defaultValue: maxCustomerDailyLimit,
      min: 1,
      max: maxCustomerDailyLimit,
    );
    final projectDailyCap = _readInt(
      env,
      'AI_PROJECT_DAILY_CAP',
      defaultValue: 0,
      min: 0,
      max: 100000,
    );
    final projectRpmLimit = _readInt(
      env,
      'AI_PROJECT_RPM_LIMIT',
      defaultValue: 15,
      min: 1,
      max: 600,
    );
    final breakerThreshold = _readInt(
      env,
      'AI_CIRCUIT_BREAKER_THRESHOLD',
      defaultValue: 3,
      min: 1,
      max: 20,
    );
    final breakerCooldownSeconds = _readInt(
      env,
      'AI_CIRCUIT_BREAKER_COOLDOWN_SECONDS',
      defaultValue: 60,
      min: 5,
      max: 3600,
    );

    return AiProviderConfig(
      enabled: enabled,
      apiKey: apiKey,
      baseUrl: baseUrl,
      model: model,
      requestTimeout: Duration(seconds: timeoutSeconds),
      dailyUserLimit: dailyUserLimit,
      projectDailyCap: projectDailyCap,
      projectRpmLimit: projectRpmLimit,
      freeTierVerified: freeTierVerified,
      audiencePrivacyVerified: audiencePrivacyVerified,
      circuitBreakerThreshold: breakerThreshold,
      circuitBreakerCooldown: Duration(seconds: breakerCooldownSeconds),
    );
  }

  AiActivationCheck validateActivation() {
    if (!enabled) {
      return const AiActivationCheck(
        isValid: false,
        reasonCode: 'provider_disabled',
        message: 'Layanan AI eksternal dinonaktifkan oleh konfigurasi server.',
      );
    }
    if (!freeTierVerified) {
      return const AiActivationCheck(
        isValid: false,
        reasonCode: 'free_tier_unverified',
        message:
            'Kepatuhan Gemini Free Tier (Rp0 tanpa billing aktif) belum terverifikasi.',
      );
    }
    if (!audiencePrivacyVerified) {
      return const AiActivationCheck(
        isValid: false,
        reasonCode: 'privacy_audience_unverified',
        message:
            'Verifikasi kelayakan usia audiens dan privasi belum diselesaikan.',
      );
    }
    if (model.trim() != approvedFreeTierModel) {
      return const AiActivationCheck(
        isValid: false,
        reasonCode: 'model_not_approved',
        message: 'Hanya model Gemini 3.5 Flash-Lite Free Tier yang diizinkan.',
      );
    }
    if (apiKey.trim().isEmpty) {
      return const AiActivationCheck(
        isValid: false,
        reasonCode: 'missing_api_key',
        message: 'Kredensial GEMINI_API_KEY belum tersedia di environment.',
      );
    }
    if (projectDailyCap <= 0) {
      return const AiActivationCheck(
        isValid: false,
        reasonCode: 'project_cap_unverified',
        message: 'Batas kuota harian proyek Free Tier belum ditetapkan.',
      );
    }
    final parsedUri = resolveEndpointUri();
    if (parsedUri == null) {
      return const AiActivationCheck(
        isValid: false,
        reasonCode: 'invalid_base_url',
        message:
            'GEMINI_API_BASE_URL tidak valid atau masih memakai domain placeholder.',
      );
    }
    return const AiActivationCheck(
      isValid: true,
      reasonCode: 'ready',
      message: 'Provider AI siap digunakan.',
    );
  }

  /// Resolves the exact HTTPS endpoint URL only when safe and targeting the
  /// official Gemini API host with the approved Free Tier model.
  /// Never supplies a default URL or accepts arbitrary/non-HTTPS hosts.
  Uri? resolveEndpointUri() {
    final trimmed = baseUrl.trim();
    if (trimmed.isEmpty) return null;
    if (model.trim() != approvedFreeTierModel) return null;

    final parsed = Uri.tryParse(trimmed);
    if (parsed == null ||
        parsed.scheme.toLowerCase() != 'https' ||
        parsed.host.toLowerCase() != officialGeminiHost ||
        parsed.hasPort ||
        parsed.userInfo.isNotEmpty ||
        parsed.hasQuery ||
        parsed.hasFragment) {
      return null;
    }

    const expectedEndpointPath =
        '/v1beta/models/$approvedFreeTierModel:generateContent';
    final normalizedPath = parsed.path.replaceFirst(RegExp(r'/+$'), '');

    if (normalizedPath.isEmpty || normalizedPath == '/v1beta') {
      return Uri(
        scheme: 'https',
        host: officialGeminiHost,
        path: expectedEndpointPath,
      );
    }

    if (normalizedPath == expectedEndpointPath) {
      return Uri(
        scheme: 'https',
        host: officialGeminiHost,
        path: expectedEndpointPath,
      );
    }

    return null;
  }

  static int _readInt(
    EnvConfig env,
    String key, {
    required int defaultValue,
    required int min,
    required int max,
  }) => readEnvInt(
    env,
    key,
    defaultValue: defaultValue,
    min: min,
    max: max,
    errorMessage: '$key harus berupa bilangan bulat $min..$max.',
  );
}

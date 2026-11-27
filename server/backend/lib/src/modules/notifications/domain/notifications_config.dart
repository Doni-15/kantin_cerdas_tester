import 'package:kantin_cerdas_backend/src/core/config/env_config.dart';
import 'package:kantin_cerdas_backend/src/core/config/env_parsers.dart';

/// Environment-only configuration for Realtime & FCM push notifications.
/// Reads environment variable names strictly without embedding any secret values.
class NotificationsConfig {
  const NotificationsConfig({
    required this.fcmEnabled,
    required this.fcmProjectId,
    required this.fcmClientEmail,
    required this.fcmPrivateKey,
    required this.fcmTokenUri,
    required this.fcmApiBaseUrl,
    required this.fcmRequestTimeout,
    required this.fcmMaxRetryAttempts,
    required this.fcmWorkerEnabled,
    required this.fcmWorkerPollInterval,
    required this.supabaseBroadcastEnabled,
    required this.realtimeSignalPollInterval,
    required this.realtimeStreamHeartbeat,
    required this.realtimeSessionRecheck,
  });

  const NotificationsConfig.defaults()
    : fcmEnabled = false,
      fcmProjectId = '',
      fcmClientEmail = '',
      fcmPrivateKey = '',
      fcmTokenUri = officialFcmTokenUri,
      fcmApiBaseUrl = officialFcmApiBaseUrl,
      fcmRequestTimeout = const Duration(seconds: 10),
      fcmMaxRetryAttempts = 5,
      fcmWorkerEnabled = false,
      fcmWorkerPollInterval = const Duration(seconds: 3),
      supabaseBroadcastEnabled = false,
      realtimeSignalPollInterval = const Duration(milliseconds: 500),
      realtimeStreamHeartbeat = const Duration(seconds: 15),
      realtimeSessionRecheck = const Duration(seconds: 5);

  static const String officialFcmTokenUri =
      'https://oauth2.googleapis.com/token';
  static const String officialFcmApiBaseUrl = 'https://fcm.googleapis.com';

  final bool fcmEnabled;
  final String fcmProjectId;
  final String fcmClientEmail;
  final String fcmPrivateKey;
  final String fcmTokenUri;
  final String fcmApiBaseUrl;
  final Duration fcmRequestTimeout;
  final int fcmMaxRetryAttempts;
  final bool fcmWorkerEnabled;
  final Duration fcmWorkerPollInterval;
  final bool supabaseBroadcastEnabled;
  final Duration realtimeSignalPollInterval;
  final Duration realtimeStreamHeartbeat;
  final Duration realtimeSessionRecheck;

  bool get hasCompleteFcmCredentials =>
      fcmProjectId.isNotEmpty &&
      fcmClientEmail.isNotEmpty &&
      fcmPrivateKey.isNotEmpty;

  bool get isFcmActive => fcmEnabled && hasCompleteFcmCredentials;

  factory NotificationsConfig.fromEnv(EnvConfig env) {
    final fcmEnabled = readEnvBool(env, 'FCM_ENABLED', defaultValue: false);
    final fcmProjectId = readEnvString(env, 'FCM_PROJECT_ID');
    final fcmClientEmail = readEnvString(env, 'FCM_CLIENT_EMAIL');
    final fcmPrivateKey = readEnvString(
      env,
      'FCM_PRIVATE_KEY',
    ).replaceAll(r'\n', '\n');
    final fcmTokenUri = _validateFcmTokenUri(
      readEnvString(env, 'FCM_TOKEN_URI', defaultValue: officialFcmTokenUri),
    );
    final fcmApiBaseUrl = _validateFcmApiBaseUrl(
      readEnvString(
        env,
        'FCM_API_BASE_URL',
        defaultValue: officialFcmApiBaseUrl,
      ),
    );
    final timeoutSeconds = readEnvInt(
      env,
      'FCM_REQUEST_TIMEOUT_SECONDS',
      defaultValue: 10,
      min: 2,
      max: 30,
    );
    final maxRetries = readEnvInt(
      env,
      'FCM_MAX_RETRY_ATTEMPTS',
      defaultValue: 5,
      min: 1,
      max: 10,
    );
    final workerEnabled = readEnvBool(
      env,
      'FCM_WORKER_ENABLED',
      defaultValue: fcmEnabled,
    );
    final workerIntervalSeconds = readEnvInt(
      env,
      'FCM_WORKER_POLL_INTERVAL_SECONDS',
      defaultValue: 3,
      min: 1,
      max: 60,
    );
    final supabaseBroadcastEnabled = readEnvBool(
      env,
      'REALTIME_SUPABASE_BROADCAST_ENABLED',
      defaultValue: false,
    );
    final signalPollMs = readEnvInt(
      env,
      'REALTIME_SIGNAL_POLL_INTERVAL_MS',
      defaultValue: 500,
      min: 100,
      max: 10000,
    );
    final heartbeatSeconds = readEnvInt(
      env,
      'REALTIME_STREAM_HEARTBEAT_SECONDS',
      defaultValue: 15,
      min: 5,
      max: 60,
    );
    final sessionRecheckSeconds = readEnvInt(
      env,
      'REALTIME_SESSION_RECHECK_SECONDS',
      defaultValue: 5,
      min: 1,
      max: 30,
    );

    if (!fcmEnabled && workerEnabled) {
      throw const FormatException(
        'FCM_WORKER_ENABLED tidak boleh bernilai true ketika FCM_ENABLED=false.',
      );
    }

    if (fcmEnabled) {
      if (fcmProjectId.isEmpty) {
        throw const FormatException(
          'FCM_PROJECT_ID wajib diisi ketika FCM_ENABLED=true.',
        );
      }
      if (fcmClientEmail.isEmpty) {
        throw const FormatException(
          'FCM_CLIENT_EMAIL wajib diisi ketika FCM_ENABLED=true.',
        );
      }
      if (fcmPrivateKey.isEmpty) {
        throw const FormatException(
          'FCM_PRIVATE_KEY wajib diisi ketika FCM_ENABLED=true.',
        );
      }
    }

    return NotificationsConfig(
      fcmEnabled: fcmEnabled,
      fcmProjectId: fcmProjectId,
      fcmClientEmail: fcmClientEmail,
      fcmPrivateKey: fcmPrivateKey,
      fcmTokenUri: fcmTokenUri,
      fcmApiBaseUrl: fcmApiBaseUrl,
      fcmRequestTimeout: Duration(seconds: timeoutSeconds),
      fcmMaxRetryAttempts: maxRetries,
      fcmWorkerEnabled: workerEnabled,
      fcmWorkerPollInterval: Duration(seconds: workerIntervalSeconds),
      supabaseBroadcastEnabled: supabaseBroadcastEnabled,
      realtimeSignalPollInterval: Duration(milliseconds: signalPollMs),
      realtimeStreamHeartbeat: Duration(seconds: heartbeatSeconds),
      realtimeSessionRecheck: Duration(seconds: sessionRecheckSeconds),
    );
  }

  static String _validateFcmTokenUri(String rawValue) {
    final uri = Uri.tryParse(rawValue);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.toLowerCase() != 'oauth2.googleapis.com' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.path != '/token') {
      throw const FormatException(
        'FCM_TOKEN_URI harus berupa endpoint HTTPS resmi Google '
        '($officialFcmTokenUri).',
      );
    }
    return officialFcmTokenUri;
  }

  static String _validateFcmApiBaseUrl(String rawValue) {
    final uri = Uri.tryParse(rawValue);
    final normalizedPath = uri?.path.replaceFirst(RegExp(r'/+$'), '') ?? '';
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.toLowerCase() != 'fcm.googleapis.com' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        normalizedPath.isNotEmpty) {
      throw const FormatException(
        'FCM_API_BASE_URL harus berupa base URL HTTPS resmi Google '
        '($officialFcmApiBaseUrl).',
      );
    }
    return officialFcmApiBaseUrl;
  }
}

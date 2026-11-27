import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Konfigurasi publik build-time aplikasi Flutter (`--dart-define`).
///
/// Hanya memuat nilai publik (tanpa secret key backend/Supabase/Gemini/FCM).
class KcAppConfig {
  const KcAppConfig({
    required this.apiBaseUrl,
    required this.supabaseUrl,
    required this.authGoogleEnabled,
    this.authEmailLinkHost = '',
    this.requestTimeout = const Duration(seconds: 20),
  });

  factory KcAppConfig.fromEnvironment() {
    const rawApiBaseUrl = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: defaultApiBaseUrl,
    );
    const rawSupabaseUrl = String.fromEnvironment(
      'SUPABASE_URL',
      defaultValue: '',
    );
    const rawGoogleEnabled = bool.fromEnvironment(
      'AUTH_GOOGLE_ENABLED',
      defaultValue: false,
    );
    const rawEmailLinkHost = String.fromEnvironment(
      'AUTH_EMAIL_LINK_HOST',
      defaultValue: '',
    );

    return KcAppConfig(
      apiBaseUrl: rawApiBaseUrl.trim().isEmpty
          ? defaultApiBaseUrl
          : rawApiBaseUrl.trim(),
      supabaseUrl: rawSupabaseUrl.trim(),
      authGoogleEnabled: rawGoogleEnabled,
      authEmailLinkHost: rawEmailLinkHost.trim(),
    );
  }

  static const String defaultApiBaseUrl = 'http://10.0.2.2:8080';
  static const String apiPrefix = '/v1';
  static const String androidOAuthScheme = 'id.kantincerdas.oauth';

  final String apiBaseUrl;
  final String supabaseUrl;
  final bool authGoogleEnabled;
  final String authEmailLinkHost;
  final Duration requestTimeout;

  /// URI dasar endpoint `/v1` backend Shelf yang sudah dinormalisasi.
  Uri get apiV1BaseUri {
    final normalized = apiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    final parsed = Uri.parse(normalized);
    final path = parsed.path.replaceFirst(RegExp(r'/+$'), '');
    final nextPath = path.endsWith(apiPrefix) ? path : '$path$apiPrefix';
    return parsed.replace(path: nextPath);
  }

  /// Mengembalikan URI lengkap untuk path relatif di bawah `/v1`,
  /// contoh `resolveApiUri('/auth/login')` -> `<API_BASE_URL>/v1/auth/login`.
  Uri resolveApiUri(
    String relativePath, {
    Map<String, String>? queryParameters,
  }) {
    final cleanSegment = relativePath.startsWith('/')
        ? relativePath
        : '/$relativePath';
    final base = apiV1BaseUri;
    return base.replace(
      path: '${base.path}$cleanSegment',
      queryParameters: queryParameters == null || queryParameters.isEmpty
          ? null
          : queryParameters,
    );
  }

  Uri? get parsedSupabaseUri {
    if (supabaseUrl.isEmpty) return null;
    final parsed = Uri.tryParse(supabaseUrl);
    if (parsed == null ||
        !{'http', 'https'}.contains(parsed.scheme) ||
        parsed.host.isEmpty) {
      return null;
    }
    return parsed;
  }
}

final kcAppConfigProvider = Provider<KcAppConfig>(
  (ref) => KcAppConfig.fromEnvironment(),
);

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';

/// Kontrak repository autentikasi sesuai endpoint aktual `server/backend/lib/src/modules/auth/`.
abstract interface class AuthRepository {
  Future<AuthSessionDto> login({
    required String email,
    required String password,
  });

  Future<void> register({
    required String email,
    required String password,
    String? displayName,
  });

  Future<AuthSessionDto> verifyEmailLink({required String tokenHash});

  Future<void> resendVerificationEmail({required String email});

  Future<GoogleAuthConfigDto> getGoogleConfig();

  Future<AuthSessionDto> exchangeGoogleCode({
    required String code,
    required String codeVerifier,
    String? supabaseUrl,
  });

  Future<AuthSessionDto> refreshSession({required String refreshToken});

  Future<void> logout({required String accessToken});

  Future<AuthAccountDto> getMe({
    required String accessToken,
    bool fresh = false,
  });

  Future<AuthAccountDto> updateProfileName({
    required String accessToken,
    required String displayName,
  });

  Future<Uint8List?> getProfilePhoto({required String accessToken});

  Future<Uint8List> uploadProfilePhoto({
    required String accessToken,
    required Uint8List bytes,
    required String contentType,
  });

  Future<Uint8List> importGoogleProfilePhoto({required String accessToken});

  Future<void> requestAccountEmailChange({
    required String accessToken,
    required String currentPassword,
    required String newEmail,
  });

  Future<void> changeAccountPassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  });

  Future<void> confirmAccountEmailChange({required String tokenHash});

  Future<void> requestPasswordReset({required String email});

  Future<void> checkPasswordResetLink({required String tokenHash});

  Future<void> confirmPasswordReset({
    required String tokenHash,
    required String password,
  });
}

/// Implementasi HTTP repository Auth berkomunikasi langsung dengan `/v1/auth/*`.
class HttpAuthRepository implements AuthRepository {
  const HttpAuthRepository(this._client);

  final KcHttpClient _client;

  @override
  Future<AuthSessionDto> login({
    required String email,
    required String password,
  }) async {
    final data = await _client.postJson(
      '/auth/login',
      body: <String, Object?>{'email': email.trim(), 'password': password},
    );
    return AuthSessionDto.fromJson(_requireMap(data));
  }

  @override
  Future<void> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final trimmedName = displayName?.trim();
    await _client.postJson(
      '/auth/register',
      body: <String, Object?>{
        'email': email.trim(),
        'password': password,
        if (trimmedName != null && trimmedName.isNotEmpty)
          'display_name': trimmedName,
      },
    );
  }

  @override
  Future<AuthSessionDto> verifyEmailLink({required String tokenHash}) async {
    final data = await _client.postJson(
      '/auth/verify-email/link',
      body: <String, Object?>{'token_hash': tokenHash},
    );
    return AuthSessionDto.fromJson(_requireMap(data));
  }

  @override
  Future<void> resendVerificationEmail({required String email}) async {
    await _client.postJson(
      '/auth/verify-email/resend',
      body: <String, Object?>{'email': email.trim()},
    );
  }

  @override
  Future<GoogleAuthConfigDto> getGoogleConfig() async {
    final data = await _client.getJson(
      '/auth/google/config',
      deduplicate: true,
    );
    return GoogleAuthConfigDto.fromJson(_requireMap(data));
  }

  @override
  Future<AuthSessionDto> exchangeGoogleCode({
    required String code,
    required String codeVerifier,
    String? supabaseUrl,
  }) async {
    final trimmedSupabase = supabaseUrl?.trim();
    final data = await _client.postJson(
      '/auth/google/exchange',
      body: <String, Object?>{
        'code': code,
        'code_verifier': codeVerifier,
        if (trimmedSupabase != null && trimmedSupabase.isNotEmpty)
          'supabase_url': trimmedSupabase,
      },
    );
    return AuthSessionDto.fromJson(_requireMap(data));
  }

  @override
  Future<AuthSessionDto> refreshSession({required String refreshToken}) async {
    final data = await _client.postJson(
      '/auth/refresh',
      body: <String, Object?>{'refresh_token': refreshToken},
    );
    return AuthSessionDto.fromJson(_requireMap(data));
  }

  static const Duration _logoutTimeout = Duration(seconds: 4);

  @override
  Future<void> logout({required String accessToken}) async {
    await _client.postJson(
      '/auth/logout',
      bearerToken: accessToken,
      timeoutOverride: _logoutTimeout,
    );
  }

  @override
  Future<AuthAccountDto> getMe({
    required String accessToken,
    bool fresh = false,
  }) async {
    final data = await _client.getJson(
      '/auth/me',
      bearerToken: accessToken,
      deduplicate: !fresh,
    );
    return AuthAccountDto.fromJson(_requireMap(data));
  }

  @override
  Future<AuthAccountDto> updateProfileName({
    required String accessToken,
    required String displayName,
  }) async {
    final data = await _client.putJson(
      '/auth/profile',
      bearerToken: accessToken,
      body: <String, Object?>{'display_name': displayName.trim()},
    );
    return AuthAccountDto.fromJson(_requireMap(data));
  }

  @override
  Future<Uint8List?> getProfilePhoto({required String accessToken}) {
    return _client.getBytes(
      '/auth/profile/photo',
      bearerToken: accessToken,
      deduplicate: true,
    );
  }

  @override
  Future<Uint8List> uploadProfilePhoto({
    required String accessToken,
    required Uint8List bytes,
    required String contentType,
  }) {
    return _client.putBytes(
      '/auth/profile/photo',
      bytes: bytes,
      contentType: contentType,
      bearerToken: accessToken,
    );
  }

  @override
  Future<Uint8List> importGoogleProfilePhoto({required String accessToken}) {
    return _client.postBytes(
      '/auth/profile/photo/google',
      bearerToken: accessToken,
    );
  }

  @override
  Future<void> requestAccountEmailChange({
    required String accessToken,
    required String currentPassword,
    required String newEmail,
  }) async {
    final data = await _client.postJson(
      '/auth/account/email',
      bearerToken: accessToken,
      body: {'password': currentPassword, 'email': newEmail.trim()},
    );
    if (_requireMap(data)['next'] != 'check_email') {
      throw KcApiException.invalidResponse();
    }
  }

  @override
  Future<void> changeAccountPassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  }) async {
    await _client.postJson(
      '/auth/account/password',
      bearerToken: accessToken,
      body: {'password': currentPassword, 'new_password': newPassword},
    );
  }

  @override
  Future<void> confirmAccountEmailChange({required String tokenHash}) async {
    await _client.postJson(
      '/auth/account/email/confirm',
      body: {'token_hash': tokenHash},
    );
  }

  @override
  Future<void> requestPasswordReset({required String email}) async {
    await _client.postJson(
      '/auth/password-reset',
      body: <String, Object?>{'email': email.trim()},
    );
  }

  @override
  Future<void> checkPasswordResetLink({required String tokenHash}) async {
    await _client.postJson(
      '/auth/password-reset/check',
      body: <String, Object?>{'token_hash': tokenHash},
    );
  }

  @override
  Future<void> confirmPasswordReset({
    required String tokenHash,
    required String password,
  }) async {
    await _client.postJson(
      '/auth/password-reset/confirm',
      body: <String, Object?>{'token_hash': tokenHash, 'password': password},
    );
  }

  Map<String, Object?> _requireMap(Object? data) {
    if (data is Map) {
      return Map<String, Object?>.from(data);
    }
    throw KcApiException.invalidResponse();
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => HttpAuthRepository(ref.watch(kcHttpClientProvider)),
);

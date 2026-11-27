import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';

/// Role akun otoritatif yang berasal eksklusif dari backend Shelf (`/v1/auth`).
enum KcAccountRole {
  customer,
  owner,
  admin;

  static KcAccountRole fromWireValue(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'customer' => KcAccountRole.customer,
      'owner' => KcAccountRole.owner,
      'admin' => KcAccountRole.admin,
      _ => throw FormatException('Role akun tidak dikenal: $raw'),
    };
  }
}

/// DTO akun autentikasi sesuai `authAccountJson` pada backend Shelf.
class AuthAccountDto {
  const AuthAccountDto({
    required this.id,
    required this.email,
    required this.role,
    required this.hasPhoto,
    required this.canManageCredentials,
    required this.profileComplete,
    this.displayName,
    this.suggestedName,
    this.googlePhoto,
  });

  factory AuthAccountDto.fromJson(Map<String, Object?> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final email = (json['email'] as String?)?.trim() ?? '';
    final roleRaw = (json['role'] as String?)?.trim() ?? '';
    if (id.isEmpty || email.isEmpty || roleRaw.isEmpty) {
      throw const FormatException('Payload akun dari backend tidak lengkap.');
    }

    final googlePhotoRaw = (json['google_photo'] as String?)?.trim();
    final googlePhoto = googlePhotoRaw == null || googlePhotoRaw.isEmpty
        ? null
        : Uri.tryParse(googlePhotoRaw);

    return AuthAccountDto(
      id: id,
      email: email,
      role: KcAccountRole.fromWireValue(roleRaw),
      displayName: (json['display_name'] as String?)?.trim(),
      suggestedName: (json['suggested_name'] as String?)?.trim(),
      hasPhoto: json['has_photo'] == true,
      googlePhoto: googlePhoto,
      canManageCredentials: json['can_manage_credentials'] == true,
      profileComplete: json['profile_complete'] == true,
    );
  }

  final String id;
  final String email;
  final KcAccountRole role;
  final String? displayName;
  final String? suggestedName;
  final bool hasPhoto;
  final Uri? googlePhoto;
  final bool canManageCredentials;
  final bool profileComplete;
}

/// DTO sesi autentikasi sesuai `authSessionResponse` pada backend Shelf.
class AuthSessionDto {
  const AuthSessionDto({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.account,
  });

  factory AuthSessionDto.fromJson(Map<String, Object?> json) {
    final accessToken = (json['access_token'] as String?)?.trim() ?? '';
    final refreshToken = (json['refresh_token'] as String?)?.trim() ?? '';
    final expiresAtRaw = json['expires_at'] as String?;
    final expiresAt = expiresAtRaw == null
        ? null
        : DateTime.tryParse(expiresAtRaw);
    final accountRaw = json['account'];

    if (accessToken.isEmpty ||
        refreshToken.isEmpty ||
        expiresAt == null ||
        accountRaw is! Map) {
      throw const FormatException('Payload sesi dari backend tidak valid.');
    }

    return AuthSessionDto(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt.toUtc(),
      account: AuthAccountDto.fromJson(Map<String, Object?>.from(accountRaw)),
    );
  }

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final AuthAccountDto account;

  KcStoredSession toStoredSession() => KcStoredSession(
    accessToken: accessToken,
    refreshToken: refreshToken,
    expiresAt: expiresAt,
  );
}

/// DTO konfigurasi Google OAuth dari `GET /v1/auth/google/config`.
class GoogleAuthConfigDto {
  const GoogleAuthConfigDto({
    required this.googleEnabled,
    required this.supabaseUrl,
  });

  factory GoogleAuthConfigDto.fromJson(Map<String, Object?> json) {
    return GoogleAuthConfigDto(
      googleEnabled: json['google_enabled'] == true,
      supabaseUrl: (json['supabase_url'] as String?)?.trim() ?? '',
    );
  }

  final bool googleEnabled;
  final String supabaseUrl;
}

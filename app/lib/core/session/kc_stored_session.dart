class KcStoredSession {
  const KcStoredSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  factory KcStoredSession.fromJson(Map<String, Object?> json) {
    final accessToken = (json['access_token'] as String?)?.trim() ?? '';
    final refreshToken = (json['refresh_token'] as String?)?.trim() ?? '';
    final expiresAtRaw = json['expires_at'] as String?;
    final expiresAt = expiresAtRaw == null
        ? null
        : DateTime.tryParse(expiresAtRaw);

    if (accessToken.isEmpty || refreshToken.isEmpty || expiresAt == null) {
      throw const FormatException('Data sesi tersimpan tidak valid.');
    }

    return KcStoredSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt.toUtc(),
    );
  }

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool isExpiredAt(
    DateTime now, {
    Duration skew = const Duration(seconds: 30),
  }) {
    return !expiresAt.isAfter(now.toUtc().add(skew));
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt.toUtc().toIso8601String(),
  };
}

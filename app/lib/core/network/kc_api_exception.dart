/// Exception terstruktur untuk respons error API backend Shelf maupun jaringan.
class KcApiException implements Exception {
  const KcApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.reason,
    this.isNetworkError = false,
    this.isTimeout = false,
  });

  factory KcApiException.network() => const KcApiException(
    statusCode: 0,
    code: 'NETWORK_ERROR',
    message: 'Koneksi bermasalah. Periksa internetmu, lalu coba lagi.',
    isNetworkError: true,
  );

  factory KcApiException.timeout() => const KcApiException(
    statusCode: 0,
    code: 'REQUEST_TIMEOUT',
    message: 'Permintaan melebihi batas waktu. Periksa koneksi dan coba lagi.',
    isNetworkError: true,
    isTimeout: true,
  );

  factory KcApiException.invalidResponse({int statusCode = 500}) =>
      KcApiException(
        statusCode: statusCode,
        code: 'INVALID_RESPONSE',
        message: 'Terjadi gangguan pada server. Silakan coba lagi.',
      );

  final int statusCode;
  final String code;
  final String message;
  final String? reason;
  final bool isNetworkError;
  final bool isTimeout;

  String? get safeReason {
    final trimmed = reason?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  bool get isUnauthorized =>
      statusCode == 401 ||
      code == 'INVALID_SESSION' ||
      code == 'INVALID_CREDENTIALS';

  bool get isAccountInactive => code == 'ACCOUNT_INACTIVE';

  bool get isEmailNotVerified => code == 'EMAIL_NOT_VERIFIED';

  bool get isProfileIncomplete => code == 'PROFILE_INCOMPLETE';

  /// Pesan aman untuk ditampilkan ke pengguna tanpa membocorkan detail teknis.
  String get safeUserMessage {
    return switch (code) {
      'NETWORK_ERROR' =>
        'Koneksi bermasalah. Periksa internetmu, lalu coba lagi.',
      'REQUEST_TIMEOUT' =>
        'Koneksi bermasalah. Periksa internetmu, lalu coba lagi.',
      'INVALID_CREDENTIALS' =>
        'Email atau password tidak sesuai. Periksa kembali dan coba lagi.',
      'INVALID_SESSION' => 'Sesi kamu telah berakhir. Silakan masuk kembali.',
      'ACCOUNT_INACTIVE' =>
        'Akun ini sedang dinonaktifkan dan tidak dapat digunakan untuk masuk.',
      'EMAIL_NOT_VERIFIED' =>
        'Email belum terverifikasi. Buka tautan verifikasi di email kamu.',
      'PROFILE_INCOMPLETE' => 'Lengkapi foto profil untuk melanjutkan.',
      'PROVIDER_MANAGED' =>
        'Akun ini dikelola melalui Google. Gunakan pemulihan akun Google.',
      'GOOGLE_DISABLED' => 'Login dengan Google belum tersedia saat ini.',
      'INVALID_CODE' =>
        'Tautan tidak valid, sudah digunakan, atau telah kedaluwarsa.',
      'AUTH_RATE_LIMITED' =>
        'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
      _ =>
        message.trim().isNotEmpty
            ? message.trim()
            : 'Terjadi kesalahan. Silakan coba lagi.',
    };
  }

  @override
  String toString() => 'KcApiException($statusCode, $code)';
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Melacak generasi sesi autentikasi secara monotonik di memori proses.
///
/// Digunakan oleh seluruh operasi asinkron (controller, SSE, refresh token,
/// route loader) untuk memastikan respons terlambat dari sesi lama tidak pernah
/// menulis ke state atau storage setelah logout, pencabutan sesi, atau ganti akun.
class KcSessionEpoch {
  int _generation = 0;
  String? _activeAccountId;
  bool _isTerminating = false;

  int get current => _generation;
  String? get activeAccountId => _activeAccountId;
  bool get isTerminating => _isTerminating;

  /// Memulai sesi baru untuk [accountId] dan memajukan generasi.
  int beginSession(String accountId) {
    _isTerminating = false;
    _activeAccountId = accountId;
    return ++_generation;
  }

  /// Mengunci sesi saat proses logout / terminasi dimulai.
  ///
  /// Memajukan generasi seketika agar seluruh operasi in-flight lama dibuang
  /// dan refresh token baru ditolak selama terminasi berlangsung.
  int beginTermination() {
    _isTerminating = true;
    _activeAccountId = null;
    return ++_generation;
  }

  /// Menyelesaikan fase terminasi (generasi tetap berada pada nilai baru).
  void finishTermination() {
    _isTerminating = false;
  }

  /// Menginvalidasi generasi saat ini (misal sesi kadaluwarsa / dicabut paksa).
  int invalidate({String? nextAccountId}) {
    _isTerminating = false;
    _activeAccountId = nextAccountId;
    return ++_generation;
  }

  /// Memeriksa apakah [capturedGeneration] masih sah untuk menulis state/storage.
  bool isValid(int capturedGeneration, {String? expectedAccountId}) {
    if (_isTerminating || capturedGeneration != _generation) {
      return false;
    }
    if (expectedAccountId != null && _activeAccountId != expectedAccountId) {
      return false;
    }
    return true;
  }
}

final kcSessionEpochProvider = Provider<KcSessionEpoch>(
  (ref) => KcSessionEpoch(),
);

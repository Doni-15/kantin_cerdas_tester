import 'package:kantin_cerdas/core/session/kc_session_clear_result.dart';

/// Hasil eksplisit proses terminasi sesi/logout (`B1` & `B2`).
class KcLogoutResult {
  const KcLogoutResult({
    required this.localSessionTerminated,
    required this.remoteRevocationConfirmed,
    required this.deviceRevocationConfirmed,
    required this.clearResult,
    this.statusMessage,
    this.errorMessage,
  });

  final bool localSessionTerminated;
  final bool remoteRevocationConfirmed;
  final bool deviceRevocationConfirmed;
  final KcSessionClearResult clearResult;
  final String? statusMessage;
  final String? errorMessage;
}

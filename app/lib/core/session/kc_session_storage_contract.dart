import 'package:kantin_cerdas/core/session/kc_session_clear_result.dart';
import 'package:kantin_cerdas/core/session/kc_stored_session.dart';

abstract interface class KcSessionStorage {
  Future<KcStoredSession?> read();
  Future<void> write(KcStoredSession session);
  Future<void> clear();
  Future<bool> markLogoutPending();
  Future<KcSessionClearResult> clearSafely();
}

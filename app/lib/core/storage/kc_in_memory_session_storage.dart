import 'package:kantin_cerdas/core/session/kc_session_clear_result.dart';
import 'package:kantin_cerdas/core/session/kc_stored_session.dart';
import 'package:kantin_cerdas/core/session/kc_session_storage_contract.dart';

class InMemoryKcSessionStorage implements KcSessionStorage {
  KcStoredSession? _session;
  bool _logoutPending = false;

  @override
  Future<KcStoredSession?> read() async {
    if (_logoutPending) {
      _session = null;
      _logoutPending = false;
      return null;
    }
    return _session;
  }

  @override
  Future<void> write(KcStoredSession session) async {
    _logoutPending = false;
    _session = session;
  }

  @override
  Future<void> clear() async {
    await clearSafely();
  }

  @override
  Future<bool> markLogoutPending() async {
    _logoutPending = true;
    _session = null;
    return true;
  }

  @override
  Future<KcSessionClearResult> clearSafely() async {
    _session = null;
    _logoutPending = false;
    return const KcSessionClearResult(clearedPersistedStorage: true);
  }
}

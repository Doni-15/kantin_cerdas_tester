import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class CredentialsController {
  CredentialsController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._mutationGuard,
    required this._clearPreviousBearer,
    required bool Function() isLoggingOut,
  }) : _readIsLoggingOut = isLoggingOut;

  final Ref Function() _readRef;
  Ref get _ref => _readRef();
  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final AuthMutationGuard _mutationGuard;
  final void Function() _clearPreviousBearer;
  final bool Function() _readIsLoggingOut;

  AuthState get _state => _readState();
  set _state(AuthState value) => _writeState(value);

  AuthRepository get _repository => _ref.read(authRepositoryProvider);
  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);
  bool get _mutationInFlight => _mutationGuard.mutationInFlight;
  bool get _isLoggingOut => _readIsLoggingOut();

  Future<String?> changeAccountEmail(String currentPassword, String newEmail) =>
      _changeAccountCredentials(
        (repository, token) => repository.requestAccountEmailChange(
          accessToken: token,
          currentPassword: currentPassword,
          newEmail: newEmail,
        ),
      );

  Future<String?> changeAccountPassword(
    String currentPassword,
    String newPassword,
  ) => _changeAccountCredentials(
    (repository, token) => repository.changeAccountPassword(
      accessToken: token,
      currentPassword: currentPassword,
      newPassword: newPassword,
    ),
  );

  Future<String?> _changeAccountCredentials(
    Future<void> Function(AuthRepository repository, String token) change,
  ) async {
    final session = _state.session;
    if (!_state.isAuthenticated || session == null) {
      return 'Masuk kembali untuk mengubah kredensial akun.';
    }
    if (!session.account.canManageCredentials) {
      return 'Akun ini dikelola melalui Google.';
    }
    return _runCredentialAction((repository, _) async {
      try {
        await change(repository, session.accessToken);
      } on KcApiException catch (error) {
        if (error.code == 'INVALID_CREDENTIALS') {
          throw const KcApiException(
            statusCode: 401,
            code: 'CURRENT_PASSWORD_MISMATCH',
            message: 'Kata sandi saat ini tidak cocok.',
          );
        }
        rethrow;
      }
    });
  }

  Future<String?> confirmAccountEmailChange(String tokenHash) {
    final accountId = _state.account?.id;
    return _runCredentialAction((repository, isCurrent) async {
      await repository.confirmAccountEmailChange(tokenHash: tokenHash);
      final token = isCurrent() ? _state.session?.accessToken : null;
      if (token == null || accountId == null) return;
      final AuthAccountDto updated;
      try {
        updated = await repository.getMe(accessToken: token, fresh: true);
      } on KcApiException {
        // Konfirmasi diterima. Kegagalan refresh profil tidak membatalkannya.
        return;
      } on FormatException {
        return;
      }

      if (!isCurrent() ||
          updated.id != accountId ||
          _state.account?.id != accountId) {
        return;
      }

      final session = _state.session;
      if (session == null || session.accessToken != token) return;

      if (updated.role != session.account.role ||
          updated.profileComplete != session.account.profileComplete) {
        _clearPreviousBearer();
        _sessionEpoch.beginSession(accountId);
      }

      _state = _state.copyWith(
        screen: updated.profileComplete
            ? AuthScreen.authenticated
            : AuthScreen.registerStep2,
        account: updated,

        session: AuthSessionDto(
          accessToken: session.accessToken,
          refreshToken: session.refreshToken,
          expiresAt: session.expiresAt,
          account: updated,
        ),
      );
    });
  }

  Future<String?> _runCredentialAction(
    Future<void> Function(AuthRepository repository, bool Function() isCurrent)
    run,
  ) async {
    if (_isLoggingOut) return 'Sesi akun telah berubah. Masuk kembali.';
    if (_mutationInFlight) {
      return 'Tunggu tindakan akun yang sedang berlangsung.';
    }
    final scope = _ref;
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    final operation = _mutationGuard.begin();
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, scope, epoch, startEpoch);

    try {
      await run(_repository, isCurrent);
      return isCurrent() ? null : 'Sesi akun telah berubah. Masuk kembali.';
    } on KcApiException catch (error) {
      return isCurrent()
          ? error.safeUserMessage
          : 'Sesi akun telah berubah. Masuk kembali.';
    } catch (_) {
      return isCurrent()
          ? 'Tindakan akun belum dapat diselesaikan. Coba lagi.'
          : 'Sesi akun telah berubah. Masuk kembali.';
    } finally {
      _mutationGuard.release(operation);
    }
  }
}

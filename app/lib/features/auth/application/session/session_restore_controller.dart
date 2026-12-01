import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class SessionRestoreController {
  SessionRestoreController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._mutationGuard,
    required this._applyVerifiedSession,
    required this._forceSessionExpired,
    required bool Function() isLoggingOut,
  }) : _readIsLoggingOut = isLoggingOut;

  final Ref Function() _readRef;
  Ref get _ref => _readRef();
  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final AuthMutationGuard _mutationGuard;
  final bool Function() _readIsLoggingOut;

  final Future<void> Function(
    AuthSessionDto session,
    int expectedEpoch, {
    required bool Function() isCurrent,
    required bool persist,
  })
  _applyVerifiedSession;

  final Future<void> Function({String? message}) _forceSessionExpired;

  AuthState get _state => _readState();
  set _state(AuthState value) => _writeState(value);

  AuthRepository get _repository => _ref.read(authRepositoryProvider);
  KcSessionStorage get _storage => _ref.read(kcSessionStorageProvider);
  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);
  bool get _mutationInFlight => _mutationGuard.mutationInFlight;
  bool get _isLoggingOut => _readIsLoggingOut();

  /// Memulihkan sesi tersimpan (bila ada) dan memvalidasinya langsung ke backend.
  Future<void> restoreSession() async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(isInitializing: true, errorMessage: null);

    try {
      final stored = await _storage.read();
      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      if (stored == null) {
        _state = _state.copyWith(
          isInitializing: false,
          screen: AuthScreen.login,
        );
        return;
      }

      AuthSessionDto? activeSession;
      if (!stored.isExpiredAt(DateTime.now())) {
        try {
          final account = await _repository.getMe(
            accessToken: stored.accessToken,
          );

          activeSession = AuthSessionDto(
            accessToken: stored.accessToken,
            refreshToken: stored.refreshToken,
            expiresAt: stored.expiresAt,
            account: account,
          );
        } on KcApiException catch (error) {
          if (!error.isUnauthorized) rethrow;
        }
      }

      if (!isCurrent()) return;
      if (activeSession == null) {
        activeSession = await _repository.refreshSession(
          refreshToken: stored.refreshToken,
        );

        if (!isCurrent()) return;
        await _storage.write(activeSession.toStoredSession());
        if (!isCurrent()) return;
      }

      await _applyVerifiedSession(
        activeSession,
        startEpoch,
        isCurrent: isCurrent,
        persist: false,
      );
    } on KcApiException catch (error) {
      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      if (error.isUnauthorized ||
          error.isAccountInactive ||
          error.isEmailNotVerified) {
        await _forceSessionExpired(message: error.safeUserMessage);
      } else {
        _state = _state.copyWith(
          isInitializing: false,
          errorMessage: error.safeUserMessage,
        );
      }
    } catch (_) {
      if (!isCurrent() || _isLoggingOut) {
        return;
      }
      _state = _state.copyWith(
        isInitializing: false,
        errorMessage: 'Gagal memulihkan sesi. Silakan masuk kembali.',
      );
    } finally {
      _mutationGuard.release(operation);
    }
  }
}

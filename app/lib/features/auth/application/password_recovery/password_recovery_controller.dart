import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class PasswordRecoveryController {
  PasswordRecoveryController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._mutationGuard,
    required this._openPasswordResetLink,
    required bool Function() isLoggingOut,
  }) : _readIsLoggingOut = isLoggingOut;

  final Ref Function() _readRef;
  Ref get _ref => _readRef();
  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final AuthMutationGuard _mutationGuard;
  final Future<void> Function(String) _openPasswordResetLink;
  final bool Function() _readIsLoggingOut;

  AuthState get _state => _readState();

  set _state(AuthState value) => _writeState(value);

  AuthRepository get _repository =>
      _ref.read(authRepositoryProvider);

  KcSessionEpoch get _sessionEpoch =>
      _ref.read(kcSessionEpochProvider);

  bool get _mutationInFlight => _mutationGuard.mutationInFlight;

  bool get _isLoggingOut => _readIsLoggingOut();

  /// Meminta tautan pemulihan password ke `POST /v1/auth/password-reset`.
  Future<void> requestPasswordReset(String email) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(
      isSubmitting: true,
      forgotPasswordSubmitted: false,
      errorMessage: null,
    );
    try {
      await _repository.requestPasswordReset(email: email.trim());
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isSubmitting: false,
        forgotPasswordSubmitted: true,
      );
    } on KcApiException catch (error) {
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isSubmitting: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isSubmitting: false,
        errorMessage: 'Gagal memproses permintaan pemulihan password.',
      );
    } finally {
      _mutationGuard.release(operation);
    }
  }

  /// Memverifikasi keabsahan `token_hash` tautan reset melalui
  /// `POST /v1/auth/password-reset/check` sebelum membuka form reset.
  Future<void> openPasswordResetLink(String tokenHash) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(
      isSubmitting: true,
      screen: AuthScreen.resetPassword,
      resetPasswordViewState: ResetPasswordViewState.checking,
      activeResetTokenHash: null,
      errorMessage: null,
    );
    try {
      if (tokenHash.isEmpty) {
        throw const KcApiException(
          statusCode: 400,
          code: 'INVALID_CODE',
          message: '',
        );
      }
      await _repository.checkPasswordResetLink(tokenHash: tokenHash);
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.resetPassword,
        resetPasswordViewState: ResetPasswordViewState.valid,
        activeResetTokenHash: tokenHash,
      );
    } on KcApiException catch (error) {
      if (!isCurrent()) return;
      final invalid =
          error.code == 'INVALID_CODE' || error.code == 'INVALID_INPUT';
      _state = _state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.resetPassword,
        resetPasswordViewState: invalid
            ? ResetPasswordViewState.invalidLink
            : ResetPasswordViewState.checkFailed,
        activeResetTokenHash: invalid ? null : tokenHash,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.resetPassword,
        resetPasswordViewState: ResetPasswordViewState.checkFailed,
        activeResetTokenHash: tokenHash,
        errorMessage: 'Tautan belum dapat diperiksa. Coba lagi.',
      );
    } finally {
      _mutationGuard.release(operation);
    }
  }

  Future<void> retryPasswordResetLink() async {
    final hash = _state.activeResetTokenHash;
    if (hash != null) await _openPasswordResetLink(hash);
  }

  /// Menyimpan password baru ke `POST /v1/auth/password-reset/confirm`.
  Future<void> confirmPasswordReset(String newPassword) async {
    final tokenHash = _state.activeResetTokenHash;
    if (_mutationInFlight ||
        _isLoggingOut ||
        _state.resetPasswordViewState != ResetPasswordViewState.valid ||
        tokenHash == null ||
        tokenHash.isEmpty) {
      return;
    }
    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      await _repository.confirmPasswordReset(
        tokenHash: tokenHash,
        password: newPassword,
      );
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isSubmitting: false,
        resetPasswordViewState: ResetPasswordViewState.success,
        activeResetTokenHash: null,
      );
    } on KcApiException catch (error) {
      if (!isCurrent()) return;
      final isInvalidToken = error.code == 'INVALID_CODE';
      _state = _state.copyWith(
        isSubmitting: false,
        resetPasswordViewState: isInvalidToken
            ? ResetPasswordViewState.invalidLink
            : ResetPasswordViewState.valid,
        activeResetTokenHash: isInvalidToken ? null : tokenHash,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isSubmitting: false,
        errorMessage: 'Gagal menyimpan password baru. Silakan coba lagi.',
      );
    } finally {
      _mutationGuard.release(operation);
    }
  }
}
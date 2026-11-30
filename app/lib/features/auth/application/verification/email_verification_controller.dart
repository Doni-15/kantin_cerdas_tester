import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class EmailVerificationController {
  EmailVerificationController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._mutationGuard,
    required this._applyVerifiedSession,
    required this._verifyEmailLink,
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

  final Future<void> Function(String) _verifyEmailLink;

  String? _verificationToken;
  AuthState get _state => _readState();

  set _state(AuthState value) => _writeState(value);

  AuthRepository get _repository => _ref.read(authRepositoryProvider);
  KcSessionStorage get _storage => _ref.read(kcSessionStorageProvider);
  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);
  bool get _mutationInFlight => _mutationGuard.mutationInFlight;
  bool get _isLoggingOut => _readIsLoggingOut();

  void clearVerificationToken() {
    _verificationToken = null;
  }

  /// Memproses tautan verifikasi email (`token_hash`) ke `POST /v1/auth/verify-email/link`.
  Future<void> verifyEmailLink(String tokenHash) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(
      isCheckingVerification: true,
      errorMessage: null,
      statusMessage: null,
    );

    try {
      final session = await _repository.verifyEmailLink(tokenHash: tokenHash);
      if (!isCurrent() || _isLoggingOut) {
        return;
      }
      await _applyVerifiedSession(
        session,
        startEpoch,
        isCurrent: isCurrent,
        persist: true,
      );

    } 
    on KcApiException catch (error) {
      if (!isCurrent()) return;

      _state = _state.copyWith(
        isCheckingVerification: false,
        screen: AuthScreen.verifyEmail,
        errorMessage: error.safeUserMessage,
      );
    } 
    catch (_) {
      if (!isCurrent()) return;

      _state = _state.copyWith(
        isCheckingVerification: false,
        errorMessage: 'Gagal memverifikasi tautan email. Coba lagi.',
      );
    } 
    finally {
      _mutationGuard.release(operation);
    }
  }

  void openVerificationLink(String? hash) {
    if (_isLoggingOut) return;
    _verificationToken = hash;
    _state = _state.copyWith(
      screen: AuthScreen.verifyEmail,
      errorMessage: null,
      statusMessage: 'Tekan Saya sudah verifikasi untuk melanjutkan.',
    );
  }

  /// Meminta backend memeriksa status verifikasi aktual tanpa menetapkan
  /// status verified secara lokal di UI.
  Future<void> checkEmailVerificationStatus() async {
    if (_mutationInFlight || _isLoggingOut) return;
    final hash = _verificationToken;
    if (hash != null) {
      await _verifyEmailLink(hash);
      return;
    }

    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(
      isCheckingVerification: true,
      errorMessage: null,
      statusMessage: null,
    );

    try {
      final stored = await _storage.read();

      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      if (stored == null) {
        _state = _state.copyWith(
          isCheckingVerification: false,
          statusMessage:
            'Buka tautan verifikasi dari email kamu. Jika sudah memverifikasi di perangkat lain, masuk kembali untuk memeriksa akun.',
        );
        return;
      }

      final account = await _repository.getMe(accessToken: stored.accessToken);
      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      final expected = _state.pendingVerificationEmail ?? _state.registrationEmail;
      if (expected == null || expected.toLowerCase() != account.email.toLowerCase()) {
        _state = _state.copyWith(
          isCheckingVerification: false,
          statusMessage: 'Masuk dengan akun yang baru kamu verifikasi.',
        );
        return;
      }

      final session = AuthSessionDto(
        accessToken: stored.accessToken,
        refreshToken: stored.refreshToken,
        expiresAt: stored.expiresAt,
        account: account,
      );
      await _applyVerifiedSession(
        session,
        startEpoch,
        isCurrent: isCurrent,
        persist: false,
      );

    } 
    on KcApiException catch (error) {
      if (!isCurrent()) return;

      _state = _state.copyWith(
        isCheckingVerification: false,
        errorMessage: error.safeUserMessage,
      );
    } 
    catch (_) {
      if (!isCurrent()) return;

      _state = _state.copyWith(
        isCheckingVerification: false,
        errorMessage: 'Tidak dapat memeriksa status verifikasi saat ini.',
      );
    } 
    finally {
      _mutationGuard.release(operation);
    }
  }

  /// Mengirim ulang tautan verifikasi email melalui `POST /v1/auth/verify-email/resend`.
  Future<void> resendVerificationEmail() async {
    final targetEmail = _state.pendingVerificationEmail ?? _state.registrationEmail ?? '';

    if (_mutationInFlight || _isLoggingOut || targetEmail.isEmpty) return;
    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);

    _state = _state.copyWith(
      isResendingVerification: true,
      errorMessage: null,
      statusMessage: null,
    );

    try {
      await _repository.resendVerificationEmail(email: targetEmail);
      if (!isCurrent()) return;

      _state = _state.copyWith(
        isResendingVerification: false,
        statusMessage: 'Tautan verifikasi baru telah dikirim ulang.',
      );
    } 
    on KcApiException catch (error) {
      if (!isCurrent()) return;

      _state = _state.copyWith(
        isResendingVerification: false,
        errorMessage: error.safeUserMessage,
      );

    } 
    catch (_) {
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isResendingVerification: false,
        errorMessage: 'Gagal mengirim ulang email verifikasi.',
      );
    } 
    finally {
      _mutationGuard.release(operation);
    }
  }
}
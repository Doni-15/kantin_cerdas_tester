import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class RegistrationController {
  RegistrationController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._mutationGuard,
    required bool Function() isLoggingOut,
  }) : _readIsLoggingOut = isLoggingOut;

  final Ref Function() _readRef;
  Ref get _ref => _readRef();
  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final AuthMutationGuard _mutationGuard;
  final bool Function() _readIsLoggingOut;

  AuthState get _state => _readState();
  set _state(AuthState value) => _writeState(value);
  
  AuthRepository get _repository => _ref.read(authRepositoryProvider);
  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);
  bool get _mutationInFlight => _mutationGuard.mutationInFlight;
  bool get _isLoggingOut => _readIsLoggingOut();

  /// Registrasi Langkah 1 via email & password ke `POST /v1/auth/register`.
  /// Draft non-sensitif (nama, email) disimpan sementara di memori; password tidak disimpan.
  Future<void> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    final cleanName = fullName.trim();
    final cleanEmail = email.trim();
    _state = _state.copyWith(
      isSubmitting: true,
      errorMessage: null,
      statusMessage: null,
      registrationFullName: cleanName,
      registrationEmail: cleanEmail,
    );
    try {
      await _repository.register(
        email: cleanEmail,
        password: password,
        displayName: cleanName,
      );
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.verifyEmail,
        pendingVerificationEmail: cleanEmail,
        statusMessage: 'Tautan verifikasi telah dikirim ke email kamu.',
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
        errorMessage: 'Pendaftaran gagal diproses. Silakan coba lagi.',
      );
    } finally {
      _mutationGuard.release(operation);
    }
  }
}
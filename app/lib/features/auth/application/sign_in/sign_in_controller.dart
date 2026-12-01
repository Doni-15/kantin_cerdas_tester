import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class SignInController {
  SignInController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._mutationGuard,
    required this._applyVerifiedSession,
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

  int _inactiveNoticeSeq = 0;
  AuthState get _state => _readState();

  set _state(AuthState value) => _writeState(value);

  AuthRepository get _repository => _ref.read(authRepositoryProvider);
  KcAppConfig get _config => _ref.read(kcAppConfigProvider);
  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);
  bool get _mutationInFlight => _mutationGuard.mutationInFlight;
  bool get _isLoggingOut => _readIsLoggingOut();

  /// Login via email dan password ke `POST /v1/auth/login`.
  Future<void> login({required String email, required String password}) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    final cleanEmail = email.trim();

    _state = _state.copyWith(
      isSubmitting: true,
      errorMessage: null,
      statusMessage: null,
      inactiveAccountNotice: null,
    );

    try {
      final session = await _repository.login(
        email: cleanEmail,
        password: password,
      );

      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      await _applyVerifiedSession(
        session,
        startEpoch,
        isCurrent: isCurrent,
        persist: true,
      );
    } on KcApiException catch (error) {
      if (!isCurrent()) return;

      if (error.isEmailNotVerified) {
        _state = _state.copyWith(
          isSubmitting: false,
          screen: AuthScreen.verifyEmail,
          pendingVerificationEmail: cleanEmail,
          errorMessage: error.safeUserMessage,
        );
      } else if (error.isAccountInactive) {
        _state = _state.copyWith(
          isSubmitting: false,
          errorMessage: null,
          inactiveAccountNotice: AccountInactiveNotice(
            id: ++_inactiveNoticeSeq,
            message: error.safeUserMessage,
            reason: error.safeReason,
          ),
        );
      } else {
        _state = _state.copyWith(
          isSubmitting: false,
          errorMessage: error.safeUserMessage,
        );
      }
    } catch (_) {
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isSubmitting: false,
        errorMessage: 'Terjadi kesalahan saat masuk. Silakan coba lagi.',
      );
    } finally {
      _mutationGuard.release(operation);
    }
  }

  Future<void> startGoogleLogin() async {
    if (_mutationInFlight || _isLoggingOut) return;

    if (!_config.authGoogleEnabled) {
      _state = _state.copyWith(
        errorMessage: 'Login dengan Google belum tersedia saat ini.',
      );
      return;
    }

    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(isGoogleSubmitting: true, errorMessage: null);

    try {
      final config = await _repository.getGoogleConfig();
      if (!isCurrent()) return;

      final server = Uri.parse(config.supabaseUrl);
      final client = _config.parsedSupabaseUri ?? server;
      const local = {'localhost', '127.0.0.1', '10.0.2.2', '::1'};

      final localPair =
          client.scheme == 'http' &&
          server.scheme == 'http' &&
          local.contains(client.host) &&
          local.contains(server.host) &&
          client.port == server.port;

      if (!config.googleEnabled ||
          !(localPair ||
              (client.scheme == 'https' && client.origin == server.origin))) {
        throw const FormatException();
      }

      await _ref
          .read(authPlatformProvider)
          .launchGoogle(Uri.parse(client.origin));
    } on KcApiException catch (e) {
      if (isCurrent()) {
        _state = _state.copyWith(errorMessage: e.safeUserMessage);
      }
    } catch (_) {
      if (isCurrent()) {
        _state = _state.copyWith(
          errorMessage: 'Tidak dapat membuka login Google. Coba lagi.',
        );
      }
    } finally {
      if (isCurrent()) {
        _state = _state.copyWith(isGoogleSubmitting: false);
      }
      _mutationGuard.release(operation);
    }
  }

  Future<void> handleGoogleCallback(Uri uri) async {
    if (!_config.authGoogleEnabled ||
        _mutationInFlight ||
        _isLoggingOut ||
        !(_state.screen == AuthScreen.login ||
            _state.screen == AuthScreen.registerStep1)) {
      return;
    }

    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(
      isGoogleSubmitting: true,
      errorMessage: null,
      statusMessage: null,
      inactiveAccountNotice: null,
    );

    try {
      final result = await _ref
          .read(authPlatformProvider)
          .consumeGoogleCallback(uri);

      if (result == null || !isCurrent() || _isLoggingOut) {
        if (_ref.mounted && !_isLoggingOut && _mutationGuard.owns(operation)) {
          _state = _state.copyWith(isGoogleSubmitting: false);
        }
        return;
      }

      await _exchangeGooglePkceLocked(
        operation: operation,
        startEpoch: startEpoch,
        isCurrent: isCurrent,
        code: result.code,
        codeVerifier: result.codeVerifier,
        origin: result.origin,
      );
    } catch (_) {
      if (isCurrent() && !_isLoggingOut) {
        _state = _state.copyWith(
          isGoogleSubmitting: false,
          errorMessage: 'Gagal memproses login Google. Coba lagi.',
        );
      }
    } finally {
      _mutationGuard.release(operation);
    }
  }

  /// Menukar auth code OAuth Google PKCE ke `POST /v1/auth/google/exchange`.
  Future<void> exchangeGooglePkce({
    required String code,
    required String codeVerifier,
    String? origin,
  }) async {
    if (_mutationInFlight || _isLoggingOut) return;
    if (!_config.authGoogleEnabled) {
      _state = _state.copyWith(
        errorMessage: 'Login dengan Google belum tersedia saat ini.',
      );
      return;
    }

    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(
      isGoogleSubmitting: true,
      errorMessage: null,
      statusMessage: null,
      inactiveAccountNotice: null,
    );
    try {
      await _exchangeGooglePkceLocked(
        operation: operation,
        startEpoch: startEpoch,
        isCurrent: isCurrent,
        code: code,
        codeVerifier: codeVerifier,
        origin: origin,
      );
    } finally {
      _mutationGuard.release(operation);
    }
  }

  Future<void> _exchangeGooglePkceLocked({
    required Object operation,
    required int startEpoch,
    required bool Function() isCurrent,
    required String code,
    required String codeVerifier,
    String? origin,
  }) async {
    try {
      final session = await _repository.exchangeGoogleCode(
        code: code,
        codeVerifier: codeVerifier,
        supabaseUrl:
            origin ??
            (_config.supabaseUrl.isEmpty ? null : _config.supabaseUrl),
      );

      if (!isCurrent() || _isLoggingOut) {
        if (_ref.mounted && !_isLoggingOut && _mutationGuard.owns(operation)) {
          _state = _state.copyWith(isGoogleSubmitting: false);
        }
        return;
      }
      await _applyVerifiedSession(
        session,
        startEpoch,
        isCurrent: isCurrent,
        persist: true,
      );
    } on KcApiException catch (error) {
      if (!isCurrent()) return;
      if (error.isAccountInactive) {
        _state = _state.copyWith(
          isGoogleSubmitting: false,
          errorMessage: null,
          inactiveAccountNotice: AccountInactiveNotice(
            id: ++_inactiveNoticeSeq,
            message: error.safeUserMessage,
            reason: error.safeReason,
          ),
        );
      } else {
        _state = _state.copyWith(
          isGoogleSubmitting: false,
          errorMessage: error.safeUserMessage,
        );
      }
    } catch (_) {
      if (!isCurrent()) return;
      _state = _state.copyWith(
        isGoogleSubmitting: false,
        errorMessage: 'Gagal memproses login Google. Silakan coba lagi.',
      );
    }
  }
}

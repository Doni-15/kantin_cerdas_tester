import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class SessionRefreshController {
  SessionRefreshController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._readInstallEpoch,
    required this._forceSessionExpired,
    required bool Function() isLoggingOut,
  }) : _readIsLoggingOut = isLoggingOut;

  final Ref Function() _readRef;
  Ref get _ref => _readRef();
  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final int? Function() _readInstallEpoch;
  final bool Function() _readIsLoggingOut;
  final Future<void> Function({String? message}) _forceSessionExpired;

  String? _previousBearer;
  ({KcSessionEpoch session, int epoch, Future<String?> future})? _refresh;

  AuthState get _state => _readState();

  set _state(AuthState value) => _writeState(value);

  AuthRepository get _repository => _ref.read(authRepositoryProvider);
  KcSessionStorage get _storage => _ref.read(kcSessionStorageProvider);
  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);
  int? get _installEpoch => _readInstallEpoch();
  bool get _isLoggingOut => _readIsLoggingOut();

  void clearPreviousBearer() {
    _previousBearer = null;
  }

  void clearRefreshInFlight() {
    _refresh = null;
  }

  /// Single-flight runtime access-token refresh (`B6`).
  ///
  /// - Mencegah refresh storm saat banyak request `401` datang bersamaan.
  /// - Tidak berjalan ketika logout berlangsung.
  /// - Tidak menghidupkan kembali sesi lama bila refresh selesai terlambat.
  /// - Membedakan kegagalan jaringan (pertahankan sesi) dari sesi invalid/dicabut.
  Future<String?> refreshSessionIfNeeded({
    String? failedBearerToken,
    int? expectedEpoch,
    void Function(String nextBearerToken)? onTokenRefreshed,
  }) async {
    if (!_ref.mounted ||
        _installEpoch != null ||
        _isLoggingOut ||
        _sessionEpoch.isTerminating) {
      return null;
    }

    final currentSession = _state.session;
    final currentAccount = _state.account;

    if (currentSession == null || currentAccount == null) {
      return null;
    }

    final sessionEpoch = _sessionEpoch;
    final currentEpoch = sessionEpoch.current;
    if (expectedEpoch != null && expectedEpoch != currentEpoch) {
      return null;
    }

    // Jika request lain baru saja menyegarkan token ke nilai baru, pakai langsung.
    if (failedBearerToken != null &&
        failedBearerToken.isNotEmpty &&
        currentSession.accessToken != failedBearerToken) {
      if (failedBearerToken != _previousBearer) return null;

      if (!currentSession.toStoredSession().isExpiredAt(DateTime.now())) {
        return currentSession.accessToken;
      }
    }

    final activeRefresh = _refresh;
    if (activeRefresh != null &&
        identical(activeRefresh.session, sessionEpoch) &&
        activeRefresh.epoch == currentEpoch) {
      return activeRefresh.future;
    }

    final startEpoch = currentEpoch;
    final startAccountId = currentAccount.id;
    final refreshToken = currentSession.refreshToken;

    if (refreshToken.isEmpty) {
      return null;
    }

    final completion = Completer<String?>();
    final future = completion.future;
    _refresh = (session: sessionEpoch, epoch: startEpoch, future: future);

    bool isCurrent() =>
        identical(_refresh?.future, future) &&
        _ref.mounted &&
        identical(_sessionEpoch, sessionEpoch) &&
        sessionEpoch.isValid(startEpoch, expectedAccountId: startAccountId) &&
        _installEpoch == null &&
        !_isLoggingOut;

    Future<String?> runRefresh() async {
      try {
        final refreshed = await _repository.refreshSession(
          refreshToken: refreshToken,
        );

        if (!isCurrent()) {
          return null;
        }

        if (refreshed.account.id != startAccountId) {
          throw KcApiException.invalidResponse();
        }

        try {
          await _storage.write(refreshed.toStoredSession());
        } catch (_) {
          throw const KcApiException(
            statusCode: 0,
            code: 'SESSION_STORAGE_ERROR',
            message:
                'Sesi baru belum dapat disimpan di penyimpanan aman perangkat.',
          );
        }

        // Periksa ulang setelah I/O storage bila logout dimulai saat write berjalan.
        if (!isCurrent()) {
          return null;
        }

        _previousBearer = currentSession.accessToken;
        if (currentAccount.role != refreshed.account.role ||
            currentAccount.profileComplete !=
                refreshed.account.profileComplete) {
          _previousBearer = null;
          sessionEpoch.beginSession(startAccountId);
        }

        _state = _state.copyWith(
          session: refreshed,
          account: refreshed.account,
          screen: refreshed.account.profileComplete
              ? AuthScreen.authenticated
              : AuthScreen.registerStep2,
        );

        onTokenRefreshed?.call(refreshed.accessToken);
        return refreshed.accessToken;
      } on KcApiException catch (error) {
        if (!isCurrent()) {
          return null;
        }

        // Bedakan kegagalan jaringan/5xx dari sesi invalid/dicabut oleh server.
        if (error.isUnauthorized ||
            error.isAccountInactive ||
            error.isEmailNotVerified) {
          await _forceSessionExpired(message: error.safeUserMessage);
        }
        rethrow;
      } on FormatException {
        throw KcApiException.invalidResponse();
      } finally {
        if (identical(_refresh?.future, future)) clearRefreshInFlight();
      }
    }

    completion.complete(runRefresh());
    return future;
  }
}

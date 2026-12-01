import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/network/kc_request_deduplicator.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/application/session/kc_logout_result.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class SessionTerminationController {
  SessionTerminationController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._mutationGuard,
    required this._clearPreviousBearer,
    required this._clearVerificationToken,
    required this._clearRefreshInFlight,
    required this._clearInstallEpoch,
  });

  final Ref Function() _readRef;
  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final AuthMutationGuard _mutationGuard;

  final void Function() _clearPreviousBearer;
  final void Function() _clearVerificationToken;
  final void Function() _clearRefreshInFlight;
  final void Function() _clearInstallEpoch;

  Future<KcLogoutResult>? _activeLogoutFuture;
  AuthState get _state => _readState();

  set _state(AuthState value) => _writeState(value);

  bool get isLoggingOut => _activeLogoutFuture != null || _state.isLoggingOut;

  /// Mengakhiri sesi secara terpusat (`B1`, `B2`, `B4`, `K7`).
  ///
  /// - Tidak pernah diblokir diam-diam oleh `_mutationInFlight`.
  /// - Aman terhadap double-tap (mengembalikan future yang sedang berjalan).
  /// - Mengunci generasi sesi dan mencatat tombstone sebelum operasi jaringan.
  /// - Best-effort remote revocation dibatasi [totalRemoteBudget].
  /// - Local session termination & pelaporan kegagalan storage selalu dijalankan.
  Future<KcLogoutResult> logout({
    AuthScreen targetScreen = AuthScreen.login,
    Duration totalRemoteBudget = const Duration(seconds: 5),
    Future<bool> Function(String token)? beforeRemoteLogout,
  }) => _terminate(
    targetScreen: targetScreen,
    totalRemoteBudget: totalRemoteBudget,
    beforeRemoteLogout: beforeRemoteLogout,
  );

  Future<KcLogoutResult> _terminate({
    required AuthScreen targetScreen,
    required Duration totalRemoteBudget,
    String? expiredMessage,
    Future<bool> Function(String token)? beforeRemoteLogout,
  }) {
    final existing = _activeLogoutFuture;
    if (existing != null) return existing;
    final completion = Completer<KcLogoutResult>();
    _activeLogoutFuture = completion.future;
    completion.complete(
      _runLogout(
        targetScreen: targetScreen,
        totalRemoteBudget: totalRemoteBudget,
        beforeRemoteLogout: beforeRemoteLogout,
        expiredMessage: expiredMessage,
      ).whenComplete(() => _activeLogoutFuture = null),
    );
    return completion.future;
  }

  Future<KcLogoutResult> _runLogout({
    required AuthScreen targetScreen,
    required Duration totalRemoteBudget,
    required String? expiredMessage,
    Future<bool> Function(String token)? beforeRemoteLogout,
  }) async {
    final scope = _readRef();
    final storage = scope.read(kcSessionStorageProvider);
    final epoch = scope.read(kcSessionEpochProvider);
    final platform = scope.read(authPlatformProvider);
    final repository = scope.read(authRepositoryProvider);
    const storageTimeout = Duration(seconds: 3);
    _clearPreviousBearer();
    _mutationGuard.clear();
    // 1. Kunci sesi terhadap aktivitas baru & invalidasi seluruh in-flight lama.
    final accessToken = _state.session?.accessToken;
    _clearVerificationToken();
    _clearRefreshInFlight();
    _clearInstallEpoch();
    final generation = epoch.beginTermination();
    bool ownsTermination() =>
        epoch.current == generation && epoch.isTerminating;
    bool isCurrentSessionScope() {
      final current = _readRef();
      return current.mounted &&
          identical(current.read(kcSessionEpochProvider), epoch) &&
          epoch.current == generation;
    }

    _readRef().read(kcAccountMediaCacheProvider).clearAll();
    _readRef().read(kcRequestDeduplicatorProvider).clear();

    if (isCurrentSessionScope() && ownsTermination()) {
      _state = _state.copyWith(
        isLoggingOut: true,
        errorMessage: null,
        statusMessage: null,
      );
    }

    // 2. Tandai logout pending di storage sebelum operasi jaringan (proteksi crash/kill).
    var pending = false;
    try {
      pending = await storage.markLogoutPending().timeout(storageTimeout);
    } catch (_) {
      // Always attempt removal even if recording the crash marker failed.
    }

    var deviceRevoked = true;
    var remoteRevoked = true;
    var clearResult = const KcSessionClearResult(clearedPersistedStorage: true);

    try {
      // 3. Best-effort remote revocation dengan total batas waktu yang jelas.
      if (expiredMessage == null &&
          accessToken != null &&
          accessToken.isNotEmpty) {
        final deadline = DateTime.now().add(totalRemoteBudget);

        if (beforeRemoteLogout != null) {
          final remaining = deadline.difference(DateTime.now());
          if (remaining > Duration.zero) {
            try {
              deviceRevoked = await beforeRemoteLogout(
                accessToken,
              ).timeout(remaining);
            } catch (_) {
              deviceRevoked = false;
            }
          } else {
            deviceRevoked = false;
          }
        }

        final remainingForLogout = deadline.difference(DateTime.now());
        if (remainingForLogout > Duration.zero) {
          try {
            await repository
                .logout(accessToken: accessToken)
                .timeout(remainingForLogout);
            remoteRevoked = true;
          } catch (_) {
            remoteRevoked = false;
          }
        } else {
          remoteRevoked = false;
        }
      }
    } finally {
      // 4. Local session termination WAJIB selalu dieksekusi & tidak menelan error storage.
      try {
        clearResult = await storage.clearSafely().timeout(storageTimeout);
      } catch (_) {
        clearResult = KcSessionClearResult(
          clearedPersistedStorage: false,
          pendingCleanupRecorded: pending,
        );
      }
      var pkceCleared = true;
      try {
        await platform.clearPendingGooglePkce().timeout(storageTimeout);
      } catch (_) {
        pkceCleared = false;
      }

      String? errorMessage = expiredMessage;
      String? statusMessage;
      if (!clearResult.clearedPersistedStorage) {
        errorMessage =
            clearResult.errorMessage ??
            'Sesi lokal telah diakhiri, tetapi penyimpanan aman gagal dibersihkan.';
      } else if (!pkceCleared) {
        errorMessage =
            'Sesi telah diakhiri. Data login Google di penyimpanan aman belum dapat dibersihkan.';
      } else if (!deviceRevoked && remoteRevoked) {
        statusMessage =
            'Kamu telah keluar. Pencabutan perangkat notifikasi belum dapat dipastikan.';
      } else if (!remoteRevoked) {
        statusMessage =
            'Kamu telah keluar dari perangkat ini. Pencabutan sesi pada server belum dapat dipastikan karena gangguan koneksi.';
      }

      try {
        if (isCurrentSessionScope() && ownsTermination()) {
          _state = AuthState.initial().copyWith(
            screen: targetScreen,
            statusMessage: statusMessage,
            errorMessage: errorMessage,
          );
        }
      } finally {
        if (ownsTermination()) epoch.finishTermination();
      }
    }

    return KcLogoutResult(
      localSessionTerminated: true,
      remoteRevocationConfirmed: remoteRevoked,
      deviceRevocationConfirmed: deviceRevoked,
      clearResult: clearResult,
      statusMessage: isCurrentSessionScope() ? _state.statusMessage : null,
      errorMessage: isCurrentSessionScope() ? _state.errorMessage : null,
    );
  }

  /// Mengakhiri sesi lokal secara paksa saat server mencabut sesi (`session_revoked`
  /// atau `401/ACCOUNT_INACTIVE` saat refresh).
  Future<void> forceSessionExpired({String? message}) async {
    await _terminate(
      targetScreen: AuthScreen.login,
      totalRemoteBudget: Duration.zero,
      expiredMessage:
          message ?? 'Sesi kamu telah berakhir. Silakan masuk kembali.',
    );
  }
}

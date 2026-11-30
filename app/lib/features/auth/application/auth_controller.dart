import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_request_deduplicator.dart';
import 'package:kantin_cerdas/core/session/kc_auth_refresh_bridge.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

/// Hasil eksplisit proses terminasi sesi/logout (`B1` & `B2`).
class KcLogoutResult {
  const KcLogoutResult({
    required this.localSessionTerminated,
    required this.remoteRevocationConfirmed,
    required this.deviceRevocationConfirmed,
    required this.clearResult,
    this.statusMessage,
    this.errorMessage,
  });

  final bool localSessionTerminated;
  final bool remoteRevocationConfirmed;
  final bool deviceRevocationConfirmed;
  final KcSessionClearResult clearResult;
  final String? statusMessage;
  final String? errorMessage;
}

/// Controller autentikasi berbasis Riverpod `Notifier` (`flutter_riverpod ^3.5.0`).
///
/// Menjaga batas otorisasi server: role, status verifikasi email, dan
/// kelengkapan profil selalu ditentukan dari respons backend Shelf.
class AuthController extends Notifier<AuthState> {
  Object? _mutation;
  int? _installEpoch;
  bool get _mutationInFlight => _mutation != null;
  String? _previousBearer;
  Future<KcLogoutResult>? _activeLogoutFuture;
  Future<String?>? _refreshInFlight;
  int _refreshInFlightEpoch = -1;
  String? _verificationToken;
  int _inactiveNoticeSeq = 0;

  @override
  AuthState build() {
    final bridge = ref.read(kcAuthRefreshBridgeProvider);
    Future<String?> handleUnauthorized({
      required String failedBearerToken,
      required int expectedEpoch,
    }) {
      return refreshSessionIfNeeded(
        failedBearerToken: failedBearerToken,
        expectedEpoch: expectedEpoch,
      );
    }

    bridge.register(handleUnauthorized);
    bridge.sessionRejected = (token, epoch) async {
      if (ref.mounted &&
          _sessionEpoch.isValid(epoch) &&
          state.session?.accessToken == token) {
        await forceSessionExpired();
      }
    };
    ref.onDispose(() {
      bridge.clear(handleUnauthorized);
    });
    return AuthState.initial();
  }

  AuthRepository get _repository => ref.read(authRepositoryProvider);
  KcSessionStorage get _storage => ref.read(kcSessionStorageProvider);
  KcAppConfig get _config => ref.read(kcAppConfigProvider);
  KcSessionEpoch get _sessionEpoch => ref.read(kcSessionEpochProvider);

  bool get _isLoggingOut => _activeLogoutFuture != null || state.isLoggingOut;

  /// Memulihkan sesi tersimpan (bila ada) dan memvalidasinya langsung ke backend.
  Future<void> restoreSession() async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(isInitializing: true, errorMessage: null);
    try {
      final stored = await _storage.read();
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      if (stored == null) {
        state = state.copyWith(isInitializing: false, screen: AuthScreen.login);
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
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      if (activeSession == null) {
        activeSession = await _repository.refreshSession(
          refreshToken: stored.refreshToken,
        );
        if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
        await _storage.write(activeSession.toStoredSession());
        if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      }
      await _applyVerifiedSession(activeSession, startEpoch);
    } on KcApiException catch (error) {
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      if (error.isUnauthorized ||
          error.isAccountInactive ||
          error.isEmailNotVerified) {
        await forceSessionExpired(message: error.safeUserMessage);
      } else {
        state = state.copyWith(
          isInitializing: false,
          errorMessage: error.safeUserMessage,
        );
      }
    } catch (_) {
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      state = state.copyWith(
        isInitializing: false,
        errorMessage: 'Gagal memulihkan sesi. Silakan masuk kembali.',
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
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
    if (!ref.mounted ||
        _installEpoch != null ||
        _isLoggingOut ||
        _sessionEpoch.isTerminating) {
      return null;
    }
    final currentSession = state.session;
    final currentAccount = state.account;
    if (currentSession == null || currentAccount == null) {
      return null;
    }

    final currentEpoch = _sessionEpoch.current;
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

    final activeRefresh = _refreshInFlight;
    if (activeRefresh != null && _refreshInFlightEpoch == currentEpoch) {
      return activeRefresh;
    }

    final startEpoch = currentEpoch;
    final startAccountId = currentAccount.id;
    final refreshToken = currentSession.refreshToken;
    if (refreshToken.isEmpty) {
      return null;
    }

    Future<String?> runRefresh() async {
      try {
        final refreshed = await _repository.refreshSession(
          refreshToken: refreshToken,
        );

        // Guard late completion: jangan pernah menghidupkan sesi lama setelah
        // logout, account switch, atau perubahan epoch.
        if (!ref.mounted ||
            _installEpoch != null ||
            _isLoggingOut ||
            !_sessionEpoch.isValid(
              startEpoch,
              expectedAccountId: startAccountId,
            )) {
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
        if (!ref.mounted ||
            _installEpoch != null ||
            _isLoggingOut ||
            !_sessionEpoch.isValid(
              startEpoch,
              expectedAccountId: startAccountId,
            )) {
          return null;
        }

        _previousBearer = currentSession.accessToken;
        if (currentAccount.role != refreshed.account.role ||
            currentAccount.profileComplete !=
                refreshed.account.profileComplete) {
          _previousBearer = null;
          _sessionEpoch.beginSession(startAccountId);
        }
        state = state.copyWith(
          session: refreshed,
          account: refreshed.account,
          screen: refreshed.account.profileComplete
              ? AuthScreen.authenticated
              : AuthScreen.registerStep2,
        );
        onTokenRefreshed?.call(refreshed.accessToken);
        return refreshed.accessToken;
      } on KcApiException catch (error) {
        if (!ref.mounted ||
            _installEpoch != null ||
            _isLoggingOut ||
            !_sessionEpoch.isValid(
              startEpoch,
              expectedAccountId: startAccountId,
            )) {
          return null;
        }
        // Bedakan kegagalan jaringan/5xx dari sesi invalid/dicabut oleh server.
        if (error.isUnauthorized ||
            error.isAccountInactive ||
            error.isEmailNotVerified) {
          await forceSessionExpired(message: error.safeUserMessage);
        }
        rethrow;
      } on FormatException {
        throw KcApiException.invalidResponse();
      } finally {
        if (_refreshInFlightEpoch == startEpoch) {
          _refreshInFlight = null;
          _refreshInFlightEpoch = -1;
        }
      }
    }

    final future = runRefresh();
    _refreshInFlight = future;
    _refreshInFlightEpoch = startEpoch;
    return future;
  }

  /// Login via email dan password ke `POST /v1/auth/login`.
  Future<void> login({required String email, required String password}) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    final cleanEmail = email.trim();
    state = state.copyWith(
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
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      await _applyVerifiedSession(session, startEpoch, persist: true);
    } on KcApiException catch (error) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      if (error.isEmailNotVerified) {
        state = state.copyWith(
          isSubmitting: false,
          screen: AuthScreen.verifyEmail,
          pendingVerificationEmail: cleanEmail,
          errorMessage: error.safeUserMessage,
        );
      } else if (error.isAccountInactive) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: null,
          inactiveAccountNotice: AccountInactiveNotice(
            id: ++_inactiveNoticeSeq,
            message: error.safeUserMessage,
            reason: error.safeReason,
          ),
        );
      } else {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: error.safeUserMessage,
        );
      }
    } catch (_) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Terjadi kesalahan saat masuk. Silakan coba lagi.',
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  /// Registrasi Langkah 1 via email & password ke `POST /v1/auth/register`.
  /// Draft non-sensitif (nama, email) disimpan sementara di memori; password tidak disimpan.
  Future<void> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    final cleanName = fullName.trim();
    final cleanEmail = email.trim();
    state = state.copyWith(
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
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.verifyEmail,
        pendingVerificationEmail: cleanEmail,
        statusMessage: 'Tautan verifikasi telah dikirim ke email kamu.',
      );
    } on KcApiException catch (error) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Pendaftaran gagal diproses. Silakan coba lagi.',
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  /// Memproses tautan verifikasi email (`token_hash`) ke `POST /v1/auth/verify-email/link`.
  Future<void> verifyEmailLink(String tokenHash) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(
      isCheckingVerification: true,
      errorMessage: null,
      statusMessage: null,
    );
    try {
      final session = await _repository.verifyEmailLink(tokenHash: tokenHash);
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      await _applyVerifiedSession(session, startEpoch, persist: true);
    } on KcApiException catch (error) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isCheckingVerification: false,
        screen: AuthScreen.verifyEmail,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isCheckingVerification: false,
        errorMessage: 'Gagal memverifikasi tautan email. Coba lagi.',
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  void openVerificationLink(String? hash) {
    if (_isLoggingOut) return;
    _verificationToken = hash;
    state = state.copyWith(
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
      await verifyEmailLink(hash);
      return;
    }
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(
      isCheckingVerification: true,
      errorMessage: null,
      statusMessage: null,
    );
    try {
      final stored = await _storage.read();
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      if (stored == null) {
        state = state.copyWith(
          isCheckingVerification: false,
          statusMessage:
              'Buka tautan verifikasi dari email kamu. Jika sudah memverifikasi di perangkat lain, masuk kembali untuk memeriksa akun.',
        );
        return;
      }
      final account = await _repository.getMe(accessToken: stored.accessToken);
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      final expected =
          state.pendingVerificationEmail ?? state.registrationEmail;
      if (expected == null ||
          expected.toLowerCase() != account.email.toLowerCase()) {
        state = state.copyWith(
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
      await _applyVerifiedSession(session, startEpoch);
    } on KcApiException catch (error) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isCheckingVerification: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isCheckingVerification: false,
        errorMessage: 'Tidak dapat memeriksa status verifikasi saat ini.',
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  /// Mengirim ulang tautan verifikasi email melalui `POST /v1/auth/verify-email/resend`.
  Future<void> resendVerificationEmail() async {
    final targetEmail =
        state.pendingVerificationEmail ?? state.registrationEmail ?? '';
    if (_mutationInFlight || _isLoggingOut || targetEmail.isEmpty) return;
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(
      isResendingVerification: true,
      errorMessage: null,
      statusMessage: null,
    );
    try {
      await _repository.resendVerificationEmail(email: targetEmail);
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isResendingVerification: false,
        statusMessage: 'Tautan verifikasi baru telah dikirim ulang.',
      );
    } on KcApiException catch (error) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isResendingVerification: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isResendingVerification: false,
        errorMessage: 'Gagal mengirim ulang email verifikasi.',
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  Future<void> startGoogleLogin() async {
    if (_mutationInFlight || _isLoggingOut) return;
    if (!_config.authGoogleEnabled) {
      state = state.copyWith(
        errorMessage: 'Login dengan Google belum tersedia saat ini.',
      );
      return;
    }
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(isGoogleSubmitting: true, errorMessage: null);
    try {
      final config = await _repository.getGoogleConfig();
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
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
      await ref
          .read(authPlatformProvider)
          .launchGoogle(Uri.parse(client.origin));
    } on KcApiException catch (e) {
      if (ref.mounted && _sessionEpoch.isValid(startEpoch)) {
        state = state.copyWith(errorMessage: e.safeUserMessage);
      }
    } catch (_) {
      if (ref.mounted && _sessionEpoch.isValid(startEpoch)) {
        state = state.copyWith(
          errorMessage: 'Tidak dapat membuka login Google. Coba lagi.',
        );
      }
    } finally {
      if (ref.mounted && _sessionEpoch.isValid(startEpoch)) {
        state = state.copyWith(isGoogleSubmitting: false);
      }
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  Future<void> handleGoogleCallback(Uri uri) async {
    if (!_config.authGoogleEnabled ||
        _mutationInFlight ||
        _isLoggingOut ||
        !(state.screen == AuthScreen.login ||
            state.screen == AuthScreen.registerStep1)) {
      return;
    }
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(
      isGoogleSubmitting: true,
      errorMessage: null,
      statusMessage: null,
      inactiveAccountNotice: null,
    );
    try {
      final result = await ref
          .read(authPlatformProvider)
          .consumeGoogleCallback(uri);
      if (result == null ||
          !ref.mounted ||
          _isLoggingOut ||
          !_sessionEpoch.isValid(startEpoch)) {
        if (ref.mounted && !_isLoggingOut && identical(_mutation, operation)) {
          state = state.copyWith(isGoogleSubmitting: false);
        }
        return;
      }
      await _exchangeGooglePkceLocked(
        operation: operation,
        startEpoch: startEpoch,
        code: result.code,
        codeVerifier: result.codeVerifier,
        origin: result.origin,
      );
    } catch (_) {
      if (ref.mounted && !_isLoggingOut && _sessionEpoch.isValid(startEpoch)) {
        state = state.copyWith(
          isGoogleSubmitting: false,
          errorMessage: 'Gagal memproses login Google. Coba lagi.',
        );
      }
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  Future<void> pickProfilePhoto() async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(isPickingPhoto: true, errorMessage: null);
    try {
      final picked = await ref.read(authPlatformProvider).pickPhoto();
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      if (picked != null) {
        selectLocalProfilePhoto(bytes: picked.bytes, mimeType: picked.mimeType);
      }
    } on FormatException catch (e) {
      if (ref.mounted && !_isLoggingOut && _sessionEpoch.isValid(startEpoch)) {
        state = state.copyWith(errorMessage: e.message);
      }
    } catch (_) {
      if (ref.mounted && !_isLoggingOut && _sessionEpoch.isValid(startEpoch)) {
        state = state.copyWith(
          errorMessage: 'Tidak dapat membaca foto. Pilih ulang foto profil.',
        );
      }
    } finally {
      if (identical(_mutation, operation)) {
        if (ref.mounted && !_isLoggingOut) {
          state = state.copyWith(isPickingPhoto: false);
        }
        _mutation = null;
      }
    }
  }

  /// Menyelesaikan pertukaran kode OAuth Google PKCE ke `POST /v1/auth/google/exchange`.
  Future<void> exchangeGooglePkce({
    required String code,
    required String codeVerifier,
    String? origin,
  }) async {
    if (_mutationInFlight || _isLoggingOut) return;
    if (!_config.authGoogleEnabled) {
      state = state.copyWith(
        errorMessage: 'Login dengan Google belum tersedia saat ini.',
      );
      return;
    }

    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(
      isGoogleSubmitting: true,
      errorMessage: null,
      statusMessage: null,
      inactiveAccountNotice: null,
    );
    try {
      await _exchangeGooglePkceLocked(
        operation: operation,
        startEpoch: startEpoch,
        code: code,
        codeVerifier: codeVerifier,
        origin: origin,
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  Future<void> _exchangeGooglePkceLocked({
    required Object operation,
    required int startEpoch,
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
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        if (ref.mounted && !_isLoggingOut && identical(_mutation, operation)) {
          state = state.copyWith(isGoogleSubmitting: false);
        }
        return;
      }
      await _applyVerifiedSession(session, startEpoch, persist: true);
    } on KcApiException catch (error) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      if (error.isAccountInactive) {
        state = state.copyWith(
          isGoogleSubmitting: false,
          errorMessage: null,
          inactiveAccountNotice: AccountInactiveNotice(
            id: ++_inactiveNoticeSeq,
            message: error.safeUserMessage,
            reason: error.safeReason,
          ),
        );
      } else {
        state = state.copyWith(
          isGoogleSubmitting: false,
          errorMessage: error.safeUserMessage,
        );
      }
    } catch (_) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isGoogleSubmitting: false,
        errorMessage: 'Gagal memproses login Google. Silakan coba lagi.',
      );
    }
  }

  /// Menyimpan foto profil pilihan lokal sementara untuk Langkah 2 sebelum upload.
  void selectLocalProfilePhoto({
    required Uint8List bytes,
    required String mimeType,
  }) {
    state = state.copyWith(
      pendingPhotoBytes: bytes,
      pendingPhotoMimeType: mimeType,
      usingGoogleDefaultPhoto: false,
      errorMessage: null,
    );
  }

  /// Mengunggah foto profil wajib (lokal atau impor Google) dan menyelesaikan
  /// kelengkapan profil di backend (`PUT /auth/profile/photo`,
  /// `POST /auth/profile/photo/google`, `PUT /auth/profile`, lalu `GET /auth/me`).
  Future<void> completeProfileSetup() async {
    if (_mutationInFlight || _isLoggingOut) return;
    final activeSession = state.session;
    final currentAccount = state.account;
    if (activeSession == null || currentAccount == null) {
      state = state.copyWith(
        screen: AuthScreen.login,
        errorMessage: 'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
      return;
    }

    final localBytes = state.pendingPhotoBytes;
    final localMime = state.pendingPhotoMimeType;
    final canImportGoogle =
        state.usingGoogleDefaultPhoto && currentAccount.googlePhoto != null;

    if (!currentAccount.hasPhoto && localBytes == null && !canImportGoogle) {
      state = state.copyWith(
        errorMessage: 'Foto profil wajib untuk menyelesaikan pendaftaran.',
      );
      return;
    }

    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(
      isUploadingPhoto: true,
      errorMessage: null,
      statusMessage: null,
    );
    try {
      Uint8List? uploadedPhoto = state.profilePhotoBytes;
      if (localBytes != null && localMime != null) {
        uploadedPhoto = await _repository.uploadProfilePhoto(
          accessToken: activeSession.accessToken,
          bytes: localBytes,
          contentType: localMime,
        );
      } else if (!currentAccount.hasPhoto && canImportGoogle) {
        uploadedPhoto = await _repository.importGoogleProfilePhoto(
          accessToken: activeSession.accessToken,
        );
      }

      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }

      if (currentAccount.displayName == null ||
          currentAccount.displayName!.trim().isEmpty) {
        final fallbackName =
            state.registrationFullName ?? currentAccount.suggestedName;
        if (fallbackName != null && fallbackName.trim().isNotEmpty) {
          await _repository.updateProfileName(
            accessToken: state.session!.accessToken,
            displayName: fallbackName.trim(),
          );
        }
      }

      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }

      final refreshedAccount = await _repository.getMe(
        accessToken: state.session!.accessToken,
      );
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      if (refreshedAccount.id != currentAccount.id) {
        throw KcApiException.invalidResponse();
      }
      final updatedSession = AuthSessionDto(
        accessToken: state.session!.accessToken,
        refreshToken: state.session!.refreshToken,
        expiresAt: state.session!.expiresAt,
        account: refreshedAccount,
      );

      if (refreshedAccount.profileComplete) {
        _sessionEpoch.beginSession(refreshedAccount.id);
      }
      if (uploadedPhoto != null) {
        ref
            .read(kcAccountMediaCacheProvider)
            .put(
              envOrigin: _config.apiBaseUrl,
              accountId: refreshedAccount.id,
              resourceKey: 'profile_photo',
              bytes: uploadedPhoto,
            );
      }

      state = state.copyWith(
        isUploadingPhoto: false,
        session: updatedSession,
        account: refreshedAccount,
        profilePhotoBytes: uploadedPhoto,
        pendingPhotoBytes: null,
        pendingPhotoMimeType: null,
        screen: refreshedAccount.profileComplete
            ? AuthScreen.authenticated
            : AuthScreen.registerStep2,
        errorMessage: refreshedAccount.profileComplete
            ? null
            : 'Lengkapi foto profil dan nama lengkap untuk melanjutkan.',
      );
    } on KcApiException catch (error) {
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      state = state.copyWith(
        isUploadingPhoto: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      state = state.copyWith(
        isUploadingPhoto: false,
        errorMessage: 'Gagal menyimpan foto profil. Silakan coba lagi.',
      );
    } finally {
      if (identical(_mutation, operation)) {
        if (ref.mounted && !_isLoggingOut && state.isUploadingPhoto) {
          state = state.copyWith(isUploadingPhoto: false);
        }
        _mutation = null;
      }
    }
  }

  void discardProfileDraft() {
    state = state.copyWith(
      pendingPhotoBytes: null,
      pendingPhotoMimeType: null,
      errorMessage: null,
    );
  }

  Future<void> saveEditedProfile(String name) async {
    final session = state.session;
    final account = state.account;
    if (_mutationInFlight ||
        _isLoggingOut ||
        session == null ||
        account == null) {
      return;
    }
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(isUploadingPhoto: true, errorMessage: null);
    try {
      final bytes = state.pendingPhotoBytes;
      if (bytes != null) {
        final saved = await _repository.uploadProfilePhoto(
          accessToken: session.accessToken,
          bytes: bytes,
          contentType: state.pendingPhotoMimeType!,
        );
        if (!ref.mounted ||
            _isLoggingOut ||
            !_sessionEpoch.isValid(startEpoch)) {
          return;
        }
        ref
            .read(kcAccountMediaCacheProvider)
            .put(
              envOrigin: _config.apiBaseUrl,
              accountId: account.id,
              resourceKey: 'profile_photo',
              bytes: saved,
            );
        state = state.copyWith(
          profilePhotoBytes: saved,
          pendingPhotoBytes: null,
          pendingPhotoMimeType: null,
          usingGoogleDefaultPhoto: false,
        );
      }
      final currentToken = state.session!.accessToken;
      final updated = name.trim() != account.displayName
          ? await _repository.updateProfileName(
              accessToken: currentToken,
              displayName: name.trim(),
            )
          : await _repository.getMe(accessToken: currentToken);
      if (!ref.mounted || _isLoggingOut || !_sessionEpoch.isValid(startEpoch)) {
        return;
      }
      if (updated.id != account.id) throw KcApiException.invalidResponse();
      if (updated.role != account.role ||
          updated.profileComplete != account.profileComplete) {
        _previousBearer = null;
        _sessionEpoch.beginSession(updated.id);
      }
      state = state.copyWith(
        screen: updated.profileComplete
            ? AuthScreen.authenticated
            : AuthScreen.registerStep2,
        isUploadingPhoto: false,
        account: updated,
        session: AuthSessionDto(
          accessToken: state.session!.accessToken,
          refreshToken: state.session!.refreshToken,
          expiresAt: state.session!.expiresAt,
          account: updated,
        ),
      );
    } on KcApiException catch (e) {
      if (ref.mounted && !_isLoggingOut && _sessionEpoch.isValid(startEpoch)) {
        state = state.copyWith(errorMessage: e.safeUserMessage);
      }
    } catch (_) {
      if (ref.mounted && !_isLoggingOut && _sessionEpoch.isValid(startEpoch)) {
        state = state.copyWith(
          errorMessage: 'Gagal menyimpan profil. Coba lagi.',
        );
      }
    } finally {
      if (identical(_mutation, operation)) {
        if (ref.mounted && !_isLoggingOut && state.isUploadingPhoto) {
          state = state.copyWith(isUploadingPhoto: false);
        }
        _mutation = null;
      }
    }
  }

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
    final session = state.session;
    if (!state.isAuthenticated || session == null) {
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

  /// Satu tautan dapat merupakan salah satu tahap Secure Email Change.
  /// Respons konfirmasi Shelf tidak membawa kredensial atau status final.
  Future<String?> confirmAccountEmailChange(String tokenHash) {
    final accountId = state.account?.id;
    return _runCredentialAction((repository, isCurrent) async {
      await repository.confirmAccountEmailChange(tokenHash: tokenHash);
      final token = isCurrent() ? state.session?.accessToken : null;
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
          state.account?.id != accountId) {
        return;
      }
      final session = state.session;
      if (session == null || session.accessToken != token) return;
      if (updated.role != session.account.role ||
          updated.profileComplete != session.account.profileComplete) {
        _previousBearer = null;
        _sessionEpoch.beginSession(accountId);
      }
      state = state.copyWith(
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
    final scope = ref;
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    final operation = _mutation = Object();
    bool isCurrent() =>
        scope.mounted &&
        epoch.isValid(startEpoch) &&
        identical(_mutation, operation);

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
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  /// Meminta tautan pemulihan password ke `POST /v1/auth/password-reset`.
  Future<void> requestPasswordReset(String email) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(
      isSubmitting: true,
      forgotPasswordSubmitted: false,
      errorMessage: null,
    );
    try {
      await _repository.requestPasswordReset(email: email.trim());
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        forgotPasswordSubmitted: true,
      );
    } on KcApiException catch (error) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Gagal memproses permintaan pemulihan password.',
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  /// Memverifikasi keabsahan `token_hash` tautan reset melalui
  /// `POST /v1/auth/password-reset/check` sebelum membuka form reset.
  Future<void> openPasswordResetLink(String tokenHash) async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(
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
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.resetPassword,
        resetPasswordViewState: ResetPasswordViewState.valid,
        activeResetTokenHash: tokenHash,
      );
    } on KcApiException catch (error) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      final invalid =
          error.code == 'INVALID_CODE' || error.code == 'INVALID_INPUT';
      state = state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.resetPassword,
        resetPasswordViewState: invalid
            ? ResetPasswordViewState.invalidLink
            : ResetPasswordViewState.checkFailed,
        activeResetTokenHash: invalid ? null : tokenHash,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.resetPassword,
        resetPasswordViewState: ResetPasswordViewState.checkFailed,
        activeResetTokenHash: tokenHash,
        errorMessage: 'Tautan belum dapat diperiksa. Coba lagi.',
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

  Future<void> retryPasswordResetLink() async {
    final hash = state.activeResetTokenHash;
    if (hash != null) await openPasswordResetLink(hash);
  }

  /// Menyimpan password baru ke `POST /v1/auth/password-reset/confirm`.
  Future<void> confirmPasswordReset(String newPassword) async {
    final tokenHash = state.activeResetTokenHash;
    if (_mutationInFlight ||
        _isLoggingOut ||
        state.resetPasswordViewState != ResetPasswordViewState.valid ||
        tokenHash == null ||
        tokenHash.isEmpty) {
      return;
    }
    final operation = _mutation = Object();
    final startEpoch = _sessionEpoch.current;
    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      await _repository.confirmPasswordReset(
        tokenHash: tokenHash,
        password: newPassword,
      );
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        resetPasswordViewState: ResetPasswordViewState.success,
        activeResetTokenHash: null,
      );
    } on KcApiException catch (error) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      final isInvalidToken = error.code == 'INVALID_CODE';
      state = state.copyWith(
        isSubmitting: false,
        resetPasswordViewState: isInvalidToken
            ? ResetPasswordViewState.invalidLink
            : ResetPasswordViewState.valid,
        activeResetTokenHash: isInvalidToken ? null : tokenHash,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!ref.mounted || !_sessionEpoch.isValid(startEpoch)) return;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Gagal menyimpan password baru. Silakan coba lagi.',
      );
    } finally {
      if (identical(_mutation, operation)) _mutation = null;
    }
  }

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
    final storage = _storage;
    final epoch = _sessionEpoch;
    final platform = ref.read(authPlatformProvider);
    final repository = _repository;
    const storageTimeout = Duration(seconds: 3);
    _previousBearer = null;
    _mutation = null;
    // 1. Kunci sesi terhadap aktivitas baru & invalidasi seluruh in-flight lama.
    final accessToken = state.session?.accessToken;
    _verificationToken = null;
    _refreshInFlight = null;
    _refreshInFlightEpoch = -1;
    _installEpoch = null;
    epoch.beginTermination();
    ref.read(kcAccountMediaCacheProvider).clearAll();
    ref.read(kcRequestDeduplicatorProvider).clear();

    if (ref.mounted) {
      state = state.copyWith(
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

      if (ref.mounted) {
        state = AuthState.initial().copyWith(
          screen: targetScreen,
          statusMessage: statusMessage,
          errorMessage: errorMessage,
        );
      }
      epoch.finishTermination();
    }

    return KcLogoutResult(
      localSessionTerminated: true,
      remoteRevocationConfirmed: remoteRevoked,
      deviceRevocationConfirmed: deviceRevoked,
      clearResult: clearResult,
      statusMessage: ref.mounted ? state.statusMessage : null,
      errorMessage: ref.mounted ? state.errorMessage : null,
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

  void dismissInactiveAccountNotice() {
    if (state.inactiveAccountNotice == null) return;
    state = state.copyWith(inactiveAccountNotice: null);
  }

  void goToLogin() {
    _verificationToken = null;
    state = state.copyWith(
      screen: AuthScreen.login,
      activeResetTokenHash: null,
      forgotPasswordSubmitted: false,
      statusMessage: null,
      errorMessage: null,
      inactiveAccountNotice: null,
    );
  }

  void goToRegisterStep1() {
    state = state.copyWith(
      screen: AuthScreen.registerStep1,
      statusMessage: null,
      errorMessage: null,
      inactiveAccountNotice: null,
    );
  }

  void goToForgotPassword() {
    state = state.copyWith(
      screen: AuthScreen.forgotPassword,
      forgotPasswordSubmitted: false,
      statusMessage: null,
      errorMessage: null,
      inactiveAccountNotice: null,
    );
  }

  void goBackFromRegisterStep2() {
    state = state.copyWith(
      screen: state.session == null
          ? AuthScreen.registerStep1
          : AuthScreen.login,
      statusMessage: null,
      errorMessage: null,
      inactiveAccountNotice: null,
    );
  }

  Future<void> _applyVerifiedSession(
    AuthSessionDto session,
    int expectedEpoch, {
    bool persist = false,
  }) async {
    _verificationToken = null;
    final account = session.account;
    final profilePhoto = !account.profileComplete && account.hasPhoto
        ? await _repository.getProfilePhoto(accessToken: session.accessToken)
        : null;
    if (!ref.mounted || !_sessionEpoch.isValid(expectedEpoch)) return;
    if (persist) {
      _installEpoch = expectedEpoch;
      try {
        await _storage.write(session.toStoredSession());
      } finally {
        if (_installEpoch == expectedEpoch) _installEpoch = null;
      }
      if (!ref.mounted || !_sessionEpoch.isValid(expectedEpoch)) return;
    }
    _previousBearer = null;

    final hasGoogleDefaultPhoto =
        !account.hasPhoto && account.googlePhoto != null;

    _sessionEpoch.beginSession(account.id);

    state = AuthState.initial().copyWith(
      registrationFullName:
          state.registrationEmail?.toLowerCase() == account.email.toLowerCase()
          ? state.registrationFullName
          : null,
      isInitializing: false,
      isSubmitting: false,
      isGoogleSubmitting: false,
      isCheckingVerification: false,
      session: session,
      account: account,
      profilePhotoBytes: profilePhoto,
      usingGoogleDefaultPhoto: hasGoogleDefaultPhoto,
      screen: account.profileComplete
          ? AuthScreen.authenticated
          : AuthScreen.registerStep2,
      errorMessage: null,
      statusMessage: null,
    );
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

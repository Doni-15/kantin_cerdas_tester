import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';

/// Controller autentikasi berbasis Riverpod `Notifier` (`flutter_riverpod ^3.5.0`).
///
/// Menjaga batas otorisasi server: role, status verifikasi email, dan
/// kelengkapan profil selalu ditentukan dari respons backend Shelf.
class AuthController extends Notifier<AuthState> {
  bool _mutationInFlight = false;
  String? _verificationToken;

  @override
  AuthState build() => AuthState.initial();

  AuthRepository get _repository => ref.read(authRepositoryProvider);
  KcSessionStorage get _storage => ref.read(kcSessionStorageProvider);
  KcAppConfig get _config => ref.read(kcAppConfigProvider);

  /// Memulihkan sesi tersimpan (bila ada) dan memvalidasinya langsung ke backend.
  Future<void> restoreSession() async {
    if (_mutationInFlight) return;
    _mutationInFlight = true;
    state = state.copyWith(isInitializing: true, errorMessage: null);
    try {
      final stored = await _storage.read();
      if (stored == null) {
        state = state.copyWith(isInitializing: false, screen: AuthScreen.login);
        return;
      }

      AuthSessionDto activeSession;
      if (stored.isExpiredAt(DateTime.now())) {
        activeSession = await _repository.refreshSession(
          refreshToken: stored.refreshToken,
        );
        await _storage.write(activeSession.toStoredSession());
      } else {
        final account = await _repository.getMe(
          accessToken: stored.accessToken,
        );
        activeSession = AuthSessionDto(
          accessToken: stored.accessToken,
          refreshToken: stored.refreshToken,
          expiresAt: stored.expiresAt,
          account: account,
        );
      }

      await _applyVerifiedSession(activeSession);
    } on KcApiException catch (error) {
      if (error.isUnauthorized ||
          error.isAccountInactive ||
          error.isEmailNotVerified) {
        await _storage.clear();
        state = AuthState.initial().copyWith(
          screen: AuthScreen.login,
          errorMessage: error.safeUserMessage,
        );
      } else {
        state = state.copyWith(
          isInitializing: false,
          errorMessage: error.safeUserMessage,
        );
      }
    } catch (_) {
      state = state.copyWith(
        isInitializing: false,
        errorMessage: 'Gagal memulihkan sesi. Silakan masuk kembali.',
      );
    } finally {
      _mutationInFlight = false;
    }
  }

  /// Login via email dan password ke `POST /v1/auth/login`.
  Future<void> login({required String email, required String password}) async {
    if (_mutationInFlight) return;
    _mutationInFlight = true;
    final cleanEmail = email.trim();
    state = state.copyWith(
      isSubmitting: true,
      errorMessage: null,
      statusMessage: null,
    );
    try {
      final session = await _repository.login(
        email: cleanEmail,
        password: password,
      );
      await _storage.write(session.toStoredSession());
      await _applyVerifiedSession(session);
    } on KcApiException catch (error) {
      if (error.isEmailNotVerified) {
        state = state.copyWith(
          isSubmitting: false,
          screen: AuthScreen.verifyEmail,
          pendingVerificationEmail: cleanEmail,
          errorMessage: error.safeUserMessage,
        );
      } else {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: error.safeUserMessage,
        );
      }
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Terjadi kesalahan saat masuk. Silakan coba lagi.',
      );
    } finally {
      _mutationInFlight = false;
    }
  }

  /// Registrasi Langkah 1 via email & password ke `POST /v1/auth/register`.
  /// Draft non-sensitif (nama, email) disimpan sementara di memori; password tidak disimpan.
  Future<void> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    if (_mutationInFlight) return;
    _mutationInFlight = true;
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
      state = state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.verifyEmail,
        pendingVerificationEmail: cleanEmail,
        statusMessage: 'Tautan verifikasi telah dikirim ke email kamu.',
      );
    } on KcApiException catch (error) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Pendaftaran gagal diproses. Silakan coba lagi.',
      );
    } finally {
      _mutationInFlight = false;
    }
  }

  /// Memproses tautan verifikasi email (`token_hash`) ke `POST /v1/auth/verify-email/link`.
  Future<void> verifyEmailLink(String tokenHash) async {
    if (_mutationInFlight) return;
    _mutationInFlight = true;
    state = state.copyWith(
      isCheckingVerification: true,
      errorMessage: null,
      statusMessage: null,
    );
    try {
      final session = await _repository.verifyEmailLink(tokenHash: tokenHash);
      await _storage.write(session.toStoredSession());
      await _applyVerifiedSession(session);
    } on KcApiException catch (error) {
      state = state.copyWith(
        isCheckingVerification: false,
        screen: AuthScreen.verifyEmail,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      state = state.copyWith(
        isCheckingVerification: false,
        errorMessage: 'Gagal memverifikasi tautan email. Coba lagi.',
      );
    } finally {
      _mutationInFlight = false;
    }
  }

  void openVerificationLink(String? hash) {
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
    if (_mutationInFlight) return;
    final hash = _verificationToken;
    if (hash != null) {
      await verifyEmailLink(hash);
      return;
    }
    _mutationInFlight = true;
    state = state.copyWith(
      isCheckingVerification: true,
      errorMessage: null,
      statusMessage: null,
    );
    try {
      final stored = await _storage.read();
      if (stored == null) {
        state = state.copyWith(
          isCheckingVerification: false,
          statusMessage:
              'Buka tautan verifikasi dari email kamu. Jika sudah memverifikasi di perangkat lain, masuk kembali untuk memeriksa akun.',
        );
        return;
      }
      final account = await _repository.getMe(accessToken: stored.accessToken);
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
      await _applyVerifiedSession(session);
    } on KcApiException catch (error) {
      state = state.copyWith(
        isCheckingVerification: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      state = state.copyWith(
        isCheckingVerification: false,
        errorMessage: 'Tidak dapat memeriksa status verifikasi saat ini.',
      );
    } finally {
      _mutationInFlight = false;
    }
  }

  /// Mengirim ulang tautan verifikasi email melalui `POST /v1/auth/verify-email/resend`.
  Future<void> resendVerificationEmail() async {
    final targetEmail =
        state.pendingVerificationEmail ?? state.registrationEmail ?? '';
    if (_mutationInFlight || targetEmail.isEmpty) return;
    _mutationInFlight = true;
    state = state.copyWith(
      isResendingVerification: true,
      errorMessage: null,
      statusMessage: null,
    );
    try {
      await _repository.resendVerificationEmail(email: targetEmail);
      state = state.copyWith(
        isResendingVerification: false,
        statusMessage: 'Tautan verifikasi baru telah dikirim ulang.',
      );
    } on KcApiException catch (error) {
      state = state.copyWith(
        isResendingVerification: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      state = state.copyWith(
        isResendingVerification: false,
        errorMessage: 'Gagal mengirim ulang email verifikasi.',
      );
    } finally {
      _mutationInFlight = false;
    }
  }

  Future<void> startGoogleLogin() async {
    if (_mutationInFlight) return;
    if (!_config.authGoogleEnabled) {
      state = state.copyWith(
        errorMessage: 'Login dengan Google belum tersedia saat ini.',
      );
      return;
    }
    _mutationInFlight = true;
    state = state.copyWith(isGoogleSubmitting: true, errorMessage: null);
    try {
      final config = await _repository.getGoogleConfig();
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
      state = state.copyWith(errorMessage: e.safeUserMessage);
    } catch (_) {
      state = state.copyWith(
        errorMessage: 'Tidak dapat membuka login Google. Coba lagi.',
      );
    } finally {
      state = state.copyWith(isGoogleSubmitting: false);
      _mutationInFlight = false;
    }
  }

  Future<void> handleGoogleCallback(Uri uri) async {
    if (!_config.authGoogleEnabled ||
        _mutationInFlight ||
        !(state.screen == AuthScreen.login ||
            state.screen == AuthScreen.registerStep1)) {
      return;
    }
    try {
      final result = await ref
          .read(authPlatformProvider)
          .consumeGoogleCallback(uri);
      if (result == null) return;
      await exchangeGooglePkce(
        code: result.code,
        codeVerifier: result.codeVerifier,
        origin: result.origin,
      );
    } catch (_) {
      state = state.copyWith(
        errorMessage: 'Gagal memproses login Google. Coba lagi.',
      );
    }
  }

  Future<void> pickProfilePhoto() async {
    if (_mutationInFlight) return;
    _mutationInFlight = true;
    state = state.copyWith(isPickingPhoto: true, errorMessage: null);
    try {
      final picked = await ref.read(authPlatformProvider).pickPhoto();
      if (picked != null) {
        selectLocalProfilePhoto(bytes: picked.bytes, mimeType: picked.mimeType);
      }
    } on FormatException catch (e) {
      state = state.copyWith(errorMessage: e.message);
    } catch (_) {
      state = state.copyWith(
        errorMessage: 'Tidak dapat membaca foto. Pilih ulang foto profil.',
      );
    } finally {
      state = state.copyWith(isPickingPhoto: false);
      _mutationInFlight = false;
    }
  }

  /// Menyelesaikan pertukaran kode OAuth Google PKCE ke `POST /v1/auth/google/exchange`.
  Future<void> exchangeGooglePkce({
    required String code,
    required String codeVerifier,
    String? origin,
  }) async {
    if (_mutationInFlight) return;
    if (!_config.authGoogleEnabled) {
      state = state.copyWith(
        errorMessage: 'Login dengan Google belum tersedia saat ini.',
      );
      return;
    }

    _mutationInFlight = true;
    state = state.copyWith(
      isGoogleSubmitting: true,
      errorMessage: null,
      statusMessage: null,
    );
    try {
      final session = await _repository.exchangeGoogleCode(
        code: code,
        codeVerifier: codeVerifier,
        supabaseUrl:
            origin ??
            (_config.supabaseUrl.isEmpty ? null : _config.supabaseUrl),
      );
      await _storage.write(session.toStoredSession());
      await _applyVerifiedSession(session);
    } on KcApiException catch (error) {
      state = state.copyWith(
        isGoogleSubmitting: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      state = state.copyWith(
        isGoogleSubmitting: false,
        errorMessage: 'Gagal memproses login Google. Silakan coba lagi.',
      );
    } finally {
      _mutationInFlight = false;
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
    if (_mutationInFlight) return;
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

    _mutationInFlight = true;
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

      if (currentAccount.displayName == null ||
          currentAccount.displayName!.trim().isEmpty) {
        final fallbackName =
            state.registrationFullName ?? currentAccount.suggestedName;
        if (fallbackName != null && fallbackName.trim().isNotEmpty) {
          await _repository.updateProfileName(
            accessToken: activeSession.accessToken,
            displayName: fallbackName.trim(),
          );
        }
      }

      final refreshedAccount = await _repository.getMe(
        accessToken: activeSession.accessToken,
      );
      final updatedSession = AuthSessionDto(
        accessToken: activeSession.accessToken,
        refreshToken: activeSession.refreshToken,
        expiresAt: activeSession.expiresAt,
        account: refreshedAccount,
      );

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
      state = state.copyWith(
        isUploadingPhoto: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      state = state.copyWith(
        isUploadingPhoto: false,
        errorMessage: 'Gagal menyimpan foto profil. Silakan coba lagi.',
      );
    } finally {
      _mutationInFlight = false;
    }
  }

  void discardProfileDraft() {
    state = state.copyWith(pendingPhotoBytes: null, pendingPhotoMimeType: null, errorMessage: null);
  }

  Future<void> saveEditedProfile(String name) async {
    final session = state.session;
    final account = state.account;
    if (_mutationInFlight || session == null || account == null) return;
    _mutationInFlight = true;
    state = state.copyWith(isUploadingPhoto: true, errorMessage: null);
    try {
      final bytes = state.pendingPhotoBytes;
      if (bytes != null) {
        final saved = await _repository.uploadProfilePhoto(accessToken: session.accessToken,
            bytes: bytes, contentType: state.pendingPhotoMimeType!);
        state = state.copyWith(profilePhotoBytes: saved, pendingPhotoBytes: null,
            pendingPhotoMimeType: null, usingGoogleDefaultPhoto: false);
      }
      final updated = name.trim() != account.displayName
          ? await _repository.updateProfileName(accessToken: session.accessToken, displayName: name.trim())
          : await _repository.getMe(accessToken: session.accessToken);
      state = state.copyWith(account: updated, session: AuthSessionDto(accessToken: session.accessToken,
        refreshToken: session.refreshToken, expiresAt: session.expiresAt, account: updated));
    } on KcApiException catch (e) {
      state = state.copyWith(errorMessage: e.safeUserMessage);
    } catch (_) {
      state = state.copyWith(errorMessage: 'Gagal menyimpan profil. Coba lagi.');
    } finally {
      state = state.copyWith(isUploadingPhoto: false);
      _mutationInFlight = false;
    }
  }

  /// Meminta tautan pemulihan password ke `POST /v1/auth/password-reset`.
  Future<void> requestPasswordReset(String email) async {
    if (_mutationInFlight) return;
    _mutationInFlight = true;
    state = state.copyWith(
      isSubmitting: true,
      forgotPasswordSubmitted: false,
      errorMessage: null,
    );
    try {
      await _repository.requestPasswordReset(email: email.trim());
      state = state.copyWith(
        isSubmitting: false,
        forgotPasswordSubmitted: true,
      );
    } on KcApiException catch (error) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Gagal memproses permintaan pemulihan password.',
      );
    } finally {
      _mutationInFlight = false;
    }
  }

  /// Memverifikasi keabsahan `token_hash` tautan reset melalui
  /// `POST /v1/auth/password-reset/check` sebelum membuka form reset.
  Future<void> openPasswordResetLink(String tokenHash) async {
    if (_mutationInFlight) return;
    _mutationInFlight = true;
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
      state = state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.resetPassword,
        resetPasswordViewState: ResetPasswordViewState.valid,
        activeResetTokenHash: tokenHash,
      );
    } on KcApiException catch (error) {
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
      state = state.copyWith(
        isSubmitting: false,
        screen: AuthScreen.resetPassword,
        resetPasswordViewState: ResetPasswordViewState.checkFailed,
        activeResetTokenHash: tokenHash,
        errorMessage: 'Tautan belum dapat diperiksa. Coba lagi.',
      );
    } finally {
      _mutationInFlight = false;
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
        state.resetPasswordViewState != ResetPasswordViewState.valid ||
        tokenHash == null ||
        tokenHash.isEmpty) {
      return;
    }
    _mutationInFlight = true;
    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      await _repository.confirmPasswordReset(
        tokenHash: tokenHash,
        password: newPassword,
      );
      state = state.copyWith(
        isSubmitting: false,
        resetPasswordViewState: ResetPasswordViewState.success,
        activeResetTokenHash: null,
      );
    } on KcApiException catch (error) {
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
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Gagal menyimpan password baru. Silakan coba lagi.',
      );
    } finally {
      _mutationInFlight = false;
    }
  }

  /// Logout dan menghapus seluruh token serta cache akun dari memori & storage.
  Future<void> logout() async {
    if (_mutationInFlight) return;
    _mutationInFlight = true;
    final accessToken = state.session?.accessToken;
    try {
      if (accessToken != null && accessToken.isNotEmpty) {
        try {
          await _repository.logout(accessToken: accessToken);
        } on KcApiException {
          // Tetap bersihkan sesi lokal walau server menolak token kadaluwarsa.
        }
      }
      await _storage.clear();
      state = AuthState.initial();
    } finally {
      _mutationInFlight = false;
    }
  }

  void goToLogin() {
    _verificationToken = null;
    state = state.copyWith(
      screen: AuthScreen.login,
      activeResetTokenHash: null,
      forgotPasswordSubmitted: false,
      statusMessage: null,
      errorMessage: null,
    );
  }

  void goToRegisterStep1() {
    state = state.copyWith(
      screen: AuthScreen.registerStep1,
      statusMessage: null,
      errorMessage: null,
    );
  }

  void goToForgotPassword() {
    state = state.copyWith(
      screen: AuthScreen.forgotPassword,
      forgotPasswordSubmitted: false,
      statusMessage: null,
      errorMessage: null,
    );
  }

  void goBackFromRegisterStep2() {
    state = state.copyWith(
      screen: state.session == null
          ? AuthScreen.registerStep1
          : AuthScreen.login,
      statusMessage: null,
      errorMessage: null,
    );
  }

  Future<void> _applyVerifiedSession(AuthSessionDto session) async {
    _verificationToken = null;
    final account = session.account;
    final profilePhoto = !account.profileComplete && account.hasPhoto
        ? await _repository.getProfilePhoto(accessToken: session.accessToken)
        : null;
    final hasGoogleDefaultPhoto =
        !account.hasPhoto && account.googlePhoto != null;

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

final authPhotoPreviewProvider = Provider<ImageProvider<Object>?>((ref) {
  final state = ref.watch(authControllerProvider);
  if (state.pendingPhotoBytes != null) {
    return MemoryImage(state.pendingPhotoBytes!);
  }
  if (state.profilePhotoBytes != null) {
    return MemoryImage(state.profilePhotoBytes!);
  }
  final googleUrl = state.account?.googlePhoto;
  if (state.usingGoogleDefaultPhoto && googleUrl != null) {
    return NetworkImage(googleUrl.toString());
  }
  return null;
});

final savedProfilePhotoProvider = FutureProvider.autoDispose<ImageProvider<Object>?>((ref) async {
  final saved = ref.watch(authControllerProvider.select((s) => s.profilePhotoBytes));
  if (saved != null) return MemoryImage(saved);
  final token = ref.watch(authControllerProvider.select((s) => s.session?.accessToken));
  final hasPhoto = ref.watch(authControllerProvider.select((s) => s.account?.hasPhoto == true));
  if (token == null || !hasPhoto) return null;
  final bytes = await ref.read(authRepositoryProvider).getProfilePhoto(accessToken: token);
  return bytes == null ? null : MemoryImage(bytes);
});

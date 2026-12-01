import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class ProfileSetupController {
  ProfileSetupController({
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
  KcAppConfig get _config => _ref.read(kcAppConfigProvider);
  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);
  bool get _mutationInFlight => _mutationGuard.mutationInFlight;
  bool get _isLoggingOut => _readIsLoggingOut();

  /// Mengunggah foto profil wajib (lokal atau impor Google) dan menyelesaikan
  /// kelengkapan profil di backend (`PUT /auth/profile/photo`,
  /// `POST /auth/profile/photo/google`, `PUT /auth/profile`, lalu `GET /auth/me`).
  Future<void> completeProfileSetup() async {
    if (_mutationInFlight || _isLoggingOut) return;
    final activeSession = _state.session;
    final currentAccount = _state.account;

    if (activeSession == null || currentAccount == null) {
      _state = _state.copyWith(
        screen: AuthScreen.login,
        errorMessage: 'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
      return;
    }

    final localBytes = _state.pendingPhotoBytes;
    final localMime = _state.pendingPhotoMimeType;
    final canImportGoogle =
        _state.usingGoogleDefaultPhoto && currentAccount.googlePhoto != null;

    if (!currentAccount.hasPhoto && localBytes == null && !canImportGoogle) {
      _state = _state.copyWith(
        errorMessage: 'Foto profil wajib untuk menyelesaikan pendaftaran.',
      );
      return;
    }

    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(
      isUploadingPhoto: true,
      errorMessage: null,
      statusMessage: null,
    );

    try {
      Uint8List? uploadedPhoto = _state.profilePhotoBytes;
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

      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      if (currentAccount.displayName == null ||
          currentAccount.displayName!.trim().isEmpty) {
        final fallbackName =
            _state.registrationFullName ?? currentAccount.suggestedName;

        if (fallbackName != null && fallbackName.trim().isNotEmpty) {
          await _repository.updateProfileName(
            accessToken: _state.session!.accessToken,
            displayName: fallbackName.trim(),
          );
        }
      }

      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      final refreshedAccount = await _repository.getMe(
        accessToken: _state.session!.accessToken,
      );

      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      if (refreshedAccount.id != currentAccount.id) {
        throw KcApiException.invalidResponse();
      }

      final updatedSession = AuthSessionDto(
        accessToken: _state.session!.accessToken,
        refreshToken: _state.session!.refreshToken,
        expiresAt: _state.session!.expiresAt,
        account: refreshedAccount,
      );

      if (refreshedAccount.profileComplete) {
        _sessionEpoch.beginSession(refreshedAccount.id);
      }

      if (uploadedPhoto != null) {
        _ref
            .read(kcAccountMediaCacheProvider)
            .put(
              envOrigin: _config.apiBaseUrl,
              accountId: refreshedAccount.id,
              resourceKey: 'profile_photo',
              bytes: uploadedPhoto,
            );
      }

      _state = _state.copyWith(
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
      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      _state = _state.copyWith(
        isUploadingPhoto: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      _state = _state.copyWith(
        isUploadingPhoto: false,
        errorMessage: 'Gagal menyimpan foto profil. Silakan coba lagi.',
      );
    } finally {
      if (_mutationGuard.owns(operation)) {
        if (_ref.mounted && !_isLoggingOut && _state.isUploadingPhoto) {
          _state = _state.copyWith(isUploadingPhoto: false);
        }
        _mutationGuard.release(operation);
      }
    }
  }
}

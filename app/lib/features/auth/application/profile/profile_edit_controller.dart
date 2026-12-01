import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class ProfileEditController {
  ProfileEditController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._mutationGuard,
    required this._clearPreviousBearer,
    required bool Function() isLoggingOut,
  }) : _readIsLoggingOut = isLoggingOut;

  final Ref Function() _readRef;
  Ref get _ref => _readRef();
  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final AuthMutationGuard _mutationGuard;
  final void Function() _clearPreviousBearer;
  final bool Function() _readIsLoggingOut;

  AuthState get _state => _readState();

  set _state(AuthState value) => _writeState(value);

  AuthRepository get _repository => _ref.read(authRepositoryProvider);
  KcAppConfig get _config => _ref.read(kcAppConfigProvider);
  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);
  bool get _mutationInFlight => _mutationGuard.mutationInFlight;
  bool get _isLoggingOut => _readIsLoggingOut();

  Future<void> saveEditedProfile(String name) async {
    final session = _state.session;
    final account = _state.account;

    if (_mutationInFlight ||
        _isLoggingOut ||
        session == null ||
        account == null) {
      return;
    }

    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(isUploadingPhoto: true, errorMessage: null);

    try {
      final bytes = _state.pendingPhotoBytes;

      if (bytes != null) {
        final saved = await _repository.uploadProfilePhoto(
          accessToken: session.accessToken,
          bytes: bytes,
          contentType: _state.pendingPhotoMimeType!,
        );

        if (!isCurrent() || _isLoggingOut) {
          return;
        }

        _ref
            .read(kcAccountMediaCacheProvider)
            .put(
              envOrigin: _config.apiBaseUrl,
              accountId: account.id,
              resourceKey: 'profile_photo',
              bytes: saved,
            );

        _state = _state.copyWith(
          profilePhotoBytes: saved,
          pendingPhotoBytes: null,
          pendingPhotoMimeType: null,
          usingGoogleDefaultPhoto: false,
        );
      }

      final currentToken = _state.session!.accessToken;

      final updated = name.trim() != account.displayName
          ? await _repository.updateProfileName(
              accessToken: currentToken,
              displayName: name.trim(),
            )
          : await _repository.getMe(accessToken: currentToken);

      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      if (updated.id != account.id) throw KcApiException.invalidResponse();

      if (updated.role != account.role ||
          updated.profileComplete != account.profileComplete) {
        _clearPreviousBearer();
        _sessionEpoch.beginSession(updated.id);
      }

      _state = _state.copyWith(
        screen: updated.profileComplete
            ? AuthScreen.authenticated
            : AuthScreen.registerStep2,
        isUploadingPhoto: false,
        account: updated,
        session: AuthSessionDto(
          accessToken: _state.session!.accessToken,
          refreshToken: _state.session!.refreshToken,
          expiresAt: _state.session!.expiresAt,
          account: updated,
        ),
      );
    } on KcApiException catch (e) {
      if (isCurrent() && !_isLoggingOut) {
        _state = _state.copyWith(errorMessage: e.safeUserMessage);
      }
    } catch (_) {
      if (isCurrent() && !_isLoggingOut) {
        _state = _state.copyWith(
          errorMessage: 'Gagal menyimpan profil. Coba lagi.',
        );
      }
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

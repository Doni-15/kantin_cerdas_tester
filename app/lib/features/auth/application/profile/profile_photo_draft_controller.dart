import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/application/operations/auth_mutation_guard.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';

class ProfilePhotoDraftController {
  ProfilePhotoDraftController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._mutationGuard,
    required this._selectLocalProfilePhoto,
    required bool Function() isLoggingOut,
  }) : _readIsLoggingOut = isLoggingOut;

  final Ref Function() _readRef;
  Ref get _ref => _readRef();
  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final AuthMutationGuard _mutationGuard;
  final void Function({required Uint8List bytes, required String mimeType})
  _selectLocalProfilePhoto;
  final bool Function() _readIsLoggingOut;

  AuthState get _state => _readState();

  set _state(AuthState value) => _writeState(value);

  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);
  bool get _mutationInFlight => _mutationGuard.mutationInFlight;
  bool get _isLoggingOut => _readIsLoggingOut();

  Future<void> pickProfilePhoto() async {
    if (_mutationInFlight || _isLoggingOut) return;
    final operation = _mutationGuard.begin();
    final epoch = _sessionEpoch;
    final startEpoch = epoch.current;
    bool isCurrent() =>
        _mutationGuard.isCurrent(operation, _ref, epoch, startEpoch);
    _state = _state.copyWith(isPickingPhoto: true, errorMessage: null);

    try {
      final picked = await _ref.read(authPlatformProvider).pickPhoto();
      if (!isCurrent() || _isLoggingOut) {
        return;
      }

      if (picked != null) {
        _selectLocalProfilePhoto(
          bytes: picked.bytes,
          mimeType: picked.mimeType,
        );
      }
    } on FormatException catch (e) {
      if (isCurrent() && !_isLoggingOut) {
        _state = _state.copyWith(errorMessage: e.message);
      }
    } catch (_) {
      if (isCurrent() && !_isLoggingOut) {
        _state = _state.copyWith(
          errorMessage: 'Tidak dapat membaca foto. Pilih ulang foto profil.',
        );
      }
    } finally {
      if (_mutationGuard.owns(operation)) {
        if (_ref.mounted && !_isLoggingOut) {
          _state = _state.copyWith(isPickingPhoto: false);
        }
        _mutationGuard.release(operation);
      }
    }
  }

  /// Menyimpan foto profil pilihan lokal sementara untuk Langkah 2 sebelum upload.
  void selectLocalProfilePhoto({
    required Uint8List bytes,
    required String mimeType,
  }) {
    _state = _state.copyWith(
      pendingPhotoBytes: bytes,
      pendingPhotoMimeType: mimeType,
      usingGoogleDefaultPhoto: false,
      errorMessage: null,
    );
  }

  void discardProfileDraft() {
    _state = _state.copyWith(
      pendingPhotoBytes: null,
      pendingPhotoMimeType: null,
      errorMessage: null,
    );
  }
}

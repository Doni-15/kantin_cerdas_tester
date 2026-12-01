import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/data/repositories/auth_repository.dart';

class SessionInstallationController {
  SessionInstallationController({
    required this._readRef,
    required this._readState,
    required this._writeState,
    required this._clearVerificationToken,
    required this._clearPreviousBearer,
  });

  final Ref Function() _readRef;
  Ref get _ref => _readRef();
  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final void Function() _clearVerificationToken;
  final void Function() _clearPreviousBearer;

  ({int epoch, Object owner})? _installation;
  int? get installEpoch => _installation?.epoch;
  AuthState get _state => _readState();

  set _state(AuthState value) => _writeState(value);

  AuthRepository get _repository => _ref.read(authRepositoryProvider);
  KcSessionStorage get _storage => _ref.read(kcSessionStorageProvider);
  KcSessionEpoch get _sessionEpoch => _ref.read(kcSessionEpochProvider);

  void clearInstallEpoch() {
    _installation = null;
  }

  Future<void> applyVerifiedSession(
    AuthSessionDto session,
    int expectedEpoch, {
    required bool Function() isCurrent,
    bool persist = false,
  }) async {
    if (!isCurrent()) return;
    _clearVerificationToken();
    final account = session.account;
    final profilePhoto = !account.profileComplete && account.hasPhoto
        ? await _repository.getProfilePhoto(accessToken: session.accessToken)
        : null;
    if (!isCurrent()) return;
    if (persist) {
      final owner = Object();
      _installation = (epoch: expectedEpoch, owner: owner);
      try {
        await _storage.write(session.toStoredSession());
      } finally {
        if (identical(_installation?.owner, owner)) _installation = null;
      }
      if (!isCurrent()) return;
    }
    _clearPreviousBearer();

    final hasGoogleDefaultPhoto =
        !account.hasPhoto && account.googlePhoto != null;

    _sessionEpoch.beginSession(account.id);

    _state = AuthState.initial().copyWith(
      registrationFullName:
          _state.registrationEmail?.toLowerCase() == account.email.toLowerCase()
          ? _state.registrationFullName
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

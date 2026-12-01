import '../auth_state.dart';

class AuthFlowController {
  AuthFlowController({
    required this._readState,
    required this._writeState,
    required this._clearVerificationToken,
  });

  final AuthState Function() _readState;
  final void Function(AuthState) _writeState;
  final void Function() _clearVerificationToken;

  AuthState get _state => _readState();

  set _state(AuthState value) => _writeState(value);

  void dismissInactiveAccountNotice() {
    if (_state.inactiveAccountNotice == null) return;
    _state = _state.copyWith(inactiveAccountNotice: null);
  }

  void goToLogin() {
    _clearVerificationToken();
    _state = _state.copyWith(
      screen: AuthScreen.login,
      activeResetTokenHash: null,
      forgotPasswordSubmitted: false,
      statusMessage: null,
      errorMessage: null,
      inactiveAccountNotice: null,
    );
  }

  void goToRegisterStep1() {
    _state = _state.copyWith(
      screen: AuthScreen.registerStep1,
      statusMessage: null,
      errorMessage: null,
      inactiveAccountNotice: null,
    );
  }

  void goToForgotPassword() {
    _state = _state.copyWith(
      screen: AuthScreen.forgotPassword,
      forgotPasswordSubmitted: false,
      statusMessage: null,
      errorMessage: null,
      inactiveAccountNotice: null,
    );
  }

  void goBackFromRegisterStep2() {
    _state = _state.copyWith(
      screen: _state.session == null
          ? AuthScreen.registerStep1
          : AuthScreen.login,
      statusMessage: null,
      errorMessage: null,
      inactiveAccountNotice: null,
    );
  }
}

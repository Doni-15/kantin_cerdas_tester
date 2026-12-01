import 'auth_screen.dart';

const Object _sentinel = Object();

class AuthFlowState {
  const AuthFlowState({
    this.screen = AuthScreen.login,
    this.isSubmitting = false,
    this.statusMessage,
    this.errorMessage,
  });

  final AuthScreen screen;
  final bool isSubmitting;
  final String? statusMessage;
  final String? errorMessage;

  AuthFlowState copyWith({
    AuthScreen? screen,
    bool? isSubmitting,
    Object? statusMessage = _sentinel,
    Object? errorMessage = _sentinel,
  }) {
    return AuthFlowState(
      screen: screen ?? this.screen,
      isSubmitting: isSubmitting ?? this.isSubmitting,

      statusMessage: identical(statusMessage, _sentinel)
          ? this.statusMessage
          : statusMessage as String?,

      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

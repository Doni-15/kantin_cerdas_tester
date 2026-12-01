import 'reset_password_view_state.dart';

const Object _sentinel = Object();

class PasswordRecoveryState {
  const PasswordRecoveryState({
    this.forgotPasswordSubmitted = false,
    this.resetPasswordViewState = ResetPasswordViewState.invalidLink,
    this.activeResetTokenHash,
  });

  final bool forgotPasswordSubmitted;
  final ResetPasswordViewState resetPasswordViewState;
  final String? activeResetTokenHash;

  PasswordRecoveryState copyWith({
    bool? forgotPasswordSubmitted,
    ResetPasswordViewState? resetPasswordViewState,
    Object? activeResetTokenHash = _sentinel,
  }) {
    return PasswordRecoveryState(
      forgotPasswordSubmitted:
          forgotPasswordSubmitted ?? this.forgotPasswordSubmitted,
      resetPasswordViewState:
          resetPasswordViewState ?? this.resetPasswordViewState,
      activeResetTokenHash: identical(activeResetTokenHash, _sentinel)
          ? this.activeResetTokenHash
          : activeResetTokenHash as String?,
    );
  }
}

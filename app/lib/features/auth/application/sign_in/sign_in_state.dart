import 'account_inactive_notice.dart';

const Object _sentinel = Object();

class SignInState {
  const SignInState({
    this.isGoogleSubmitting = false,
    this.inactiveAccountNotice,
  });

  final bool isGoogleSubmitting;
  final AccountInactiveNotice? inactiveAccountNotice;

  SignInState copyWith({
    bool? isGoogleSubmitting,
    Object? inactiveAccountNotice = _sentinel,
  }) {
    return SignInState(
      isGoogleSubmitting: isGoogleSubmitting ?? this.isGoogleSubmitting,

      inactiveAccountNotice: identical(inactiveAccountNotice, _sentinel)
          ? this.inactiveAccountNotice
          : inactiveAccountNotice as AccountInactiveNotice?,
    );
  }
}

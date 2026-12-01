const Object _sentinel = Object();

class EmailVerificationState {
  const EmailVerificationState({
    this.isCheckingVerification = false,
    this.isResendingVerification = false,
    this.pendingVerificationEmail,
  });

  final bool isCheckingVerification;
  final bool isResendingVerification;
  final String? pendingVerificationEmail;

  EmailVerificationState copyWith({
    bool? isCheckingVerification,
    bool? isResendingVerification,
    Object? pendingVerificationEmail = _sentinel,
  }) {
    return EmailVerificationState(
      isCheckingVerification:
          isCheckingVerification ?? this.isCheckingVerification,
      isResendingVerification:
          isResendingVerification ?? this.isResendingVerification,

      pendingVerificationEmail: identical(pendingVerificationEmail, _sentinel)
          ? this.pendingVerificationEmail
          : pendingVerificationEmail as String?,
    );
  }
}

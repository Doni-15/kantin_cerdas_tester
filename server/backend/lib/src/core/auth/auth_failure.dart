enum AuthFailure implements Exception {
  invalidCredentials,
  invalidSession,
  emailNotVerified,
  inactiveAccount,
  profileIncomplete,
  providerManaged,
  googleDisabled,
  signupEmailInvalid,
  signupEmailDeliveryRestricted,
  invalidInput,
  invalidCode,
  weakPassword,
  samePassword,
  emailUnavailable,
  rateLimited,
  unavailable,
}

/// Carries an optional user-safe deactivation reason for [AuthFailure.inactiveAccount].
class InactiveAccountAuthException implements Exception {
  const InactiveAccountAuthException({this.reason});

  final String? reason;
}

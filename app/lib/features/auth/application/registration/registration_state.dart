const Object _sentinel = Object();

class RegistrationState {
  const RegistrationState({this.registrationFullName, this.registrationEmail});

  final String? registrationFullName;
  final String? registrationEmail;

  RegistrationState copyWith({
    Object? registrationFullName = _sentinel,
    Object? registrationEmail = _sentinel,
  }) {
    return RegistrationState(
      registrationFullName: identical(registrationFullName, _sentinel)
          ? this.registrationFullName
          : registrationFullName as String?,

      registrationEmail: identical(registrationEmail, _sentinel)
          ? this.registrationEmail
          : registrationEmail as String?,
    );
  }
}

enum AiFailureCode {
  customerRoleRequired,
  customerInactive,
  invalidInput,
  unsupportedMediaType,
  payloadTooLarge,
  unavailable,
}

class AiFailure implements Exception {
  const AiFailure(this.code, [this.message]);

  final AiFailureCode code;
  final String? message;

  @override
  String toString() => 'AiFailure(${code.name}, $message)';
}

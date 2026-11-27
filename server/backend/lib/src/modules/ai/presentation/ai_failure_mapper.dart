import 'package:kantin_cerdas_backend/src/core/errors/api_exception.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_errors.dart';

ApiException aiFailureException(AiFailure failure) {
  final (statusCode, code, defaultMessage) = switch (failure.code) {
    AiFailureCode.customerRoleRequired => (
      403,
      'CUSTOMER_ROLE_REQUIRED',
      'Fitur Food Assistant hanya tersedia untuk akun Customer atau Owner dalam mode Customer.',
    ),
    AiFailureCode.customerInactive => (
      403,
      'ACCOUNT_INACTIVE',
      'Akun Anda sedang dinonaktifkan.',
    ),
    AiFailureCode.invalidInput => (
      400,
      'INVALID_INPUT',
      'Permintaan Food Assistant tidak valid.',
    ),
    AiFailureCode.unsupportedMediaType => (
      415,
      'UNSUPPORTED_MEDIA_TYPE',
      'Content-Type harus application/json.',
    ),
    AiFailureCode.payloadTooLarge => (
      413,
      'PAYLOAD_TOO_LARGE',
      'Ukuran payload melebihi batas yang diizinkan.',
    ),
    AiFailureCode.unavailable => (
      503,
      'AI_SERVICE_UNAVAILABLE',
      'Layanan katalog/kuota Food Assistant sedang tidak tersedia.',
    ),
  };

  return ApiException(
    statusCode: statusCode,
    code: code,
    message: failure.message ?? defaultMessage,
  );
}

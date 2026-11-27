import 'dart:convert';

import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_errors.dart';
import 'package:shelf/shelf.dart';

Future<Map<String, Object?>> readAiJsonBody(
  Request request, {
  int maxBytes = 16 * 1024,
}) async {
  final contentType = request.headers['content-type']?.toLowerCase() ?? '';
  if (!contentType.contains('application/json')) {
    throw const AiFailure(AiFailureCode.unsupportedMediaType);
  }

  final bytes = <int>[];
  await for (final chunk in request.read()) {
    bytes.addAll(chunk);
    if (bytes.length > maxBytes) {
      throw const AiFailure(AiFailureCode.payloadTooLarge);
    }
  }

  if (bytes.isEmpty) {
    throw const AiFailure(
      AiFailureCode.invalidInput,
      'Body JSON tidak boleh kosong.',
    );
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const AiFailure(
      AiFailureCode.invalidInput,
      'Format JSON tidak valid.',
    );
  }

  if (decoded is! Map) {
    throw const AiFailure(
      AiFailureCode.invalidInput,
      'Body JSON harus berupa objek.',
    );
  }

  return Map<String, Object?>.from(decoded);
}

String readAiMessageText(
  Map<String, Object?> body, {
  String key = 'message',
  int maxLength = 1000,
}) {
  final raw = body[key];
  if (raw is! String) {
    throw const AiFailure(
      AiFailureCode.invalidInput,
      'Pesan wajib diisi sebagai teks.',
    );
  }
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.length > maxLength) {
    throw AiFailure(
      AiFailureCode.invalidInput,
      'Panjang pesan harus antara 1 sampai $maxLength karakter.',
    );
  }
  return trimmed;
}

int? readAiOptionalBudget(Object? raw, {int maxBudget = 100000000}) {
  if (raw == null) return null;
  if (raw is String && raw.trim().isEmpty) return null;
  final parsed = raw is int
      ? raw
      : (raw is num && raw == raw.roundToDouble()
            ? raw.toInt()
            : int.tryParse(raw.toString().trim()));
  if (parsed == null || parsed <= 0 || parsed > maxBudget) {
    throw const AiFailure(
      AiFailureCode.invalidInput,
      'Budget maksimal tidak valid.',
    );
  }
  return parsed;
}

bool? readAiOptionalBool(Object? raw) {
  if (raw == null) return null;
  if (raw is bool) return raw;
  final normalized = raw.toString().trim().toLowerCase();
  if (normalized == 'true') return true;
  if (normalized == 'false') return false;
  throw const AiFailure(
    AiFailureCode.invalidInput,
    'Nilai boolean tidak valid.',
  );
}

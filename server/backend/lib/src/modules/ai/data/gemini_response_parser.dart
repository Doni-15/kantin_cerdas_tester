import 'dart:convert';

import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_provider.dart';

final _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

AiProviderReply parseGeminiStructuredResponse(String rawBody) {
  if (rawBody.length > 65536) {
    throw const AiProviderException(
      AiProviderErrorKind.invalidOutput,
      'Respons provider terlalu besar.',
    );
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(rawBody);
  } on FormatException {
    throw const AiProviderException(
      AiProviderErrorKind.invalidOutput,
      'Respons provider bukan JSON yang valid.',
    );
  }

  if (decoded is! Map<String, dynamic>) {
    throw const AiProviderException(
      AiProviderErrorKind.invalidOutput,
      'Struktur respons provider tidak valid.',
    );
  }

  final candidates = decoded['candidates'];
  if (candidates is! List || candidates.isEmpty) {
    throw const AiProviderException(
      AiProviderErrorKind.invalidOutput,
      'Provider tidak mengembalikan kandidat jawaban.',
    );
  }

  final firstCandidate = candidates.first;
  final content = firstCandidate is Map ? firstCandidate['content'] : null;
  final parts = content is Map ? content['parts'] : null;
  if (parts is! List || parts.isEmpty) {
    throw const AiProviderException(
      AiProviderErrorKind.invalidOutput,
      'Bagian konten respons provider kosong.',
    );
  }

  final text = (parts.first is Map ? parts.first['text'] : null)?.toString();
  if (text == null || text.trim().isEmpty) {
    throw const AiProviderException(
      AiProviderErrorKind.invalidOutput,
      'Teks JSON terstruktur dari provider kosong.',
    );
  }

  final Object? structured;
  try {
    structured = jsonDecode(_stripJsonFences(text));
  } on FormatException {
    throw const AiProviderException(
      AiProviderErrorKind.invalidOutput,
      'Jawaban AI tidak sesuai format JSON terstruktur.',
    );
  }

  if (structured is! Map<String, dynamic>) {
    throw const AiProviderException(
      AiProviderErrorKind.invalidOutput,
      'Objek JSON AI tidak valid.',
    );
  }

  final summaryText = structured['summary_text']?.toString().trim() ?? '';
  if (summaryText.isEmpty) {
    throw const AiProviderException(
      AiProviderErrorKind.invalidOutput,
      'Ringkasan teks AI kosong.',
    );
  }

  final rawIds = structured['recommended_menu_ids'];
  final recommendedIds = <String>[];
  if (rawIds is List) {
    for (final raw in rawIds) {
      final candidateId = raw?.toString().trim() ?? '';
      if (_uuidPattern.hasMatch(candidateId)) {
        recommendedIds.add(candidateId);
      }
    }
  }

  return AiProviderReply(
    replyText: summaryText.length > 2000
        ? summaryText.substring(0, 2000)
        : summaryText,
    recommendedMenuIds: recommendedIds,
    isGeneralCulinary: structured['is_general_culinary'] == true,
    hasUncertaintyNotice: structured['has_uncertainty_notice'] == true,
  );
}

String _stripJsonFences(String text) {
  final trimmed = text.trim();
  if (!trimmed.startsWith('```')) return trimmed;
  final lines = trimmed.split('\n');
  if (lines.length >= 3 && lines.last.trim().startsWith('```')) {
    return lines.sublist(1, lines.length - 1).join('\n').trim();
  }
  return trimmed;
}

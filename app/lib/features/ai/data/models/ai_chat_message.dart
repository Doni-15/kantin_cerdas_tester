import 'package:kantin_cerdas/features/ai/data/models/ai_models.dart';

enum AiMessageSender { user, assistant }

/// Satu pesan percakapan pada `UI-AI-001`.
class AiChatMessage {
  const AiChatMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.createdAt,
    this.status,
    this.recommendations = const [],
    this.isGeneralCulinary = false,
    this.fallbackUsed = false,
    this.fallbackReason,
    this.hasUncertaintyNotice = false,
  });

  final String id;
  final AiMessageSender sender;
  final String text;
  final DateTime createdAt;
  final AiResponseStatus? status;
  final List<AiMenuRecommendationDto> recommendations;
  final bool isGeneralCulinary;
  final bool fallbackUsed;
  final String? fallbackReason;
  final bool hasUncertaintyNotice;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'sender': sender.name,
    'text': text,
    'created_at': createdAt.toUtc().toIso8601String(),
    'status': ?status?.wireValue,
    'recommendations': [for (final item in recommendations) item.toJson()],
    'is_general_culinary': isGeneralCulinary,
    'fallback_used': fallbackUsed,
    'fallback_reason': ?fallbackReason,
    'has_uncertainty_notice': hasUncertaintyNotice,
  };

  static AiChatMessage? tryFromJson(Map<String, Object?> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final senderRaw = (json['sender'] as String?)?.trim() ?? '';
    final text = (json['text'] as String?) ?? '';
    final createdRaw = (json['created_at'] as String?)?.trim() ?? '';
    final createdAt = DateTime.tryParse(createdRaw);
    if (id.isEmpty || text.trim().isEmpty || createdAt == null) {
      return null;
    }
    final sender = switch (senderRaw) {
      'user' => AiMessageSender.user,
      'assistant' => AiMessageSender.assistant,
      _ => null,
    };
    if (sender == null) return null;
    final statusRaw = (json['status'] as String?)?.trim();
    final rawRecs = json['recommendations'];
    final recs = rawRecs is List
        ? rawRecs
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (e) => AiMenuRecommendationDto.fromJson(
                  Map<String, Object?>.from(e),
                ),
              )
              .toList()
        : const <AiMenuRecommendationDto>[];
    final fallbackReason = (json['fallback_reason'] as String?)?.trim();
    return AiChatMessage(
      id: id,
      sender: sender,
      text: text,
      createdAt: createdAt.toUtc(),
      status: statusRaw == null || statusRaw.isEmpty
          ? null
          : AiResponseStatus.fromWireValue(statusRaw),
      recommendations: recs,
      isGeneralCulinary: json['is_general_culinary'] == true,
      fallbackUsed: json['fallback_used'] == true,
      fallbackReason: fallbackReason == null || fallbackReason.isEmpty
          ? null
          : fallbackReason,
      hasUncertaintyNotice: json['has_uncertainty_notice'] == true,
    );
  }
}

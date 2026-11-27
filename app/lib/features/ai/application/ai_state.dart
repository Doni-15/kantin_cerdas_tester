import 'package:kantin_cerdas/features/ai/data/models/ai_models.dart';

export 'package:kantin_cerdas/features/ai/data/models/ai_models.dart';

const Object _sentinel = Object();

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
}

/// State modul AI Food Assistant.
/// [verifiedQuota] bernilai `null` sampai backend mengirim nilai terverifikasi
/// (TIDAK PERNAH hardcode `10/10`).
class AiAssistantState {
  const AiAssistantState({
    this.messages = const [],
    this.verifiedQuota,
    this.statusSnapshot,
    this.isLoadingStatus = false,
    this.isSending = false,
    this.errorMessage,
  });

  final List<AiChatMessage> messages;
  final AiQuotaSnapshotDto? verifiedQuota;
  final AiStatusSnapshotDto? statusSnapshot;
  final bool isLoadingStatus;
  final bool isSending;
  final String? errorMessage;

  bool get isFallbackModeActive =>
      (statusSnapshot?.fallbackActive ?? false) ||
      (verifiedQuota?.isExhausted ?? false);

  AiAssistantState copyWith({
    List<AiChatMessage>? messages,
    Object? verifiedQuota = _sentinel,
    Object? statusSnapshot = _sentinel,
    bool? isLoadingStatus,
    bool? isSending,
    Object? errorMessage = _sentinel,
  }) {
    return AiAssistantState(
      messages: messages ?? this.messages,
      verifiedQuota: identical(verifiedQuota, _sentinel)
          ? this.verifiedQuota
          : verifiedQuota as AiQuotaSnapshotDto?,
      statusSnapshot: identical(statusSnapshot, _sentinel)
          ? this.statusSnapshot
          : statusSnapshot as AiStatusSnapshotDto?,
      isLoadingStatus: isLoadingStatus ?? this.isLoadingStatus,
      isSending: isSending ?? this.isSending,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

import 'package:kantin_cerdas/features/ai/data/models/ai_chat_message.dart';
import 'package:kantin_cerdas/features/ai/data/models/ai_models.dart';

export 'package:kantin_cerdas/features/ai/data/models/ai_chat_message.dart';
export 'package:kantin_cerdas/features/ai/data/models/ai_models.dart';

const Object _sentinel = Object();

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

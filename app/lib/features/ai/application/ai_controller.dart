import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/ai/application/ai_state.dart';
import 'package:kantin_cerdas/features/ai/data/repositories/ai_repository.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';

String? _readBearer(Ref ref) =>
    ref.read(authControllerProvider).session?.accessToken;

/// Controller AI Food Assistant (`UI-AI-001`, `AI-001`..`AI-006B`).
/// Sepenuhnya read-only terhadap katalog: tidak memiliki aksi tambah keranjang
/// atau checkout otomatis (`AI-005`).
class AiAssistantController extends Notifier<AiAssistantState> {
  int _seq = 0;

  @override
  AiAssistantState build() => const AiAssistantState();

  AiRepository get _repo => ref.read(aiRepositoryProvider);
  KcSessionEpoch get _epoch => ref.read(kcSessionEpochProvider);

  bool _isEpochActive(int capturedEpoch) =>
      ref.mounted && _epoch.isValid(capturedEpoch);

  String _nextId(String prefix) => '$prefix-${++_seq}';

  /// Memuat status & kuota AI terverifikasi dari `GET /v1/ai/status`.
  Future<void> loadStatus({String? bearerToken}) async {
    if (_epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = _epoch.current;
    state = state.copyWith(isLoadingStatus: true, errorMessage: null);
    try {
      final status = await _repo.getStatus(bearerToken: token);
      if (!_isEpochActive(capturedEpoch)) return;
      state = state.copyWith(
        statusSnapshot: status,
        verifiedQuota: status.quota ?? state.verifiedQuota,
        isLoadingStatus: false,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(capturedEpoch)) return;
      // Jangan pernah mengarang kuota ketika fetch gagal.
      state = state.copyWith(
        isLoadingStatus: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(capturedEpoch)) return;
      state = state.copyWith(
        isLoadingStatus: false,
        errorMessage: 'Gagal memuat status Food Assistant.',
      );
    }
  }

  /// Mengirim pertanyaan ke `POST /v1/ai/chat`.
  /// Mengembalikan `true` jika berhasil dikirim agar UI dapat mengosongkan input;
  /// mengembalikan `false` jika gagal/offline agar teks ketikan user tidak hilang.
  Future<bool> sendMessage(
    String rawText, {
    int? maxBudget,
    String? bearerToken,
  }) async {
    if (_epoch.isTerminating) return false;
    final text = rawText.trim();
    if (text.isEmpty || state.isSending) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) {
      state = state.copyWith(
        errorMessage:
            'Silakan masuk terlebih dahulu untuk memakai Food Assistant.',
      );
      return false;
    }

    final capturedEpoch = _epoch.current;
    final userMessage = AiChatMessage(
      id: _nextId('user'),
      sender: AiMessageSender.user,
      text: text,
      createdAt: DateTime.now().toUtc(),
    );

    state = state.copyWith(
      isSending: true,
      errorMessage: null,
      messages: [...state.messages, userMessage],
    );

    try {
      final result = await _repo.chat(
        bearerToken: token,
        message: text,
        maxBudget: maxBudget,
      );
      if (!_isEpochActive(capturedEpoch)) return false;
      final assistantMessage = AiChatMessage(
        id: _nextId('ai'),
        sender: AiMessageSender.assistant,
        text: result.reply,
        createdAt: DateTime.now().toUtc(),
        status: result.status,
        recommendations: result.recommendations,
        isGeneralCulinary: result.isGeneralCulinary,
        fallbackUsed: result.fallbackUsed,
        fallbackReason: result.fallbackReason,
        hasUncertaintyNotice: result.hasUncertaintyNotice,
      );
      state = state.copyWith(
        isSending: false,
        verifiedQuota: result.quota ?? state.verifiedQuota,
        messages: [...state.messages, assistantMessage],
      );
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(capturedEpoch)) return false;
      // Hapus bubble user yang belum terkirim agar user bisa kirim ulang tanpa kehilangan teks.
      state = state.copyWith(
        isSending: false,
        messages: state.messages.where((m) => m.id != userMessage.id).toList(),
        errorMessage: error.safeUserMessage,
      );
      return false;
    } catch (_) {
      if (!_isEpochActive(capturedEpoch)) return false;
      state = state.copyWith(
        isSending: false,
        messages: state.messages.where((m) => m.id != userMessage.id).toList(),
        errorMessage: 'Gagal memproses pesan Food Assistant. Coba lagi.',
      );
      return false;
    }
  }

  /// Mode **Catalog Fallback** langsung melalui `GET /v1/ai/recommendations`
  /// (tidak mengonsumsi kuota AI harian).
  Future<bool> searchCatalogFallback(
    String rawQuery, {
    int? maxBudget,
    String? bearerToken,
  }) async {
    if (_epoch.isTerminating) return false;
    final query = rawQuery.trim();
    if (state.isSending) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;

    final capturedEpoch = _epoch.current;
    final userMessage = AiChatMessage(
      id: _nextId('user'),
      sender: AiMessageSender.user,
      text: query.isEmpty ? 'Cari rekomendasi katalog' : query,
      createdAt: DateTime.now().toUtc(),
    );

    state = state.copyWith(
      isSending: true,
      errorMessage: null,
      messages: [...state.messages, userMessage],
    );

    try {
      final rec = await _repo.recommendCatalog(
        bearerToken: token,
        query: query,
        maxBudget: maxBudget,
      );
      if (!_isEpochActive(capturedEpoch)) return false;
      final reply = rec.items.isEmpty
          ? 'Belum ditemukan menu aktif yang cocok di katalog Kantin Cerdas saat ini.'
          : 'Menampilkan ${rec.items.length} rekomendasi langsung dari katalog nyata (mode Catalog Fallback, tanpa mengurangi kuota AI).';
      final assistantMessage = AiChatMessage(
        id: _nextId('fallback'),
        sender: AiMessageSender.assistant,
        text: reply,
        createdAt: DateTime.now().toUtc(),
        status: AiResponseStatus.catalogFallback,
        recommendations: rec.items,
        fallbackUsed: true,
        fallbackReason: 'catalog_fallback',
      );
      state = state.copyWith(
        isSending: false,
        verifiedQuota: rec.quota ?? state.verifiedQuota,
        messages: [...state.messages, assistantMessage],
      );
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(capturedEpoch)) return false;
      state = state.copyWith(
        isSending: false,
        messages: state.messages.where((m) => m.id != userMessage.id).toList(),
        errorMessage: error.safeUserMessage,
      );
      return false;
    } catch (_) {
      if (!_isEpochActive(capturedEpoch)) return false;
      state = state.copyWith(
        isSending: false,
        messages: state.messages.where((m) => m.id != userMessage.id).toList(),
        errorMessage: 'Gagal mencari rekomendasi katalog. Coba lagi.',
      );
      return false;
    }
  }
}

final aiAssistantControllerProvider =
    NotifierProvider<AiAssistantController, AiAssistantState>(
      AiAssistantController.new,
    );

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/ai/application/ai_state.dart';
import 'package:kantin_cerdas/features/ai/data/repositories/ai_repository.dart';
import 'package:kantin_cerdas/features/ai/data/storage/kc_ai_chat_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';

String? _readBearer(Ref ref) =>
    ref.read(authControllerProvider).session?.accessToken;

String? _readAccountId(Ref ref) => ref.read(authControllerProvider).account?.id;

/// Controller AI Food Assistant (`UI-AI-001`, `AI-001`..`AI-006B`).
/// Sepenuhnya read-only terhadap katalog: tidak memiliki aksi tambah keranjang
/// atau checkout otomatis (`AI-005`).
class AiAssistantController extends Notifier<AiAssistantState> {
  int _seq = 0;
  int _statusReqSeq = 0;
  int _quotaSeq = 0;
  int _historyGen = 0;
  bool _isClearing = false;
  DateTime? _statusLoadedAt;
  String? _hydratedAccountId;
  String? _hydratingAccountId;

  @override
  AiAssistantState build() {
    _statusReqSeq = 0;
    _quotaSeq = 0;
    _historyGen = 0;
    _isClearing = false;
    _statusLoadedAt = null;
    _hydratedAccountId = null;
    _hydratingAccountId = null;
    return const AiAssistantState();
  }

  AiRepository get _repo => ref.read(aiRepositoryProvider);
  KcSessionEpoch get _epoch => ref.read(kcSessionEpochProvider);
  KcAiChatStorage get _storage => ref.read(kcAiChatStorageProvider);
  String get _envOrigin => ref.read(kcAppConfigProvider).apiBaseUrl;

  bool _isEpochActive(int capturedEpoch, {String? expectedAccountId}) =>
      ref.mounted &&
      _epoch.isValid(capturedEpoch, expectedAccountId: expectedAccountId);

  String _nextId(String prefix) => '$prefix-${++_seq}';

  /// Memulihkan riwayat percakapan lokal untuk [accountId] tanpa mengirim ulang
  /// pesan ke backend dan tanpa memalsukan `verifiedQuota`.
  Future<void> restoreHistoryForAccount(String accountId) async {
    final cleanId = accountId.trim();
    if (cleanId.isEmpty ||
        _epoch.isTerminating ||
        _hydratedAccountId == cleanId ||
        _hydratingAccountId == cleanId) {
      return;
    }
    final capturedEpoch = _epoch.current;
    final capturedGen = _historyGen;
    _hydratingAccountId = cleanId;
    try {
      final stored = await _storage.readMessages(
        envOrigin: _envOrigin,
        accountId: cleanId,
      );
      if (!_isEpochActive(capturedEpoch) || capturedGen != _historyGen) return;
      final currentAccountId = _readAccountId(ref);
      if (currentAccountId != null && currentAccountId != cleanId) return;
      _hydratedAccountId = cleanId;
      if (state.messages.isEmpty && stored.isNotEmpty) {
        if (stored.length > _seq) _seq = stored.length;
        state = state.copyWith(messages: stored);
      }
    } finally {
      if (_hydratingAccountId == cleanId) {
        _hydratingAccountId = null;
      }
    }
  }

  /// Memuat status AI hanya jika belum ada atau melewati [staleAfter].
  Future<void> ensureStatusLoaded({
    Duration staleAfter = const Duration(seconds: 60),
    String? bearerToken,
  }) async {
    if (state.isLoadingStatus) return;
    final loadedAt = _statusLoadedAt;
    if (loadedAt != null &&
        state.statusSnapshot != null &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadStatus(bearerToken: bearerToken);
  }

  /// Memuat status & kuota AI terverifikasi dari `GET /v1/ai/status`.
  Future<void> loadStatus({String? bearerToken}) async {
    if (_epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = _epoch.current;
    final reqId = ++_statusReqSeq;
    final capturedQuotaSeq = _quotaSeq;
    state = state.copyWith(isLoadingStatus: true, errorMessage: null);
    try {
      final status = await _repo.getStatus(bearerToken: token);
      if (!_isEpochActive(capturedEpoch) || reqId != _statusReqSeq) return;
      _statusLoadedAt = DateTime.now();
      state = state.copyWith(
        statusSnapshot: status,
        verifiedQuota: _quotaSeq == capturedQuotaSeq
            ? (status.quota ?? state.verifiedQuota)
            : state.verifiedQuota,
        isLoadingStatus: false,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(capturedEpoch) || reqId != _statusReqSeq) return;
      // Jangan pernah mengarang kuota ketika fetch gagal.
      state = state.copyWith(
        isLoadingStatus: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(capturedEpoch) || reqId != _statusReqSeq) return;
      state = state.copyWith(
        isLoadingStatus: false,
        errorMessage: 'Gagal memuat status Food Assistant.',
      );
    }
  }

  /// Menghapus seluruh riwayat percakapan lokal untuk akun aktif.
  Future<void> clearHistory({String? accountId}) async {
    if (_isClearing || state.isSending || _epoch.isTerminating) return;
    _isClearing = true;
    _historyGen++;
    final targetId = (accountId ?? _readAccountId(ref) ?? _hydratedAccountId)
        ?.trim();
    state = state.copyWith(messages: const [], errorMessage: null);
    try {
      if (targetId != null && targetId.isNotEmpty) {
        await _storage.clearAccount(envOrigin: _envOrigin, accountId: targetId);
      }
    } finally {
      _isClearing = false;
    }
  }

  Future<void> _persistHistory(int capturedEpoch, String? accountId) async {
    final cleanId = accountId?.trim();
    if (cleanId == null || cleanId.isEmpty) return;
    if (!_isEpochActive(capturedEpoch)) return;
    final currentAccountId = _readAccountId(ref);
    if (currentAccountId != null && currentAccountId != cleanId) return;
    final snapshot = List<AiChatMessage>.of(state.messages);
    await _storage.writeMessages(
      envOrigin: _envOrigin,
      accountId: cleanId,
      messages: snapshot,
    );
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
    final accountId = _readAccountId(ref);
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
      final nextMessages = [...state.messages, assistantMessage];
      final boundedMessages =
          nextMessages.length > SecureKcAiChatStorage.maxMessages
          ? nextMessages.sublist(
              nextMessages.length - SecureKcAiChatStorage.maxMessages,
            )
          : nextMessages;
      if (result.quota != null) _quotaSeq++;
      state = state.copyWith(
        isSending: false,
        verifiedQuota: result.quota ?? state.verifiedQuota,
        messages: boundedMessages,
      );
      unawaited(_persistHistory(capturedEpoch, accountId));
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
    final accountId = _readAccountId(ref);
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
      final nextMessages = [...state.messages, assistantMessage];
      final boundedMessages =
          nextMessages.length > SecureKcAiChatStorage.maxMessages
          ? nextMessages.sublist(
              nextMessages.length - SecureKcAiChatStorage.maxMessages,
            )
          : nextMessages;
      if (rec.quota != null) _quotaSeq++;
      state = state.copyWith(
        isSending: false,
        verifiedQuota: rec.quota ?? state.verifiedQuota,
        messages: boundedMessages,
      );
      unawaited(_persistHistory(capturedEpoch, accountId));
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

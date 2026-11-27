import 'package:kantin_cerdas_backend/src/modules/ai/application/ai_circuit_breaker.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/application/ai_input_guard.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/application/ai_response_builder.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_models.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_provider.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_provider_config.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_store.dart';

class AiService {
  AiService({
    required AiStore store,
    required AiProvider provider,
    required AiProviderConfig config,
    AiCircuitBreaker? circuitBreaker,
    DateTime Function()? clock,
  }) : this._(
         store: store,
         provider: provider,
         config: config,
         circuitBreaker:
             circuitBreaker ??
             AiCircuitBreaker(
               failureThreshold: config.circuitBreakerThreshold,
               cooldown: config.circuitBreakerCooldown,
               rpmLimit: config.projectRpmLimit,
               clock: clock,
             ),
         clock: clock ?? DateTime.now,
       );

  AiService._({
    required this._store,
    required this._provider,
    required this._config,
    required this._circuitBreaker,
    required this._clock,
  });

  final AiStore _store;
  final AiProvider _provider;
  final AiProviderConfig _config;
  final AiCircuitBreaker _circuitBreaker;
  final DateTime Function() _clock;

  Future<AiQuotaSnapshot> _getQuota(String customerId) => _store.getQuotaStatus(
    customerId,
    dailyLimit: _config.dailyUserLimit,
    projectDailyCap: _config.projectDailyCap,
    now: _clock(),
  );

  Future<AiStatusSnapshot> getStatus(String customerId) async {
    final quota = await _getQuota(customerId);
    final activation = _provider.checkActivation();
    final breakerOpen = _circuitBreaker.isCircuitOpen;
    final ready = activation.isValid && !breakerOpen;
    return AiStatusSnapshot(
      providerEnabled: _config.enabled,
      providerReady: ready,
      model: _config.model,
      fallbackActive: !ready,
      reasonCode: breakerOpen ? 'circuit_open' : activation.reasonCode,
      reasonMessage: breakerOpen
          ? 'Layanan AI sedang dalam masa jeda perlindungan otomatis.'
          : activation.message,
      quota: quota,
    );
  }

  Future<({List<AiMenuRecommendation> items, AiQuotaSnapshot quota})>
  recommendCatalog(
    String customerId, {
    String query = '',
    int? maxBudget,
    bool includeUnavailable = false,
  }) async {
    final analysis = AiInputGuard.analyze(
      query,
      explicitMaxBudget: maxBudget,
      explicitIncludeUnavailable: includeUnavailable,
    );
    final results = await Future.wait([
      _store.searchCatalog(
        query: analysis.catalogQuery.isNotEmpty
            ? analysis.catalogQuery
            : query.trim(),
        maxPrice: analysis.maxBudget,
        includeUnavailable: analysis.includeUnavailable,
      ),
      _getQuota(customerId),
    ]);
    return (
      items: results[0] as List<AiMenuRecommendation>,
      quota: results[1] as AiQuotaSnapshot,
    );
  }

  Future<AiChatResult> chat(
    String customerId, {
    required String message,
    int? maxBudget,
    bool? includeUnavailable,
  }) async {
    final analysis = AiInputGuard.analyze(
      message,
      explicitMaxBudget: maxBudget,
      explicitIncludeUnavailable: includeUnavailable,
    );

    final quotaBefore = await _getQuota(customerId);

    if (analysis.containsSensitiveData) {
      return AiChatResult(
        status: AiResponseStatus.catalogFallback,
        reply:
            'Demi privasi dan keamanan data, informasi pribadi atau sensitif (seperti email, nomor telepon, atau kode rahasia) tidak dikirim ke layanan AI eksternal. Gunakan kata kunci menu biasa untuk mencari makanan di katalog.',
        recommendations: const [],
        isGeneralCulinary: false,
        isVerifiedCatalogData: true,
        hasUncertaintyNotice: false,
        fallbackUsed: true,
        fallbackReason: 'sensitive_input_blocked',
        quota: quotaBefore,
        providerEnabled: _config.enabled,
        providerModel: _config.model,
        appliedMaxBudget: analysis.maxBudget,
      );
    }

    final catalogMatches = await _store.searchCatalog(
      query: analysis.catalogQuery,
      maxPrice: analysis.maxBudget,
      includeUnavailable: analysis.includeUnavailable,
    );

    if (analysis.isTransactionAttempt) {
      final reply = buildAiReadOnlyOrderReply(
        catalogMatches,
        maxBudget: analysis.maxBudget,
        requireUncertainty: analysis.isAllergenOrNutritionQuery,
      );
      return AiChatResult(
        status: AiResponseStatus.catalogFallback,
        reply: reply.text,
        recommendations: catalogMatches,
        isGeneralCulinary: false,
        isVerifiedCatalogData: true,
        hasUncertaintyNotice: reply.addedNotice,
        fallbackUsed: true,
        fallbackReason: 'read_only_transaction_boundary',
        quota: quotaBefore,
        providerEnabled: _config.enabled,
        providerModel: _config.model,
        appliedMaxBudget: analysis.maxBudget,
      );
    }

    final activation = _provider.checkActivation();
    if (!activation.isValid) {
      return _fallback(
        analysis: analysis,
        catalogMatches: catalogMatches,
        quota: quotaBefore,
        status: analysis.isGeneralCulinaryQuery
            ? AiResponseStatus.aiUnavailable
            : AiResponseStatus.catalogFallback,
        fallbackReason: activation.reasonCode,
      );
    }

    if (!_circuitBreaker.tryAcquireSlot()) {
      return _fallback(
        analysis: analysis,
        catalogMatches: catalogMatches,
        quota: quotaBefore,
        status: AiResponseStatus.aiUnavailable,
        fallbackReason: 'circuit_or_rpm_limited',
      );
    }

    final requestKind = analysis.isGeneralCulinaryQuery
        ? 'general_culinary'
        : 'catalog_chat';
    final reservation = await _store.reserveCall(
      customerId,
      requestKind: requestKind,
      providerModel: _provider.modelName,
      dailyLimit: _config.dailyUserLimit,
      projectDailyCap: _config.projectDailyCap,
      now: _clock(),
    );

    if (!reservation.reserved || reservation.attemptId == null) {
      return _fallback(
        analysis: analysis,
        catalogMatches: catalogMatches,
        quota: reservation.quota,
        status: reservation.reason == 'user_quota_exhausted'
            ? AiResponseStatus.quotaExhausted
            : AiResponseStatus.aiUnavailable,
        fallbackReason: reservation.reason,
      );
    }

    final attemptId = reservation.attemptId!;
    try {
      await _store.finalizeAttempt(
        customerId,
        attemptId: attemptId,
        status: 'dispatched',
      );

      final aiReply = await _provider.generateReply(
        AiProviderRequest(
          sanitizedPrompt: analysis.normalizedMessage,
          maxBudget: analysis.maxBudget,
          isGeneralCulinaryQuery: analysis.isGeneralCulinaryQuery,
          hasAllergenOrNutritionQuery: analysis.isAllergenOrNutritionQuery,
          includeUnavailable: analysis.includeUnavailable,
          catalogCandidates: catalogMatches,
        ),
      );

      final verifiedCards = await _store.verifyMenuCandidates(
        aiReply.recommendedMenuIds,
        maxPrice: analysis.maxBudget,
        includeUnavailable: analysis.includeUnavailable,
      );

      final finalCards = verifiedCards.isNotEmpty
          ? verifiedCards
          : (aiReply.isGeneralCulinary
                ? const <AiMenuRecommendation>[]
                : catalogMatches);

      final safeReply = AiInputGuard.enforceFoodSafetyOutput(
        aiReply.replyText,
        requireUncertainty:
            analysis.isAllergenOrNutritionQuery || aiReply.hasUncertaintyNotice,
      );

      await _store.finalizeAttempt(
        customerId,
        attemptId: attemptId,
        status: 'succeeded',
      );
      _circuitBreaker.recordSuccess();

      return AiChatResult(
        status: AiResponseStatus.aiResponse,
        reply: safeReply.text,
        recommendations: finalCards,
        isGeneralCulinary: aiReply.isGeneralCulinary && finalCards.isEmpty,
        isVerifiedCatalogData: finalCards.isNotEmpty,
        hasUncertaintyNotice: safeReply.addedNotice,
        fallbackUsed: false,
        fallbackReason: null,
        quota: reservation.quota,
        providerEnabled: _config.enabled,
        providerModel: _provider.modelName,
        appliedMaxBudget: analysis.maxBudget,
      );
    } on AiProviderException catch (error) {
      final attemptStatus = switch (error.kind) {
        AiProviderErrorKind.timeout ||
        AiProviderErrorKind.networkError => 'uncertain',
        AiProviderErrorKind.invalidOutput => 'invalid_output',
        _ => 'provider_error',
      };
      await _store.finalizeAttempt(
        customerId,
        attemptId: attemptId,
        status: attemptStatus,
      );
      _circuitBreaker.recordFailure(
        immediateOpen: error.kind == AiProviderErrorKind.rateLimited,
      );

      return _fallback(
        analysis: analysis,
        catalogMatches: catalogMatches,
        quota: await _getQuota(customerId),
        status: AiResponseStatus.aiUnavailable,
        fallbackReason: error.kind.name,
      );
    } catch (_) {
      await _store.finalizeAttempt(
        customerId,
        attemptId: attemptId,
        status: 'uncertain',
      );
      _circuitBreaker.recordFailure();
      return _fallback(
        analysis: analysis,
        catalogMatches: catalogMatches,
        quota: await _getQuota(customerId),
        status: AiResponseStatus.aiUnavailable,
        fallbackReason: 'unexpected_provider_failure',
      );
    }
  }

  AiChatResult _fallback({
    required AiInputAnalysis analysis,
    required List<AiMenuRecommendation> catalogMatches,
    required AiQuotaSnapshot quota,
    required AiResponseStatus status,
    required String fallbackReason,
  }) => buildAiFallbackResponse(
    config: _config,
    analysis: analysis,
    catalogMatches: catalogMatches,
    quota: quota,
    status: status,
    fallbackReason: fallbackReason,
  );
}

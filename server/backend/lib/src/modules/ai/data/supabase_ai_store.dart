import 'package:http/http.dart' as http;
import 'package:kantin_cerdas_backend/src/infrastructure/supabase/supabase_client_factory.dart';
import 'package:kantin_cerdas_backend/src/infrastructure/supabase/supabase_rpc_helper.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_errors.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_models.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_store.dart';
import 'package:supabase/supabase.dart';

class SupabaseAiStore implements AiStore {
  const SupabaseAiStore(this._factory, {this._httpClient});

  final SupabaseClientFactory _factory;
  final http.Client? _httpClient;

  @override
  Future<AiQuotaSnapshot> getQuotaStatus(
    String customerId, {
    required int dailyLimit,
    required int projectDailyCap,
    DateTime? now,
  }) async {
    final map = await _rpcObject('kc_ai_get_quota_status', {
      'p_customer_id': customerId,
      'p_daily_limit': dailyLimit,
      'p_project_daily_cap': projectDailyCap,
      'p_now': now?.toUtc().toIso8601String(),
    });
    return AiQuotaSnapshot.fromJson(map);
  }

  @override
  Future<AiQuotaReservation> reserveCall(
    String customerId, {
    required String requestKind,
    required String providerModel,
    required int dailyLimit,
    required int projectDailyCap,
    DateTime? now,
  }) async {
    final map = await _rpcObject('kc_ai_reserve_call', {
      'p_customer_id': customerId,
      'p_request_kind': requestKind,
      'p_provider_model': providerModel,
      'p_daily_limit': dailyLimit,
      'p_project_daily_cap': projectDailyCap,
      'p_now': now?.toUtc().toIso8601String(),
    });
    return AiQuotaReservation.fromJson(map);
  }

  @override
  Future<void> finalizeAttempt(
    String customerId, {
    required String attemptId,
    required String status,
  }) async {
    await _rpcObject('kc_ai_finalize_attempt', {
      'p_customer_id': customerId,
      'p_attempt_id': attemptId,
      'p_status': status,
    });
  }

  @override
  Future<List<AiMenuRecommendation>> searchCatalog({
    required String query,
    int? maxPrice,
    bool includeUnavailable = false,
    int limit = 24,
  }) async {
    final map = await _rpcObject('kc_ai_search_catalog', {
      'p_query': query,
      'p_max_price': maxPrice,
      'p_include_unavailable': includeUnavailable,
      'p_limit': limit,
    });
    return _decodeRecommendations(map['items']);
  }

  @override
  Future<List<AiMenuRecommendation>> verifyMenuCandidates(
    List<String> menuIds, {
    int? maxPrice,
    bool includeUnavailable = false,
  }) async {
    if (menuIds.isEmpty) return const [];
    final map = await _rpcObject('kc_ai_verify_menu_candidates', {
      'p_menu_ids': menuIds,
      'p_max_price': maxPrice,
      'p_include_unavailable': includeUnavailable,
    });
    return _decodeRecommendations(map['items']);
  }

  List<AiMenuRecommendation> _decodeRecommendations(Object? rawItems) {
    if (rawItems is! List) return const [];
    return [
      for (final item in rawItems)
        if (item is Map)
          AiMenuRecommendation.fromJson(Map<String, Object?>.from(item)),
    ];
  }

  Future<Map<String, Object?>> _rpcObject(
    String fn,
    Map<String, Object?> params,
  ) => runSupabaseRpc(
    factory: _factory,
    httpClient: _httpClient,
    fn: fn,
    params: params,
    decode: (result) => decodeRpcObject(
      result,
      () => const AiFailure(AiFailureCode.unavailable),
    ),
    onPostgrestError: _mapPostgrestException,
    onUnavailable: () => const AiFailure(AiFailureCode.unavailable),
  );
}

AiFailure _mapPostgrestException(PostgrestException error) {
  const mapping = {
    'KC_AI_CUSTOMER_REQUIRED': AiFailureCode.customerRoleRequired,
    'KC_CUSTOMER_INACTIVE': AiFailureCode.customerInactive,
    'KC_AI_INVALID_INPUT': AiFailureCode.invalidInput,
  };
  final code = matchPostgrestErrorToken(error, mapping);
  return code == null
      ? const AiFailure(AiFailureCode.unavailable)
      : AiFailure(code);
}

import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_errors.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/presentation/ai_request_parser.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/presentation/routes/ai_route_context.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/auth_gateway.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void registerAiRecommendationRoutes(
  Router router, {
  required AiRouteContext context,
}) {
  Future<Response> handleRecommendations(
    AuthAccount actor, {
    required String query,
    required Object? rawMaxBudget,
    required Object? rawIncludeUnavailable,
  }) async {
    if (query.length > 200) {
      throw const AiFailure(
        AiFailureCode.invalidInput,
        'Panjang query maksimal 200 karakter.',
      );
    }
    final maxBudget = readAiOptionalBudget(rawMaxBudget);
    final includeUnavailable =
        readAiOptionalBool(rawIncludeUnavailable) ?? false;
    final rec = await context.service.recommendCatalog(
      actor.id,
      query: query,
      maxBudget: maxBudget,
      includeUnavailable: includeUnavailable,
    );
    return ApiResponse.success(
      data: {
        'items': [for (final item in rec.items) item.toJson()],
        'quota': rec.quota.toJson(),
      },
      headers: noStoreHeaders,
    );
  }

  // Pure backend catalog recommendations & budget filter (consumes 0 AI quota).
  router.get('/recommendations', (Request request) async {
    final actor = await context.requireCustomerActor(request);
    final params = request.url.queryParameters;
    return handleRecommendations(
      actor,
      query: (params['q'] ?? '').trim(),
      rawMaxBudget: params['max_budget'],
      rawIncludeUnavailable: params['include_unavailable'],
    );
  });

  router.post('/recommendations', (Request request) async {
    final actor = await context.requireCustomerActor(request);
    final body = await readAiJsonBody(request);
    final rawQuery = body['query'];
    return handleRecommendations(
      actor,
      query: rawQuery == null ? '' : rawQuery.toString().trim(),
      rawMaxBudget: body['max_budget'],
      rawIncludeUnavailable: body['include_unavailable'],
    );
  });
}

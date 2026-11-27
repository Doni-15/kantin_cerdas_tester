import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/presentation/ai_request_parser.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/presentation/routes/ai_route_context.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void registerAiChatRoutes(Router router, {required AiRouteContext context}) {
  // Hybrid chat endpoint: backend catalog grounding + optional gated Gemini + strict fallback.
  router.post('/chat', (Request request) async {
    final actor = await context.requireCustomerActor(request);
    final body = await readAiJsonBody(request);
    final message = readAiMessageText(body);
    final maxBudget = readAiOptionalBudget(body['max_budget']);
    final includeUnavailable = readAiOptionalBool(body['include_unavailable']);
    final result = await context.service.chat(
      actor.id,
      message: message,
      maxBudget: maxBudget,
      includeUnavailable: includeUnavailable,
    );
    return ApiResponse.success(data: result.toJson(), headers: noStoreHeaders);
  });
}

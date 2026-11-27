import 'package:kantin_cerdas_backend/src/core/auth/auth_guard.dart';
import 'package:kantin_cerdas_backend/src/core/errors/api_exception.dart';
import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/application/ai_service.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_errors.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/presentation/ai_failure_mapper.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/presentation/routes/ai_chat_routes.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/presentation/routes/ai_recommendation_routes.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/presentation/routes/ai_route_context.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/presentation/routes/ai_status_routes.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/auth_gateway.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/avatar_store.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

Handler buildAiHandler(
  AuthGateway auth, {
  required AvatarStore avatars,
  required AiService service,
}) {
  final router = Router(notFoundHandler: notFoundNoStoreResponse);
  final context = AiRouteContext(
    auth: auth,
    avatars: avatars,
    service: service,
  );

  registerAiStatusRoutes(router, context: context);
  registerAiChatRoutes(router, context: context);
  registerAiRecommendationRoutes(router, context: context);

  return (Request request) async {
    try {
      return await router.call(request);
    } on AiFailure catch (failure) {
      final error = aiFailureException(failure);
      return ApiResponse.error(
        statusCode: error.statusCode,
        code: error.code,
        message: error.message,
        headers: noStoreHeaders,
      );
    } on ApiException catch (error) {
      return ApiResponse.error(
        statusCode: error.statusCode,
        code: error.code,
        message: error.message,
        headers: noStoreHeaders,
      );
    } on AuthFailure catch (failure) {
      final error = authFailureException(failure);
      return ApiResponse.error(
        statusCode: error.statusCode,
        code: error.code,
        message: error.message,
        headers: noStoreHeaders,
      );
    }
  };
}

import 'package:kantin_cerdas_backend/src/core/auth/auth_guard.dart';
import 'package:kantin_cerdas_backend/src/core/errors/api_exception.dart';
import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/auth_gateway.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/avatar_store.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/domain/catalog_store.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/presentation/catalog_request_parser.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/presentation/routes/catalog_menu_routes.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/presentation/routes/catalog_route_context.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/presentation/routes/catalog_stall_routes.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

Handler buildCatalogHandler(
  AuthGateway auth,
  AvatarStore avatars,
  CatalogStore store,
) {
  final router = Router();
  final context = CatalogRouteContext(
    auth: auth,
    avatars: avatars,
    store: store,
  );

  registerCatalogStallRoutes(router, context: context);
  registerCatalogMenuRoutes(router, context: context);

  return (request) async {
    final ApiException error;
    try {
      return await router.call(request);
    } on AuthFailure catch (failure) {
      error = authFailureException(failure);
    } on ApiException catch (exception) {
      error = exception;
    } on CatalogUnavailable {
      error = ApiException(
        statusCode: 503,
        code: 'CATALOG_UNAVAILABLE',
        message: 'Katalog sedang tidak tersedia. Coba lagi.',
      );
    } on FormatException {
      error = invalidCatalogQueryException();
    }
    return ApiResponse.error(
      statusCode: error.statusCode,
      code: error.code,
      message: error.message,
      headers: noStoreHeaders,
    );
  };
}

import 'package:kantin_cerdas_backend/src/core/errors/api_exception.dart';
import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/domain/catalog_store.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/presentation/catalog_request_parser.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/presentation/routes/catalog_route_context.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void registerCatalogStallRoutes(
  Router router, {
  required CatalogRouteContext context,
}) {
  router.get(
    '/stalls',
    (Request request) =>
        context.listCollection(request, CatalogCollection.stalls),
  );

  router.get('/stalls/<id>', (Request request, String id) async {
    await context.requireProfile(request);
    final rows = await context.store.read(
      CatalogCollection.stalls,
      query: '',
      after: null,
      stallId: parseOptionalCatalogUuid(id),
      limit: 1,
    );
    if (rows.isEmpty) {
      throw ApiException(
        statusCode: 404,
        code: 'STALL_NOT_FOUND',
        message: 'Stan tidak ditemukan.',
      );
    }
    return ApiResponse.success(data: rows.single.item, headers: noStoreHeaders);
  });
}

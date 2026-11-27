import 'package:kantin_cerdas_backend/src/modules/catalog/domain/catalog_store.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/presentation/routes/catalog_route_context.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void registerCatalogMenuRoutes(
  Router router, {
  required CatalogRouteContext context,
}) {
  router.get(
    '/menu',
    (Request request) =>
        context.listCollection(request, CatalogCollection.menu),
  );
}

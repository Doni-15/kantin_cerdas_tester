import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/presentation/owner_request_parser.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/presentation/routes/owner_route_context.dart';

void registerOwnerCategoryRoutes(
  Router router, {
  required OwnerRouteContext context,
}) {
  router.get('/categories', (Request request) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: {'items': await context.service.listCategories(owner.id)},
      headers: noStoreHeaders,
    );
  });

  router.post('/categories', (Request request) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    return ApiResponse.success(
      statusCode: 201,
      data: await context.service.createCategory(
        owner.id,
        name: readRequiredText(body, 'name', maxLength: 60),
      ),
      headers: noStoreHeaders,
    );
  });

  router.put('/categories/<id>', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    final categoryId = requireOwnerUuid(id);
    final body = await readOwnerJsonBody(request);
    return ApiResponse.success(
      data: await context.service.renameCategory(
        owner.id,
        categoryId: categoryId,
        name: readRequiredText(body, 'name', maxLength: 60),
      ),
      headers: noStoreHeaders,
    );
  });

  router.delete('/categories/<id>', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    final categoryId = requireOwnerUuid(id);
    await context.service.deleteCategory(owner.id, categoryId: categoryId);
    return ApiResponse.success(data: null, headers: noStoreHeaders);
  });
}

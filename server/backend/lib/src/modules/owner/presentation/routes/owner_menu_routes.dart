import 'package:kantin_cerdas_backend/src/core/errors/owner_errors.dart';
import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/presentation/owner_request_parser.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/presentation/routes/owner_route_context.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void registerOwnerMenuRoutes(
  Router router, {
  required OwnerRouteContext context,
}) {
  router.get('/menus', (Request request) async {
    final owner = await context.requireOwner(request);
    final params = request.url.queryParameters;
    final archivedParam = params['archived'];
    final bool? archived = switch (archivedParam) {
      null || '' || 'all' => null,
      'true' => true,
      'false' => false,
      _ => throw const OwnerFailure(OwnerFailureCode.invalidInput),
    };
    final query = (params['q'] ?? '').trim();
    if (query.runes.length > 100 || hasStrictControlChars(query)) {
      throw const OwnerFailure(OwnerFailureCode.invalidInput);
    }
    return ApiResponse.success(
      data: {
        'items': await context.service.listMenus(
          owner.id,
          archived: archived,
          query: query,
        ),
      },
      headers: noStoreHeaders,
    );
  });

  router.post('/menus', (Request request) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    final menu = await context.service.createMenu(
      owner.id,
      name: readRequiredText(body, 'name', maxLength: 120),
      categoryId: requireOwnerUuid(
        readRequiredText(body, 'category_id', maxLength: 64),
      ),
      price: readIntField(body, 'price', min: 1, max: 100000000),
      isAvailable: readBoolField(body, 'is_available', defaultValue: true),
      description: readOptionalText(body, 'description', maxLength: 2000),
    );
    return ApiResponse.success(
      statusCode: 201,
      data: menu,
      headers: noStoreHeaders,
    );
  });

  router.put('/menus/<id>', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    final menuId = requireOwnerUuid(id);
    final body = await readOwnerJsonBody(request);
    final menu = await context.service.updateMenu(
      owner.id,
      menuId: menuId,
      name: readRequiredText(body, 'name', maxLength: 120),
      categoryId: requireOwnerUuid(
        readRequiredText(body, 'category_id', maxLength: 64),
      ),
      price: readIntField(body, 'price', min: 1, max: 100000000),
      isAvailable: readBoolField(body, 'is_available'),
      description: readOptionalText(body, 'description', maxLength: 2000),
    );
    return ApiResponse.success(data: menu, headers: noStoreHeaders);
  });

  router.put('/menus/<id>/availability', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    final menuId = requireOwnerUuid(id);
    final body = await readOwnerJsonBody(request);
    return ApiResponse.success(
      data: await context.service.setMenuAvailability(
        owner.id,
        menuId: menuId,
        isAvailable: readBoolField(body, 'is_available'),
      ),
      headers: noStoreHeaders,
    );
  });

  router.post('/menus/<id>/archive', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: await context.service.archiveMenu(
        owner.id,
        menuId: requireOwnerUuid(id),
      ),
      headers: noStoreHeaders,
    );
  });

  router.post('/menus/<id>/restore', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: await context.service.restoreMenu(
        owner.id,
        menuId: requireOwnerUuid(id),
      ),
      headers: noStoreHeaders,
    );
  });
}

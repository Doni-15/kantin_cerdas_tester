import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/presentation/owner_request_parser.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/presentation/routes/owner_route_context.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void registerOwnerStallRoutes(
  Router router, {
  required OwnerRouteContext context,
}) {
  router.get('/stall', (Request request) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: await context.service.getStall(owner.id),
      headers: noStoreHeaders,
    );
  });

  router.post('/stall', (Request request) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    final result = await context.service.createStall(
      owner.id,
      name: readRequiredText(body, 'name', maxLength: 120),
      campus: readRequiredText(body, 'campus', maxLength: 120),
      block: readRequiredText(body, 'block', maxLength: 60),
      description: readOptionalText(body, 'description', maxLength: 2000),
      waitMinutes: readIntField(
        body,
        'wait_minutes',
        min: 0,
        max: 240,
        defaultValue: 0,
      ),
    );
    return ApiResponse.success(
      statusCode: 201,
      data: result,
      headers: noStoreHeaders,
    );
  });

  router.put('/stall', (Request request) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    final result = await context.service.updateStall(
      owner.id,
      name: readRequiredText(body, 'name', maxLength: 120),
      campus: readRequiredText(body, 'campus', maxLength: 120),
      block: readRequiredText(body, 'block', maxLength: 60),
      description: readOptionalText(body, 'description', maxLength: 2000),
      waitMinutes: readIntField(
        body,
        'wait_minutes',
        min: 0,
        max: 240,
        defaultValue: 0,
      ),
    );
    return ApiResponse.success(data: result, headers: noStoreHeaders);
  });

  router.put('/stall/schedule', (Request request) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    final schedules = readSchedulesBody(body);
    return ApiResponse.success(
      data: await context.service.setSchedule(owner.id, schedules),
      headers: noStoreHeaders,
    );
  });

  router.post('/stall/publish', (Request request) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: await context.service.publishStall(owner.id),
      headers: noStoreHeaders,
    );
  });

  router.put('/stall/open-status', (Request request) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    return ApiResponse.success(
      data: await context.service.setStallOpen(
        owner.id,
        isOpen: readBoolField(body, 'is_open'),
      ),
      headers: noStoreHeaders,
    );
  });
}

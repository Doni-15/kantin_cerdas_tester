import 'package:kantin_cerdas_backend/src/core/errors/owner_errors.dart';
import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/presentation/owner_request_parser.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/presentation/routes/owner_route_context.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void registerOwnerOrderRoutes(
  Router router, {
  required OwnerRouteContext context,
}) {
  router.get('/orders', (Request request) async {
    final owner = await context.requireOwner(request);
    final params = request.url.queryParameters;
    final scope = params['scope'] ?? 'active';
    if (scope != 'active' && scope != 'history') {
      throw const OwnerFailure(OwnerFailureCode.invalidInput);
    }
    final status = params['status']?.trim();
    final query = (params['q'] ?? '').trim();
    final limit = int.tryParse(params['limit'] ?? '30') ?? -1;
    final offset = int.tryParse(params['offset'] ?? '0') ?? -1;
    if (limit < 1 ||
        limit > 100 ||
        offset < 0 ||
        query.runes.length > 100 ||
        hasStrictControlChars(query)) {
      throw const OwnerFailure(OwnerFailureCode.invalidInput);
    }
    return ApiResponse.success(
      data: await context.service.listOrders(
        owner.id,
        scope: scope,
        status: (status == null || status.isEmpty) ? null : status,
        query: query,
        limit: limit,
        offset: offset,
      ),
      headers: noStoreHeaders,
    );
  });

  // Must be registered before /orders/<id>
  router.get('/orders/lookup', (Request request) async {
    final owner = await context.requireOwner(request);
    final code = (request.url.queryParameters['code'] ?? '').trim();
    if (code.isEmpty || code.runes.length > 40 || hasStrictControlChars(code)) {
      throw const OwnerFailure(OwnerFailureCode.invalidInput);
    }
    return ApiResponse.success(
      data: await context.service.lookupOrder(owner.id, orderNumber: code),
      headers: noStoreHeaders,
    );
  });

  router.get('/orders/<id>', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: await context.service.getOrder(
        owner.id,
        orderId: requireOwnerUuid(id),
      ),
      headers: noStoreHeaders,
    );
  });

  router.post('/orders/<id>/accept', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: await context.service.transitionOrder(
        owner.id,
        orderId: requireOwnerUuid(id),
        action: 'accept',
      ),
      headers: noStoreHeaders,
    );
  });

  router.post('/orders/<id>/reject', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    return ApiResponse.success(
      data: await context.service.transitionOrder(
        owner.id,
        orderId: requireOwnerUuid(id),
        action: 'reject',
        reason: readRequiredReason(body),
      ),
      headers: noStoreHeaders,
    );
  });

  router.post('/orders/<id>/ready', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: await context.service.transitionOrder(
        owner.id,
        orderId: requireOwnerUuid(id),
        action: 'ready',
      ),
      headers: noStoreHeaders,
    );
  });

  router.post('/orders/<id>/fail-fulfillment', (
    Request request,
    String id,
  ) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    return ApiResponse.success(
      data: await context.service.transitionOrder(
        owner.id,
        orderId: requireOwnerUuid(id),
        action: 'fail_fulfillment',
        reason: readRequiredReason(body),
      ),
      headers: noStoreHeaders,
    );
  });

  router.post('/orders/<id>/complete', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    final cashReceived = readBoolField(
      body,
      'cash_received',
      defaultValue: false,
    );
    final foodHandedOver = readBoolField(
      body,
      'food_handed_over',
      defaultValue: false,
    );
    if (!cashReceived || !foodHandedOver) {
      throw const OwnerFailure(OwnerFailureCode.completeConfirmationRequired);
    }
    return ApiResponse.success(
      data: await context.service.transitionOrder(
        owner.id,
        orderId: requireOwnerUuid(id),
        action: 'complete',
        cashReceived: true,
        foodHandedOver: true,
      ),
      headers: noStoreHeaders,
    );
  });

  router.post('/orders/<id>/not-picked-up', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: await context.service.transitionOrder(
        owner.id,
        orderId: requireOwnerUuid(id),
        action: 'not_picked_up',
      ),
      headers: noStoreHeaders,
    );
  });

  router.post('/orders/<id>/fail-pickup', (Request request, String id) async {
    final owner = await context.requireOwner(request);
    final body = await readOwnerJsonBody(request);
    return ApiResponse.success(
      data: await context.service.transitionOrder(
        owner.id,
        orderId: requireOwnerUuid(id),
        action: 'fail_pickup',
        reason: readRequiredReason(body),
      ),
      headers: noStoreHeaders,
    );
  });
}

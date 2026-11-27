import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/customer/domain/customer_errors.dart';
import 'package:kantin_cerdas_backend/src/modules/customer/presentation/customer_request_parser.dart';
import 'package:kantin_cerdas_backend/src/modules/customer/presentation/routes/customer_route_context.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

/// Idempotent atomic cash checkout routes.
/// Must be registered before [registerCustomerOrderRoutes] so `/orders/attempts/<id>`
/// precedes `/orders/<id>`.
void registerCustomerCheckoutRoutes(
  Router router, {
  required CustomerRouteContext context,
}) {
  router.post('/checkout/attempts', (Request request) async {
    final customer = await context.requireActor(request);
    final body = await readCustomerJsonBody(request);
    final expectedVersion = readCustomerIntField(
      body,
      'expected_version',
      min: 1,
      max: 100000000,
    );
    return ApiResponse.success(
      statusCode: 201,
      data: await context.service.createCheckoutAttempt(
        customer.id,
        expectedVersion: expectedVersion,
      ),
      headers: noStoreHeaders,
    );
  });

  router.get('/orders/attempts/<id>', (Request request, String id) async {
    final customer = await context.requireActor(request);
    final attemptId = requireCustomerUuid(id);
    final result = await context.service.getOrderByAttempt(
      customer.id,
      attemptId: attemptId,
    );
    if (result == null) {
      throw const CustomerFailure(CustomerFailureCode.orderNotFound);
    }
    return ApiResponse.success(data: result, headers: noStoreHeaders);
  });

  router.post('/orders', (Request request) async {
    final customer = await context.requireActor(request);
    final body = await readCustomerJsonBody(request);
    final attemptId = optionalCustomerUuid(
      body['attempt_id'] ?? body['idempotency_key'],
    );
    if (attemptId == null) {
      throw const CustomerFailure(CustomerFailureCode.invalidInput);
    }
    final expectedVersion = readCustomerIntField(
      body,
      'expected_version',
      min: 1,
      max: 100000000,
    );
    final result = await context.service.checkout(
      customer.id,
      customerName: customer.displayName ?? 'Customer',
      attemptId: attemptId,
      expectedVersion: expectedVersion,
    );
    final replayed = result['replayed'] == true;
    return ApiResponse.success(
      statusCode: replayed ? 200 : 201,
      data: result,
      headers: noStoreHeaders,
    );
  });
}

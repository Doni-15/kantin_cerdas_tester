import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/presentation/routes/owner_route_context.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void registerOwnerDashboardRoutes(
  Router router, {
  required OwnerRouteContext context,
}) {
  router.get('/dashboard', (Request request) async {
    final owner = await context.requireOwner(request);
    return ApiResponse.success(
      data: await context.service.getDashboard(owner.id),
      headers: noStoreHeaders,
    );
  });
}

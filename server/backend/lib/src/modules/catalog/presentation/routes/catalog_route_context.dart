import 'package:kantin_cerdas_backend/src/core/auth/auth_guard.dart';
import 'package:kantin_cerdas_backend/src/core/http/api_response.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/auth_gateway.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/avatar_store.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/domain/catalog_store.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/presentation/catalog_request_parser.dart';
import 'package:shelf/shelf.dart';

class CatalogRouteContext {
  const CatalogRouteContext({
    required this.auth,
    required this.avatars,
    required this.store,
  });

  final AuthGateway auth;
  final AvatarStore avatars;
  final CatalogStore store;

  Future<void> requireProfile(Request request) async {
    final actor = await auth.account(requireBearer(request));
    if (actor.displayName == null || !await avatars.exists(actor.id)) {
      throw AuthFailure.profileIncomplete;
    }
  }

  Future<Response> listCollection(
    Request request,
    CatalogCollection collection,
  ) async {
    await requireProfile(request);
    final parsed = parseCatalogListQuery(
      request,
      allowStallId: collection == CatalogCollection.menu,
    );
    final rows = await store.read(
      collection,
      query: parsed.query,
      after: parsed.after,
      stallId: parsed.stallId,
      limit: parsed.limit + 1,
    );
    final items = rows.take(parsed.limit).toList();
    return ApiResponse.success(
      data: {
        'items': items.map((entry) => entry.item).toList(),
        'next_cursor': rows.length > parsed.limit ? items.last.id : null,
      },
      headers: noStoreHeaders,
    );
  }
}

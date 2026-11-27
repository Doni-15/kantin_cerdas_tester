import 'package:kantin_cerdas_backend/src/core/errors/api_exception.dart';
import 'package:kantin_cerdas_backend/src/core/http/http_helpers.dart';
import 'package:shelf/shelf.dart';

typedef CatalogListQuery = ({
  String query,
  String? after,
  String? stallId,
  int limit,
});

CatalogListQuery parseCatalogListQuery(
  Request request, {
  required bool allowStallId,
}) {
  final params = request.url.queryParametersAll;
  final allowed = {'q', 'cursor', 'limit', if (allowStallId) 'stall_id'};
  if (params.entries.any(
    (entry) => !allowed.contains(entry.key) || entry.value.length != 1,
  )) {
    throw invalidCatalogQueryException();
  }
  final query = params['q']?.single.trim() ?? '';
  final limit = int.tryParse(params['limit']?.single ?? '20', radix: 10);
  if (query.runes.length > 100 ||
      hasStrictControlChars(query) ||
      limit == null ||
      limit < 1 ||
      limit > 40) {
    throw invalidCatalogQueryException();
  }
  return (
    query: query,
    after: parseOptionalCatalogUuid(params['cursor']?.single),
    stallId: parseOptionalCatalogUuid(params['stall_id']?.single),
    limit: limit,
  );
}

String? parseOptionalCatalogUuid(String? value) {
  if (value == null) return null;
  if (!isValidUuid(value)) throw invalidCatalogQueryException();
  return value.toLowerCase();
}

ApiException invalidCatalogQueryException() => ApiException(
  statusCode: 400,
  code: 'INVALID_CATALOG_QUERY',
  message: 'Parameter katalog tidak valid.',
);

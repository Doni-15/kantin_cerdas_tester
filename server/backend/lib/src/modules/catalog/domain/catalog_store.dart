enum CatalogCollection { stalls, menu }

typedef CatalogEntry = ({String id, Map<String, Object?> item});

abstract interface class CatalogStore {
  Future<List<CatalogEntry>> read(
    CatalogCollection collection, {
    required String query,
    required String? after,
    required String? stallId,
    required int limit,
  });
}

class CatalogUnavailable implements Exception {
  const CatalogUnavailable();
}

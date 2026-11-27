import 'package:http/http.dart' as http;
import 'package:kantin_cerdas_backend/src/infrastructure/supabase/supabase_client_factory.dart';
import 'package:kantin_cerdas_backend/src/infrastructure/supabase/supabase_rpc_helper.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/domain/catalog_store.dart';

class SupabaseCatalogStore implements CatalogStore {
  const SupabaseCatalogStore(this._factory, {this._httpClient});

  final SupabaseClientFactory _factory;
  final http.Client? _httpClient;

  @override
  Future<List<CatalogEntry>> read(
    CatalogCollection collection, {
    required String query,
    required String? after,
    required String? stallId,
    required int limit,
  }) => runSupabaseRpc(
    factory: _factory,
    httpClient: _httpClient,
    fn: switch (collection) {
      CatalogCollection.stalls => 'kc_catalog_stalls',
      CatalogCollection.menu => 'kc_catalog_menu',
    },
    params: {
      'p_query': query,
      'p_after': after,
      'p_stall_id': stallId,
      'p_limit': limit,
    },
    decode: (result) {
      if (result is! List<dynamic> || result.length > limit) {
        throw const CatalogUnavailable();
      }
      return [
        for (final row in result)
          switch (row) {
            {'id': final String id, 'item': final Map<String, Object?> item}
                when item['id'] == id =>
              (id: id, item: item),
            _ => throw const CatalogUnavailable(),
          },
      ];
    },
    onPostgrestError: (_) => const CatalogUnavailable(),
    onUnavailable: () => const CatalogUnavailable(),
  );
}

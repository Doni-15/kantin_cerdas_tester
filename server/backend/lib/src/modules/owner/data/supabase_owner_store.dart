import 'package:http/http.dart' as http;
import 'package:kantin_cerdas_backend/src/core/errors/owner_errors.dart';
import 'package:kantin_cerdas_backend/src/infrastructure/supabase/supabase_client_factory.dart';
import 'package:kantin_cerdas_backend/src/infrastructure/supabase/supabase_rpc_helper.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/data/supabase_owner_error_mapper.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/domain/owner_store.dart';

class SupabaseOwnerStore implements OwnerStore {
  const SupabaseOwnerStore(this._factory, {this._httpClient});

  final SupabaseClientFactory _factory;
  final http.Client? _httpClient;

  @override
  Future<Map<String, Object?>> getStall(String ownerId) =>
      _rpcObject('kc_owner_get_stall', {'p_owner_id': ownerId});

  @override
  Future<Map<String, Object?>> createStall(
    String ownerId, {
    required String name,
    required String campus,
    required String block,
    required String description,
    required int waitMinutes,
  }) => _rpcObject('kc_owner_create_stall', {
    'p_owner_id': ownerId,
    'p_name': name,
    'p_campus': campus,
    'p_block': block,
    'p_description': description,
    'p_wait_minutes': waitMinutes,
  });

  @override
  Future<Map<String, Object?>> updateStall(
    String ownerId, {
    required String name,
    required String campus,
    required String block,
    required String description,
    required int waitMinutes,
  }) => _rpcObject('kc_owner_update_stall', {
    'p_owner_id': ownerId,
    'p_name': name,
    'p_campus': campus,
    'p_block': block,
    'p_description': description,
    'p_wait_minutes': waitMinutes,
  });

  @override
  Future<Map<String, Object?>> setStallPhoto(
    String ownerId, {
    required String? photoPath,
  }) => _rpcObject('kc_owner_set_stall_photo', {
    'p_owner_id': ownerId,
    'p_photo_path': photoPath,
  });

  @override
  Future<Map<String, Object?>> setStallSchedule(
    String ownerId,
    List<OwnerScheduleInput> schedules,
  ) => _rpcObject('kc_owner_set_stall_schedule', {
    'p_owner_id': ownerId,
    'p_schedules': [
      for (final day in schedules)
        {
          'day_of_week': day.dayOfWeek,
          'is_open_day': day.isOpenDay,
          'open_time': day.openTime,
          'close_time': day.closeTime,
        },
    ],
  });

  @override
  Future<Map<String, Object?>> publishStall(String ownerId) =>
      _rpcObject('kc_owner_publish_stall', {'p_owner_id': ownerId});

  @override
  Future<Map<String, Object?>> setStallOpen(
    String ownerId, {
    required bool isOpen,
  }) => _rpcObject('kc_owner_set_stall_open', {
    'p_owner_id': ownerId,
    'p_is_open': isOpen,
  });

  @override
  Future<List<Map<String, Object?>>> listCategories(String ownerId) =>
      _rpcList('kc_owner_list_categories', {'p_owner_id': ownerId});

  @override
  Future<Map<String, Object?>> createCategory(
    String ownerId, {
    required String name,
  }) => _rpcObject('kc_owner_create_category', {
    'p_owner_id': ownerId,
    'p_name': name,
  });

  @override
  Future<Map<String, Object?>> renameCategory(
    String ownerId, {
    required String categoryId,
    required String name,
  }) => _rpcObject('kc_owner_rename_category', {
    'p_owner_id': ownerId,
    'p_category_id': categoryId,
    'p_name': name,
  });

  @override
  Future<void> deleteCategory(String ownerId, {required String categoryId}) =>
      _call<void>('kc_owner_delete_category', {
        'p_owner_id': ownerId,
        'p_category_id': categoryId,
      }, (_) {});

  @override
  Future<List<Map<String, Object?>>> listMenus(
    String ownerId, {
    bool? archived,
    required String query,
  }) => _rpcList('kc_owner_list_menus', {
    'p_owner_id': ownerId,
    'p_archived': archived,
    'p_query': query,
  });

  @override
  Future<Map<String, Object?>> createMenu(
    String ownerId, {
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    required String description,
  }) => _rpcObject('kc_owner_create_menu', {
    'p_owner_id': ownerId,
    'p_name': name,
    'p_category_id': categoryId,
    'p_price': price,
    'p_is_available': isAvailable,
    'p_description': description,
  });

  @override
  Future<Map<String, Object?>> updateMenu(
    String ownerId, {
    required String menuId,
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    required String description,
  }) => _rpcObject('kc_owner_update_menu', {
    'p_owner_id': ownerId,
    'p_menu_id': menuId,
    'p_name': name,
    'p_category_id': categoryId,
    'p_price': price,
    'p_is_available': isAvailable,
    'p_description': description,
  });

  @override
  Future<Map<String, Object?>> setMenuAvailability(
    String ownerId, {
    required String menuId,
    required bool isAvailable,
  }) => _rpcObject('kc_owner_set_menu_availability', {
    'p_owner_id': ownerId,
    'p_menu_id': menuId,
    'p_is_available': isAvailable,
  });

  @override
  Future<Map<String, Object?>> archiveMenu(
    String ownerId, {
    required String menuId,
  }) => _rpcObject('kc_owner_archive_menu', {
    'p_owner_id': ownerId,
    'p_menu_id': menuId,
  });

  @override
  Future<Map<String, Object?>> restoreMenu(
    String ownerId, {
    required String menuId,
  }) => _rpcObject('kc_owner_restore_menu', {
    'p_owner_id': ownerId,
    'p_menu_id': menuId,
  });

  @override
  Future<Map<String, Object?>> setMenuPhoto(
    String ownerId, {
    required String menuId,
    required String? photoPath,
  }) => _rpcObject('kc_owner_set_menu_photo', {
    'p_owner_id': ownerId,
    'p_menu_id': menuId,
    'p_photo_path': photoPath,
  });

  @override
  Future<Map<String, Object?>> getDashboard(String ownerId) =>
      _rpcObject('kc_owner_dashboard', {'p_owner_id': ownerId});

  @override
  Future<Map<String, Object?>> listOrders(
    String ownerId, {
    required String scope,
    String? status,
    required String query,
    required int limit,
    required int offset,
  }) => _rpcObject('kc_owner_list_orders', {
    'p_owner_id': ownerId,
    'p_scope': scope,
    'p_status': status,
    'p_query': query,
    'p_limit': limit,
    'p_offset': offset,
  });

  @override
  Future<Map<String, Object?>?> lookupOrder(
    String ownerId, {
    required String orderNumber,
  }) => _rpcNullableObject('kc_owner_lookup_order', {
    'p_owner_id': ownerId,
    'p_order_number': orderNumber,
  });

  @override
  Future<Map<String, Object?>?> getOrder(
    String ownerId, {
    required String orderId,
  }) => _rpcNullableObject('kc_owner_get_order', {
    'p_owner_id': ownerId,
    'p_order_id': orderId,
  });

  @override
  Future<Map<String, Object?>> transitionOrder(
    String ownerId, {
    required String orderId,
    required String action,
    String? reason,
    bool cashReceived = false,
    bool foodHandedOver = false,
  }) => _rpcObject('kc_owner_transition_order', {
    'p_owner_id': ownerId,
    'p_order_id': orderId,
    'p_action': action,
    'p_reason': reason,
    'p_cash_received': cashReceived,
    'p_food_handed_over': foodHandedOver,
  });

  Future<Map<String, Object?>> _rpcObject(
    String fn,
    Map<String, Object?> params,
  ) => _call(
    fn,
    params,
    (result) => decodeRpcObject(
      result,
      () => const OwnerFailure(OwnerFailureCode.unavailable),
    ),
  );

  Future<Map<String, Object?>?> _rpcNullableObject(
    String fn,
    Map<String, Object?> params,
  ) => _call(
    fn,
    params,
    (result) => decodeRpcNullableObject(
      result,
      () => const OwnerFailure(OwnerFailureCode.unavailable),
    ),
  );

  Future<List<Map<String, Object?>>> _rpcList(
    String fn,
    Map<String, Object?> params,
  ) => _call(
    fn,
    params,
    (result) => decodeRpcList(
      result,
      () => const OwnerFailure(OwnerFailureCode.unavailable),
    ),
  );

  Future<T> _call<T>(
    String fn,
    Map<String, Object?> params,
    T Function(dynamic) decode,
  ) => runSupabaseRpc(
    factory: _factory,
    httpClient: _httpClient,
    fn: fn,
    params: params,
    decode: decode,
    onPostgrestError: mapOwnerPostgrestException,
    onUnavailable: () => const OwnerFailure(OwnerFailureCode.unavailable),
  );
}

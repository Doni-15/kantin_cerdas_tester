import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/customer/data/models/customer_models.dart';

/// Kontrak repository modul Catalog & Customer sesuai backend Shelf `/v1/catalog` dan `/v1/customer`.
abstract interface class CustomerRepository {
  Future<CatalogPageDto<CatalogStallDto>> listStalls({
    required String bearerToken,
    String query = '',
    String? cursor,
    int limit = 20,
  });

  Future<CatalogPageDto<CatalogMenuItemDto>> listMenus({
    required String bearerToken,
    String query = '',
    String? stallId,
    String? cursor,
    int limit = 20,
  });

  Future<CustomerStallDetailDto> getStallDetail({
    required String bearerToken,
    required String stallId,
  });

  Future<CustomerMenuDetailDto> getMenuDetail({
    required String bearerToken,
    required String menuId,
  });

  Future<Uint8List?> getStallPhoto({
    required String bearerToken,
    required String stallId,
  });

  Future<Uint8List?> getMenuPhoto({
    required String bearerToken,
    required String menuId,
  });

  Future<CustomerCartDto> getCart({
    required String bearerToken,
    bool fresh = false,
  });

  Future<CustomerCartDto> addCartItem({
    required String bearerToken,
    required String menuItemId,
    int quantity = 1,
    String? itemNote,
    bool replaceStall = false,
  });

  Future<CustomerCartDto> updateCartItem({
    required String bearerToken,
    required String itemId,
    required int quantity,
    String? itemNote,
    bool includeItemNote = false,
  });

  Future<CustomerCartDto> deleteCartItem({
    required String bearerToken,
    required String itemId,
  });

  Future<CustomerCartDto> setCartNote({
    required String bearerToken,
    String? generalNote,
  });

  Future<CustomerCartDto> acknowledgeCartPrices({
    required String bearerToken,
    int? expectedVersion,
  });

  Future<CustomerCartDto> clearCart({required String bearerToken});

  Future<CheckoutAttemptDto> createCheckoutAttempt({
    required String bearerToken,
    required int expectedVersion,
  });

  Future<CheckoutAttemptLookupDto> getOrderByAttempt({
    required String bearerToken,
    required String attemptId,
  });

  Future<CheckoutResultDto> submitCheckout({
    required String bearerToken,
    required String attemptId,
    required int expectedVersion,
  });

  Future<CustomerOrderListDto> listOrders({
    required String bearerToken,
    required String scope,
    int limit = 30,
    int offset = 0,
  });

  Future<CustomerOrderDetailDto> getOrderDetail({
    required String bearerToken,
    required String orderId,
  });

  Future<CustomerOrderDetailDto> cancelOrder({
    required String bearerToken,
    required String orderId,
  });

  Future<OwnerApplicationStateDto> getOwnerApplicationState({
    required String bearerToken,
  });

  Future<OwnerApplicationStateDto> submitOwnerApplication({
    required String bearerToken,
    required String plannedStallName,
    required String plannedLocation,
    required String reason,
  });
}

class HttpCustomerRepository implements CustomerRepository {
  const HttpCustomerRepository(this._client);

  final KcHttpClient _client;

  @override
  Future<CatalogPageDto<CatalogStallDto>> listStalls({
    required String bearerToken,
    String query = '',
    String? cursor,
    int limit = 20,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/catalog/stalls',
        bearerToken: bearerToken,
        deduplicate: true,
        queryParameters: <String, String>{
          if (query.trim().isNotEmpty) 'q': query.trim(),
          if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
          'limit': '$limit',
        },
      ),
    );
    final rawItems = (data['items'] is List)
        ? (data['items']! as List).whereType<Map<dynamic, dynamic>>()
        : const <Map<dynamic, dynamic>>[];
    return CatalogPageDto<CatalogStallDto>(
      items: rawItems
          .map((e) => CatalogStallDto.fromJson(Map<String, Object?>.from(e)))
          .toList(),
      nextCursor: data['next_cursor'] as String?,
    );
  }

  @override
  Future<CatalogPageDto<CatalogMenuItemDto>> listMenus({
    required String bearerToken,
    String query = '',
    String? stallId,
    String? cursor,
    int limit = 20,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/catalog/menu',
        bearerToken: bearerToken,
        deduplicate: true,
        queryParameters: <String, String>{
          if (query.trim().isNotEmpty) 'q': query.trim(),
          if (stallId != null && stallId.isNotEmpty) 'stall_id': stallId,
          if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
          'limit': '$limit',
        },
      ),
    );
    final rawItems = (data['items'] is List)
        ? (data['items']! as List).whereType<Map<dynamic, dynamic>>()
        : const <Map<dynamic, dynamic>>[];
    return CatalogPageDto<CatalogMenuItemDto>(
      items: rawItems
          .map((e) => CatalogMenuItemDto.fromJson(Map<String, Object?>.from(e)))
          .toList(),
      nextCursor: data['next_cursor'] as String?,
    );
  }

  @override
  Future<CustomerStallDetailDto> getStallDetail({
    required String bearerToken,
    required String stallId,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/customer/stalls/$stallId',
        bearerToken: bearerToken,
        deduplicate: true,
      ),
    );
    return CustomerStallDetailDto.fromJson(data);
  }

  @override
  Future<CustomerMenuDetailDto> getMenuDetail({
    required String bearerToken,
    required String menuId,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/customer/menus/$menuId',
        bearerToken: bearerToken,
        deduplicate: true,
      ),
    );
    return CustomerMenuDetailDto.fromJson(data);
  }

  @override
  Future<Uint8List?> getStallPhoto({
    required String bearerToken,
    required String stallId,
  }) {
    return _client.getBytes(
      '/customer/stalls/$stallId/photo',
      bearerToken: bearerToken,
      deduplicate: true,
    );
  }

  @override
  Future<Uint8List?> getMenuPhoto({
    required String bearerToken,
    required String menuId,
  }) {
    return _client.getBytes(
      '/customer/menus/$menuId/photo',
      bearerToken: bearerToken,
      deduplicate: true,
    );
  }

  @override
  Future<CustomerCartDto> getCart({
    required String bearerToken,
    bool fresh = false,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/customer/cart',
        bearerToken: bearerToken,
        deduplicate: !fresh,
      ),
    );
    return CustomerCartDto.fromJson(data);
  }

  @override
  Future<CustomerCartDto> addCartItem({
    required String bearerToken,
    required String menuItemId,
    int quantity = 1,
    String? itemNote,
    bool replaceStall = false,
  }) async {
    final data = _requireMap(
      await _client.postJson(
        '/customer/cart/items',
        bearerToken: bearerToken,
        body: <String, Object?>{
          'menu_item_id': menuItemId,
          'quantity': quantity,
          if (itemNote != null && itemNote.trim().isNotEmpty)
            'item_note': itemNote.trim(),
          'replace_stall': replaceStall,
        },
      ),
    );
    return CustomerCartDto.fromJson(data);
  }

  @override
  Future<CustomerCartDto> updateCartItem({
    required String bearerToken,
    required String itemId,
    required int quantity,
    String? itemNote,
    bool includeItemNote = false,
  }) async {
    final data = _requireMap(
      await _client.putJson(
        '/customer/cart/items/$itemId',
        bearerToken: bearerToken,
        body: <String, Object?>{
          'quantity': quantity,
          if (includeItemNote) 'item_note': itemNote?.trim(),
        },
      ),
    );
    return CustomerCartDto.fromJson(data);
  }

  @override
  Future<CustomerCartDto> deleteCartItem({
    required String bearerToken,
    required String itemId,
  }) async {
    final data = _requireMap(
      await _client.deleteJson(
        '/customer/cart/items/$itemId',
        bearerToken: bearerToken,
      ),
    );
    return CustomerCartDto.fromJson(data);
  }

  @override
  Future<CustomerCartDto> setCartNote({
    required String bearerToken,
    String? generalNote,
  }) async {
    final data = _requireMap(
      await _client.putJson(
        '/customer/cart/note',
        bearerToken: bearerToken,
        body: <String, Object?>{'general_note': generalNote?.trim()},
      ),
    );
    return CustomerCartDto.fromJson(data);
  }

  @override
  Future<CustomerCartDto> acknowledgeCartPrices({
    required String bearerToken,
    int? expectedVersion,
  }) async {
    final data = _requireMap(
      await _client.postJson(
        '/customer/cart/acknowledge-prices',
        bearerToken: bearerToken,
        body: <String, Object?>{'expected_version': ?expectedVersion},
      ),
    );
    return CustomerCartDto.fromJson(data);
  }

  @override
  Future<CustomerCartDto> clearCart({required String bearerToken}) async {
    final data = _requireMap(
      await _client.deleteJson('/customer/cart', bearerToken: bearerToken),
    );
    return CustomerCartDto.fromJson(data);
  }

  @override
  Future<CheckoutAttemptDto> createCheckoutAttempt({
    required String bearerToken,
    required int expectedVersion,
  }) async {
    final data = _requireMap(
      await _client.postJson(
        '/customer/checkout/attempts',
        bearerToken: bearerToken,
        body: <String, Object?>{'expected_version': expectedVersion},
      ),
    );
    return CheckoutAttemptDto.fromJson(data);
  }

  @override
  Future<CheckoutAttemptLookupDto> getOrderByAttempt({
    required String bearerToken,
    required String attemptId,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/customer/orders/attempts/$attemptId',
        bearerToken: bearerToken,
      ),
    );
    return CheckoutAttemptLookupDto.fromJson(data);
  }

  @override
  Future<CheckoutResultDto> submitCheckout({
    required String bearerToken,
    required String attemptId,
    required int expectedVersion,
  }) async {
    final data = _requireMap(
      await _client.postJson(
        '/customer/orders',
        bearerToken: bearerToken,
        idempotencyKey: attemptId,
        body: <String, Object?>{
          'attempt_id': attemptId,
          'expected_version': expectedVersion,
        },
      ),
    );
    return CheckoutResultDto.fromJson(data);
  }

  @override
  Future<CustomerOrderListDto> listOrders({
    required String bearerToken,
    required String scope,
    int limit = 30,
    int offset = 0,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/customer/orders',
        bearerToken: bearerToken,
        deduplicate: true,
        queryParameters: <String, String>{
          'scope': scope,
          'limit': '$limit',
          'offset': '$offset',
        },
      ),
    );
    return CustomerOrderListDto.fromJson(data);
  }

  @override
  Future<CustomerOrderDetailDto> getOrderDetail({
    required String bearerToken,
    required String orderId,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/customer/orders/$orderId',
        bearerToken: bearerToken,
        deduplicate: true,
      ),
    );
    return CustomerOrderDetailDto.fromJson(data);
  }

  @override
  Future<CustomerOrderDetailDto> cancelOrder({
    required String bearerToken,
    required String orderId,
  }) async {
    final data = _requireMap(
      await _client.postJson(
        '/customer/orders/$orderId/cancel',
        bearerToken: bearerToken,
      ),
    );
    return CustomerOrderDetailDto.fromJson(data);
  }

  @override
  Future<OwnerApplicationStateDto> getOwnerApplicationState({
    required String bearerToken,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/customer/owner-application',
        bearerToken: bearerToken,
        deduplicate: true,
      ),
    );
    return OwnerApplicationStateDto.fromJson(data);
  }

  @override
  Future<OwnerApplicationStateDto> submitOwnerApplication({
    required String bearerToken,
    required String plannedStallName,
    required String plannedLocation,
    required String reason,
  }) async {
    final data = _requireMap(
      await _client.postJson(
        '/customer/owner-application',
        bearerToken: bearerToken,
        body: <String, Object?>{
          'planned_stall_name': plannedStallName.trim(),
          'planned_location': plannedLocation.trim(),
          'reason': reason.trim(),
        },
      ),
    );
    return OwnerApplicationStateDto.fromJson(data);
  }

  Map<String, Object?> _requireMap(Object? data) {
    if (data is Map) return Map<String, Object?>.from(data);
    throw KcApiException.invalidResponse();
  }
}

final customerRepositoryProvider = Provider<CustomerRepository>(
  (ref) => HttpCustomerRepository(ref.watch(kcHttpClientProvider)),
);

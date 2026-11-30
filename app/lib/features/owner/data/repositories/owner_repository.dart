import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/owner/data/models/owner_models.dart';

/// Kontrak repository modul Owner sesuai endpoint aktual `/v1/owner/*`.
abstract interface class OwnerRepository {
  Future<OwnerDashboardDto> getDashboard({required String bearerToken});
  Future<OwnerStallOverviewDto> getStall({required String bearerToken});
  Future<OwnerStallOverviewDto> createStall({
    required String bearerToken,
    required String name,
    required String campus,
    required String block,
    String description = '',
    int waitMinutes = 0,
  });
  Future<OwnerStallOverviewDto> updateStall({
    required String bearerToken,
    required String name,
    required String campus,
    required String block,
    String description = '',
    int waitMinutes = 0,
  });
  Future<OwnerStallOverviewDto> setSchedule({
    required String bearerToken,
    required List<StallScheduleDto> schedules,
  });
  Future<OwnerStallOverviewDto> publishStall({required String bearerToken});
  Future<OwnerStallOverviewDto> setStallOpen({
    required String bearerToken,
    required bool isOpen,
  });
  Future<Uint8List?> getStallPhoto({required String bearerToken});
  Future<Uint8List> uploadStallPhoto({
    required String bearerToken,
    required Uint8List bytes,
    required String contentType,
  });

  Future<List<OwnerCategoryDto>> listCategories({required String bearerToken});
  Future<OwnerCategoryDto> createCategory({
    required String bearerToken,
    required String name,
  });
  Future<OwnerCategoryDto> renameCategory({
    required String bearerToken,
    required String categoryId,
    required String name,
  });
  Future<void> deleteCategory({
    required String bearerToken,
    required String categoryId,
  });

  Future<List<OwnerMenuDto>> listMenus({
    required String bearerToken,
    bool? archived,
    String query = '',
  });
  Future<OwnerMenuDto> createMenu({
    required String bearerToken,
    required String name,
    required String categoryId,
    required int price,
    bool isAvailable = true,
    String description = '',
  });
  Future<OwnerMenuDto> updateMenu({
    required String bearerToken,
    required String menuId,
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    String description = '',
  });
  Future<OwnerMenuDto> setMenuAvailability({
    required String bearerToken,
    required String menuId,
    required bool isAvailable,
  });
  Future<OwnerMenuDto> archiveMenu({
    required String bearerToken,
    required String menuId,
  });
  Future<OwnerMenuDto> restoreMenu({
    required String bearerToken,
    required String menuId,
  });
  Future<Uint8List?> getMenuPhoto({
    required String bearerToken,
    required String menuId,
  });
  Future<Uint8List> uploadMenuPhoto({
    required String bearerToken,
    required String menuId,
    required Uint8List bytes,
    required String contentType,
  });

  Future<OwnerOrderListDto> listOrders({
    required String bearerToken,
    required String scope,
    String? status,
    String query = '',
    int limit = 30,
    int offset = 0,
  });
  Future<OwnerOrderDetailDto> lookupOrder({
    required String bearerToken,
    required String code,
  });
  Future<OwnerOrderDetailDto> getOrder({
    required String bearerToken,
    required String orderId,
  });
  Future<OwnerOrderDetailDto> acceptOrder({
    required String bearerToken,
    required String orderId,
  });
  Future<OwnerOrderDetailDto> rejectOrder({
    required String bearerToken,
    required String orderId,
    required String reason,
  });
  Future<OwnerOrderDetailDto> markOrderReady({
    required String bearerToken,
    required String orderId,
  });
  Future<OwnerOrderDetailDto> failFulfillment({
    required String bearerToken,
    required String orderId,
    required String reason,
  });
  Future<OwnerOrderDetailDto> completeOrder({
    required String bearerToken,
    required String orderId,
  });
  Future<OwnerOrderDetailDto> markNotPickedUp({
    required String bearerToken,
    required String orderId,
  });
  Future<OwnerOrderDetailDto> failPickup({
    required String bearerToken,
    required String orderId,
    required String reason,
  });
}

class HttpOwnerRepository implements OwnerRepository {
  const HttpOwnerRepository(this._client);

  final KcHttpClient _client;

  @override
  Future<OwnerDashboardDto> getDashboard({required String bearerToken}) async {
    return OwnerDashboardDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/owner/dashboard',
          bearerToken: bearerToken,
          deduplicate: true,
        ),
      ),
    );
  }

  @override
  Future<OwnerStallOverviewDto> getStall({required String bearerToken}) async {
    return OwnerStallOverviewDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/owner/stall',
          bearerToken: bearerToken,
          deduplicate: true,
        ),
      ),
    );
  }

  @override
  Future<OwnerStallOverviewDto> createStall({
    required String bearerToken,
    required String name,
    required String campus,
    required String block,
    String description = '',
    int waitMinutes = 0,
  }) async {
    return OwnerStallOverviewDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/stall',
          bearerToken: bearerToken,
          body: <String, Object?>{
            'name': name.trim(),
            'campus': campus.trim(),
            'block': block.trim(),
            'description': description.trim(),
            'wait_minutes': waitMinutes,
          },
        ),
      ),
    );
  }

  @override
  Future<OwnerStallOverviewDto> updateStall({
    required String bearerToken,
    required String name,
    required String campus,
    required String block,
    String description = '',
    int waitMinutes = 0,
  }) async {
    return OwnerStallOverviewDto.fromJson(
      _requireMap(
        await _client.putJson(
          '/owner/stall',
          bearerToken: bearerToken,
          body: <String, Object?>{
            'name': name.trim(),
            'campus': campus.trim(),
            'block': block.trim(),
            'description': description.trim(),
            'wait_minutes': waitMinutes,
          },
        ),
      ),
    );
  }

  @override
  Future<OwnerStallOverviewDto> setSchedule({
    required String bearerToken,
    required List<StallScheduleDto> schedules,
  }) async {
    return OwnerStallOverviewDto.fromJson(
      _requireMap(
        await _client.putJson(
          '/owner/stall/schedule',
          bearerToken: bearerToken,
          body: <String, Object?>{
            'schedules': [
              for (final s in schedules)
                <String, Object?>{
                  'day_of_week': s.dayOfWeek,
                  'is_open_day': s.isOpenDay,
                  'open_time': s.isOpenDay ? s.openTime : null,
                  'close_time': s.isOpenDay ? s.closeTime : null,
                },
            ],
          },
        ),
      ),
    );
  }

  @override
  Future<OwnerStallOverviewDto> publishStall({
    required String bearerToken,
  }) async {
    return OwnerStallOverviewDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/stall/publish',
          bearerToken: bearerToken,
        ),
      ),
    );
  }

  @override
  Future<OwnerStallOverviewDto> setStallOpen({
    required String bearerToken,
    required bool isOpen,
  }) async {
    return OwnerStallOverviewDto.fromJson(
      _requireMap(
        await _client.putJson(
          '/owner/stall/open-status',
          bearerToken: bearerToken,
          body: <String, Object?>{'is_open': isOpen},
        ),
      ),
    );
  }

  @override
  Future<Uint8List?> getStallPhoto({required String bearerToken}) =>
      _client.getBytes('/owner/stall/photo', bearerToken: bearerToken);

  @override
  Future<Uint8List> uploadStallPhoto({
    required String bearerToken,
    required Uint8List bytes,
    required String contentType,
  }) {
    return _client.putBytes(
      '/owner/stall/photo',
      bytes: bytes,
      contentType: contentType,
      bearerToken: bearerToken,
    );
  }

  @override
  Future<List<OwnerCategoryDto>> listCategories({
    required String bearerToken,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/owner/categories',
        bearerToken: bearerToken,
        deduplicate: true,
      ),
    );
    final raw = (data['items'] is List)
        ? (data['items']! as List).whereType<Map<dynamic, dynamic>>()
        : const <Map<dynamic, dynamic>>[];
    return raw
        .map((e) => OwnerCategoryDto.fromJson(Map<String, Object?>.from(e)))
        .toList();
  }

  @override
  Future<OwnerCategoryDto> createCategory({
    required String bearerToken,
    required String name,
  }) async {
    return OwnerCategoryDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/categories',
          bearerToken: bearerToken,
          body: <String, Object?>{'name': name.trim()},
        ),
      ),
    );
  }

  @override
  Future<OwnerCategoryDto> renameCategory({
    required String bearerToken,
    required String categoryId,
    required String name,
  }) async {
    return OwnerCategoryDto.fromJson(
      _requireMap(
        await _client.putJson(
          '/owner/categories/$categoryId',
          bearerToken: bearerToken,
          body: <String, Object?>{'name': name.trim()},
        ),
      ),
    );
  }

  @override
  Future<void> deleteCategory({
    required String bearerToken,
    required String categoryId,
  }) async {
    await _client.deleteJson(
      '/owner/categories/$categoryId',
      bearerToken: bearerToken,
    );
  }

  @override
  Future<List<OwnerMenuDto>> listMenus({
    required String bearerToken,
    bool? archived,
    String query = '',
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/owner/menus',
        bearerToken: bearerToken,
        deduplicate: true,
        queryParameters: <String, String>{
          if (archived != null) 'archived': archived ? 'true' : 'false',
          if (query.trim().isNotEmpty) 'q': query.trim(),
        },
      ),
    );
    final raw = (data['items'] is List)
        ? (data['items']! as List).whereType<Map<dynamic, dynamic>>()
        : const <Map<dynamic, dynamic>>[];
    return raw
        .map((e) => OwnerMenuDto.fromJson(Map<String, Object?>.from(e)))
        .toList();
  }

  @override
  Future<OwnerMenuDto> createMenu({
    required String bearerToken,
    required String name,
    required String categoryId,
    required int price,
    bool isAvailable = true,
    String description = '',
  }) async {
    return OwnerMenuDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/menus',
          bearerToken: bearerToken,
          body: <String, Object?>{
            'name': name.trim(),
            'category_id': categoryId,
            'price': price,
            'is_available': isAvailable,
            'description': description.trim(),
          },
        ),
      ),
    );
  }

  @override
  Future<OwnerMenuDto> updateMenu({
    required String bearerToken,
    required String menuId,
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    String description = '',
  }) async {
    return OwnerMenuDto.fromJson(
      _requireMap(
        await _client.putJson(
          '/owner/menus/$menuId',
          bearerToken: bearerToken,
          body: <String, Object?>{
            'name': name.trim(),
            'category_id': categoryId,
            'price': price,
            'is_available': isAvailable,
            'description': description.trim(),
          },
        ),
      ),
    );
  }

  @override
  Future<OwnerMenuDto> setMenuAvailability({
    required String bearerToken,
    required String menuId,
    required bool isAvailable,
  }) async {
    return OwnerMenuDto.fromJson(
      _requireMap(
        await _client.putJson(
          '/owner/menus/$menuId/availability',
          bearerToken: bearerToken,
          body: <String, Object?>{'is_available': isAvailable},
        ),
      ),
    );
  }

  @override
  Future<OwnerMenuDto> archiveMenu({
    required String bearerToken,
    required String menuId,
  }) async {
    return OwnerMenuDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/menus/$menuId/archive',
          bearerToken: bearerToken,
        ),
      ),
    );
  }

  @override
  Future<OwnerMenuDto> restoreMenu({
    required String bearerToken,
    required String menuId,
  }) async {
    return OwnerMenuDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/menus/$menuId/restore',
          bearerToken: bearerToken,
        ),
      ),
    );
  }

  @override
  Future<Uint8List?> getMenuPhoto({
    required String bearerToken,
    required String menuId,
  }) =>
      _client.getBytes('/owner/menus/$menuId/photo', bearerToken: bearerToken);

  @override
  Future<Uint8List> uploadMenuPhoto({
    required String bearerToken,
    required String menuId,
    required Uint8List bytes,
    required String contentType,
  }) {
    return _client.putBytes(
      '/owner/menus/$menuId/photo',
      bytes: bytes,
      contentType: contentType,
      bearerToken: bearerToken,
    );
  }

  @override
  Future<OwnerOrderListDto> listOrders({
    required String bearerToken,
    required String scope,
    String? status,
    String query = '',
    int limit = 30,
    int offset = 0,
  }) async {
    return OwnerOrderListDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/owner/orders',
          bearerToken: bearerToken,
          deduplicate: true,
          queryParameters: <String, String>{
            'scope': scope,
            if (status != null && status.isNotEmpty) 'status': status,
            if (query.trim().isNotEmpty) 'q': query.trim(),
            'limit': '$limit',
            'offset': '$offset',
          },
        ),
      ),
    );
  }

  @override
  Future<OwnerOrderDetailDto> lookupOrder({
    required String bearerToken,
    required String code,
  }) async {
    return OwnerOrderDetailDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/owner/orders/lookup',
          bearerToken: bearerToken,
          queryParameters: <String, String>{'code': code.trim()},
        ),
      ),
    );
  }

  @override
  Future<OwnerOrderDetailDto> getOrder({
    required String bearerToken,
    required String orderId,
  }) async {
    return OwnerOrderDetailDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/owner/orders/$orderId',
          bearerToken: bearerToken,
          deduplicate: true,
        ),
      ),
    );
  }

  @override
  Future<OwnerOrderDetailDto> acceptOrder({
    required String bearerToken,
    required String orderId,
  }) async {
    return OwnerOrderDetailDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/orders/$orderId/accept',
          bearerToken: bearerToken,
        ),
      ),
    );
  }

  @override
  Future<OwnerOrderDetailDto> rejectOrder({
    required String bearerToken,
    required String orderId,
    required String reason,
  }) async {
    return OwnerOrderDetailDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/orders/$orderId/reject',
          bearerToken: bearerToken,
          body: <String, Object?>{'reason': reason.trim()},
        ),
      ),
    );
  }

  @override
  Future<OwnerOrderDetailDto> markOrderReady({
    required String bearerToken,
    required String orderId,
  }) async {
    return OwnerOrderDetailDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/orders/$orderId/ready',
          bearerToken: bearerToken,
        ),
      ),
    );
  }

  @override
  Future<OwnerOrderDetailDto> failFulfillment({
    required String bearerToken,
    required String orderId,
    required String reason,
  }) async {
    return OwnerOrderDetailDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/orders/$orderId/fail-fulfillment',
          bearerToken: bearerToken,
          body: <String, Object?>{'reason': reason.trim()},
        ),
      ),
    );
  }

  @override
  Future<OwnerOrderDetailDto> completeOrder({
    required String bearerToken,
    required String orderId,
  }) async {
    return OwnerOrderDetailDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/orders/$orderId/complete',
          bearerToken: bearerToken,
          body: const <String, Object?>{
            'cash_received': true,
            'food_handed_over': true,
          },
        ),
      ),
    );
  }

  @override
  Future<OwnerOrderDetailDto> markNotPickedUp({
    required String bearerToken,
    required String orderId,
  }) async {
    return OwnerOrderDetailDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/orders/$orderId/not-picked-up',
          bearerToken: bearerToken,
        ),
      ),
    );
  }

  @override
  Future<OwnerOrderDetailDto> failPickup({
    required String bearerToken,
    required String orderId,
    required String reason,
  }) async {
    return OwnerOrderDetailDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/owner/orders/$orderId/fail-pickup',
          bearerToken: bearerToken,
          body: <String, Object?>{'reason': reason.trim()},
        ),
      ),
    );
  }

  Map<String, Object?> _requireMap(Object? data) {
    if (data is Map) return Map<String, Object?>.from(data);
    throw KcApiException.invalidResponse();
  }
}

final ownerRepositoryProvider = Provider<OwnerRepository>(
  (ref) => HttpOwnerRepository(ref.watch(kcHttpClientProvider)),
);

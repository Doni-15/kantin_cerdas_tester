import 'dart:typed_data';

import 'package:kantin_cerdas_backend/src/core/errors/owner_errors.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/application/owner_media_service.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/domain/owner_store.dart';

class OwnerService {
  OwnerService({
    required this.store,
    required this.mediaStore,
    OwnerMediaService? media,
  }) : media = media ?? OwnerMediaService(store: store, mediaStore: mediaStore);

  final OwnerStore store;
  final OwnerMediaStore mediaStore;
  final OwnerMediaService media;

  Future<Map<String, Object?>> getStall(String ownerId) =>
      store.getStall(ownerId);

  Future<Map<String, Object?>> createStall(
    String ownerId, {
    required String name,
    required String campus,
    required String block,
    required String description,
    required int waitMinutes,
  }) => store.createStall(
    ownerId,
    name: name,
    campus: campus,
    block: block,
    description: description,
    waitMinutes: waitMinutes,
  );

  Future<Map<String, Object?>> updateStall(
    String ownerId, {
    required String name,
    required String campus,
    required String block,
    required String description,
    required int waitMinutes,
  }) => store.updateStall(
    ownerId,
    name: name,
    campus: campus,
    block: block,
    description: description,
    waitMinutes: waitMinutes,
  );

  Future<Uint8List?> readStallPhoto(String ownerId) =>
      media.readStallPhoto(ownerId);

  Future<Uint8List> uploadStallPhoto(
    String ownerId, {
    required Uint8List bytes,
    required String mediaType,
  }) => media.uploadStallPhoto(ownerId, bytes: bytes, mediaType: mediaType);

  Future<Map<String, Object?>> removeStallPhoto(String ownerId) =>
      media.removeStallPhoto(ownerId);

  Future<Map<String, Object?>> setSchedule(
    String ownerId,
    List<OwnerScheduleInput> schedules,
  ) => store.setStallSchedule(ownerId, schedules);

  Future<Map<String, Object?>> publishStall(String ownerId) =>
      store.publishStall(ownerId);

  Future<Map<String, Object?>> setStallOpen(
    String ownerId, {
    required bool isOpen,
  }) => store.setStallOpen(ownerId, isOpen: isOpen);

  Future<List<Map<String, Object?>>> listCategories(String ownerId) =>
      store.listCategories(ownerId);

  Future<Map<String, Object?>> createCategory(
    String ownerId, {
    required String name,
  }) => store.createCategory(ownerId, name: name);

  Future<Map<String, Object?>> renameCategory(
    String ownerId, {
    required String categoryId,
    required String name,
  }) => store.renameCategory(ownerId, categoryId: categoryId, name: name);

  Future<void> deleteCategory(String ownerId, {required String categoryId}) =>
      store.deleteCategory(ownerId, categoryId: categoryId);

  Future<List<Map<String, Object?>>> listMenus(
    String ownerId, {
    bool? archived,
    required String query,
  }) => store.listMenus(ownerId, archived: archived, query: query);

  Future<Map<String, Object?>> createMenu(
    String ownerId, {
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    required String description,
  }) => store.createMenu(
    ownerId,
    name: name,
    categoryId: categoryId,
    price: price,
    isAvailable: isAvailable,
    description: description,
  );

  Future<Map<String, Object?>> updateMenu(
    String ownerId, {
    required String menuId,
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    required String description,
  }) => store.updateMenu(
    ownerId,
    menuId: menuId,
    name: name,
    categoryId: categoryId,
    price: price,
    isAvailable: isAvailable,
    description: description,
  );

  Future<Map<String, Object?>> setMenuAvailability(
    String ownerId, {
    required String menuId,
    required bool isAvailable,
  }) => store.setMenuAvailability(
    ownerId,
    menuId: menuId,
    isAvailable: isAvailable,
  );

  Future<Map<String, Object?>> archiveMenu(
    String ownerId, {
    required String menuId,
  }) => store.archiveMenu(ownerId, menuId: menuId);

  Future<Map<String, Object?>> restoreMenu(
    String ownerId, {
    required String menuId,
  }) => store.restoreMenu(ownerId, menuId: menuId);

  Future<Uint8List?> readMenuPhoto(String ownerId, {required String menuId}) =>
      media.readMenuPhoto(ownerId, menuId: menuId);

  Future<Uint8List> uploadMenuPhoto(
    String ownerId, {
    required String menuId,
    required Uint8List bytes,
    required String mediaType,
  }) => media.uploadMenuPhoto(
    ownerId,
    menuId: menuId,
    bytes: bytes,
    mediaType: mediaType,
  );

  Future<Map<String, Object?>> removeMenuPhoto(
    String ownerId, {
    required String menuId,
  }) => media.removeMenuPhoto(ownerId, menuId: menuId);

  Future<Map<String, Object?>> getDashboard(String ownerId) =>
      store.getDashboard(ownerId);

  Future<Map<String, Object?>> listOrders(
    String ownerId, {
    required String scope,
    String? status,
    required String query,
    required int limit,
    required int offset,
  }) => store.listOrders(
    ownerId,
    scope: scope,
    status: status,
    query: query,
    limit: limit,
    offset: offset,
  );

  Future<Map<String, Object?>> lookupOrder(
    String ownerId, {
    required String orderNumber,
  }) async {
    final order = await store.lookupOrder(ownerId, orderNumber: orderNumber);
    if (order == null) {
      throw const OwnerFailure(OwnerFailureCode.orderNotFound);
    }
    return order;
  }

  Future<Map<String, Object?>> getOrder(
    String ownerId, {
    required String orderId,
  }) async {
    final order = await store.getOrder(ownerId, orderId: orderId);
    if (order == null) {
      throw const OwnerFailure(OwnerFailureCode.orderNotFound);
    }
    return order;
  }

  Future<Map<String, Object?>> transitionOrder(
    String ownerId, {
    required String orderId,
    required String action,
    String? reason,
    bool cashReceived = false,
    bool foodHandedOver = false,
  }) => store.transitionOrder(
    ownerId,
    orderId: orderId,
    action: action,
    reason: reason,
    cashReceived: cashReceived,
    foodHandedOver: foodHandedOver,
  );
}

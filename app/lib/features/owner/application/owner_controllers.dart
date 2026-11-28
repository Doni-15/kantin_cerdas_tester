import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';

String? _readBearer(Ref ref) =>
    ref.read(authControllerProvider).session?.accessToken;

bool _isEpochActive(Ref ref, int capturedEpoch) =>
    ref.mounted && ref.read(kcSessionEpochProvider).isValid(capturedEpoch);

class OwnerDashboardController extends Notifier<OwnerDashboardState> {
  DateTime? _lastLoadedAt;

  @override
  OwnerDashboardState build() {
    _lastLoadedAt = null;
    return const OwnerDashboardState();
  }

  OwnerRepository get _repo => ref.read(ownerRepositoryProvider);

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 30),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        state.dashboard != null &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadDashboard(bearerToken: bearerToken);
  }

  Future<void> loadDashboard({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final data = await _repo.getDashboard(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(dashboard: data, isLoading: false);
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat dashboard kantin. Coba lagi.',
      );
    }
  }

  Future<bool> saveStall({
    required String name,
    required String campus,
    required String block,
    String description = '',
    int waitMinutes = 0,
    bool isNew = false,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final overview = isNew
          ? await _repo.createStall(
              bearerToken: token,
              name: name,
              campus: campus,
              block: block,
              description: description,
              waitMinutes: waitMinutes,
            )
          : await _repo.updateStall(
              bearerToken: token,
              name: name,
              campus: campus,
              block: block,
              description: description,
              waitMinutes: waitMinutes,
            );
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      _applyOverview(overview);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }

  Future<bool> saveSchedule(
    List<StallScheduleDto> schedules, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final overview = await _repo.setSchedule(
        bearerToken: token,
        schedules: schedules,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      _applyOverview(overview);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }

  Future<bool> publishStall({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final overview = await _repo.publishStall(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      _applyOverview(overview);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }

  Future<bool> setStallOpen(bool isOpen, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final overview = await _repo.setStallOpen(
        bearerToken: token,
        isOpen: isOpen,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      _applyOverview(overview);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }

  void _applyOverview(OwnerStallOverviewDto overview) {
    final prev = state.dashboard;
    _lastLoadedAt = DateTime.now();
    state = state.copyWith(
      isMutating: false,
      dashboard: OwnerDashboardDto(
        stall: overview.stall,
        schedules: overview.schedules,
        publishEligibility: overview.publishEligibility,
        activeCounts: prev?.activeCounts ?? const OwnerActiveOrderCountsDto(),
        attentionOrders: prev?.attentionOrders ?? const [],
      ),
    );
  }
}

class OwnerCategoriesController extends Notifier<OwnerCategoriesState> {
  DateTime? _lastLoadedAt;

  @override
  OwnerCategoriesState build() {
    _lastLoadedAt = null;
    return const OwnerCategoriesState();
  }

  OwnerRepository get _repo => ref.read(ownerRepositoryProvider);

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 60),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadCategories(bearerToken: bearerToken);
  }

  Future<void> loadCategories({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final items = await _repo.listCategories(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(items: items, isLoading: false);
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  Future<bool> createCategory(String name, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.createCategory(bearerToken: token, name: name);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      final items = await _repo.listCategories(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(items: items, isMutating: false);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }

  Future<bool> renameCategory(
    String categoryId,
    String name, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.renameCategory(
        bearerToken: token,
        categoryId: categoryId,
        name: name,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      final items = await _repo.listCategories(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(items: items, isMutating: false);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }

  Future<bool> deleteCategory(String categoryId, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.deleteCategory(bearerToken: token, categoryId: categoryId);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      final items = await _repo.listCategories(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(items: items, isMutating: false);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }
}

class OwnerMenusController extends Notifier<OwnerMenusState> {
  DateTime? _lastLoadedAt;
  String? _lastQuery;

  @override
  OwnerMenusState build() {
    _lastLoadedAt = null;
    _lastQuery = null;
    return const OwnerMenusState();
  }

  OwnerRepository get _repo => ref.read(ownerRepositoryProvider);

  Future<void> ensureLoaded({
    String query = '',
    Duration staleAfter = const Duration(seconds: 60),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        _lastQuery == query &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadMenus(query: query, bearerToken: bearerToken);
  }

  Future<void> loadMenus({String query = '', String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final results = await Future.wait([
        _repo.listMenus(bearerToken: token, archived: false, query: query),
        _repo.listMenus(bearerToken: token, archived: true, query: query),
      ]);
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      _lastQuery = query;
      state = state.copyWith(
        activeMenus: results[0],
        archivedMenus: results[1],
        isLoading: false,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  Future<bool> saveMenu({
    String? menuId,
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    String description = '',
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      if (menuId == null) {
        await _repo.createMenu(
          bearerToken: token,
          name: name,
          categoryId: categoryId,
          price: price,
          isAvailable: isAvailable,
          description: description,
        );
      } else {
        await _repo.updateMenu(
          bearerToken: token,
          menuId: menuId,
          name: name,
          categoryId: categoryId,
          price: price,
          isAvailable: isAvailable,
          description: description,
        );
      }
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      await loadMenus(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(isMutating: false);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }

  Future<bool> toggleAvailability(
    String menuId,
    bool isAvailable, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.setMenuAvailability(
        bearerToken: token,
        menuId: menuId,
        isAvailable: isAvailable,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      await loadMenus(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(isMutating: false);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }

  Future<bool> archiveMenu(String menuId, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.archiveMenu(bearerToken: token, menuId: menuId);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      await loadMenus(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(isMutating: false);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }

  Future<bool> restoreMenu(String menuId, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.restoreMenu(bearerToken: token, menuId: menuId);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      await loadMenus(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(isMutating: false);
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }
}

class OwnerOrdersController extends Notifier<OwnerOrdersState> {
  DateTime? _lastLoadedAt;

  @override
  OwnerOrdersState build() {
    _lastLoadedAt = null;
    return const OwnerOrdersState();
  }

  OwnerRepository get _repo => ref.read(ownerRepositoryProvider);

  void setStatusFilter(KcOrderStatus? filter) {
    state = state.copyWith(statusFilter: filter);
  }

  void clearLookup() {
    state = state.copyWith(lookupResult: null, lookupError: null);
  }

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 20),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        state.hasLoaded &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadOrders(bearerToken: bearerToken);
  }

  Future<void> loadOrders({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(
      isLoadingActive: true,
      isLoadingHistory: true,
      errorMessage: null,
    );
    try {
      final results = await Future.wait([
        _repo.listOrders(bearerToken: token, scope: 'active'),
        _repo.listOrders(bearerToken: token, scope: 'history'),
      ]);
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(
        activeOrders: results[0].items,
        historyOrders: results[1].items,
        isLoadingActive: false,
        isLoadingHistory: false,
        hasLoaded: true,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingActive: false,
        isLoadingHistory: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingActive: false,
        isLoadingHistory: false,
        errorMessage: 'Gagal memuat pesanan kantin. Coba lagi.',
      );
    }
  }

  /// Lookup nomor pesanan / hasil pindai Code 128 HANYA untuk mengidentifikasi
  /// pesanan milik kantin sendiri — TIDAK PERNAH mengubah status atau menyelesaikan pesanan.
  Future<OwnerOrderDetailDto?> lookupByCode(
    String code, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return null;
    final trimmed = code.trim();
    if (trimmed.isEmpty) return null;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    state = state.copyWith(
      isLookingUp: true,
      lookupResult: null,
      lookupError: null,
    );
    try {
      final detail = await _repo.lookupOrder(bearerToken: token, code: trimmed);
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(isLookingUp: false, lookupResult: detail);
      return detail;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isLookingUp: false,
        lookupError: error.safeUserMessage,
      );
      return null;
    }
  }

  Future<OwnerOrderDetailDto?> runTransition(
    Future<OwnerOrderDetailDto> Function(String token) action, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return null;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isTransitioning: true, errorMessage: null);
    try {
      final updated = await action(token);
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(isTransitioning: false);
      return updated;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isTransitioning: false,
        errorMessage: error.safeUserMessage,
      );
      return null;
    }
  }

  Future<OwnerOrderDetailDto?> accept(String orderId, {String? bearerToken}) =>
      runTransition(
        (t) => _repo.acceptOrder(bearerToken: t, orderId: orderId),
        bearerToken: bearerToken,
      );

  Future<OwnerOrderDetailDto?> reject(
    String orderId,
    String reason, {
    String? bearerToken,
  }) => runTransition(
    (t) => _repo.rejectOrder(bearerToken: t, orderId: orderId, reason: reason),
    bearerToken: bearerToken,
  );

  Future<OwnerOrderDetailDto?> markReady(
    String orderId, {
    String? bearerToken,
  }) => runTransition(
    (t) => _repo.markOrderReady(bearerToken: t, orderId: orderId),
    bearerToken: bearerToken,
  );

  Future<OwnerOrderDetailDto?> failFulfillment(
    String orderId,
    String reason, {
    String? bearerToken,
  }) => runTransition(
    (t) =>
        _repo.failFulfillment(bearerToken: t, orderId: orderId, reason: reason),
    bearerToken: bearerToken,
  );

  Future<OwnerOrderDetailDto?> complete(
    String orderId, {
    String? bearerToken,
  }) => runTransition(
    (t) => _repo.completeOrder(bearerToken: t, orderId: orderId),
    bearerToken: bearerToken,
  );

  Future<OwnerOrderDetailDto?> markNotPickedUp(
    String orderId, {
    String? bearerToken,
  }) => runTransition(
    (t) => _repo.markNotPickedUp(bearerToken: t, orderId: orderId),
    bearerToken: bearerToken,
  );

  Future<OwnerOrderDetailDto?> failPickup(
    String orderId,
    String reason, {
    String? bearerToken,
  }) => runTransition(
    (t) => _repo.failPickup(bearerToken: t, orderId: orderId, reason: reason),
    bearerToken: bearerToken,
  );
}

final ownerDashboardControllerProvider =
    NotifierProvider<OwnerDashboardController, OwnerDashboardState>(
      OwnerDashboardController.new,
    );

final ownerCategoriesControllerProvider =
    NotifierProvider<OwnerCategoriesController, OwnerCategoriesState>(
      OwnerCategoriesController.new,
    );

final ownerMenusControllerProvider =
    NotifierProvider<OwnerMenusController, OwnerMenusState>(
      OwnerMenusController.new,
    );

final ownerOrdersControllerProvider =
    NotifierProvider<OwnerOrdersController, OwnerOrdersState>(
      OwnerOrdersController.new,
    );

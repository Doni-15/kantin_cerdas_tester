import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';

class OwnerOrdersController extends Notifier<OwnerOrdersState> {
  DateTime? _lastLoadedAt;
  int _ordersSeq = 0;
  int _lookupSeq = 0;

  @override
  OwnerOrdersState build() {
    _lastLoadedAt = null;
    _ordersSeq = 0;
    _lookupSeq = 0;
    return const OwnerOrdersState();
  }

  OwnerRepository get _repo => ref.read(ownerRepositoryProvider);

  void setStatusFilter(KcOrderStatus? filter) {
    state = state.copyWith(statusFilter: filter);
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: null);
    }
  }

  void clearLookup() {
    _lookupSeq++;
    state = state.copyWith(
      isLookingUp: false,
      lookupResult: null,
      lookupError: null,
    );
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
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    final seq = ++_ordersSeq;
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
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _ordersSeq) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(
        activeOrders: results[0].items,
        historyOrders: results[1].items,
        isLoadingActive: false,
        isLoadingHistory: false,
        hasLoaded: true,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _ordersSeq) return;
      state = state.copyWith(
        isLoadingActive: false,
        isLoadingHistory: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _ordersSeq) return;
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
    if (epoch.isTerminating || state.isLookingUp) return null;
    final trimmed = code.trim();
    if (trimmed.isEmpty) return null;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    final seq = ++_lookupSeq;
    state = state.copyWith(
      isLookingUp: true,
      lookupResult: null,
      lookupError: null,
    );
    try {
      final detail = await _repo.lookupOrder(bearerToken: token, code: trimmed);
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _lookupSeq) {
        return null;
      }
      state = state.copyWith(isLookingUp: false, lookupResult: detail);
      return detail;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _lookupSeq) {
        return null;
      }
      state = state.copyWith(
        isLookingUp: false,
        lookupError: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _lookupSeq) {
        return null;
      }
      state = state.copyWith(
        isLookingUp: false,
        lookupError: 'Gagal mencari pesanan. Coba lagi.',
      );
      return null;
    }
  }

  Future<OwnerOrderDetailDto?> runTransition(
    Future<OwnerOrderDetailDto> Function(String token) action, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isTransitioning) return null;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isTransitioning: true, errorMessage: null);
    try {
      final updated = await action(token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(isTransitioning: false);
      return updated;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isTransitioning: false,
        errorMessage: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isTransitioning: false,
        errorMessage: 'Gagal memperbarui status pesanan. Coba lagi.',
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

final ownerOrdersControllerProvider =
    NotifierProvider<OwnerOrdersController, OwnerOrdersState>(
      OwnerOrdersController.new,
    );

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';

class CustomerOrdersController extends Notifier<CustomerOrdersState> {
  DateTime? _activeLoadedAt;
  DateTime? _historyLoadedAt;

  @override
  CustomerOrdersState build() {
    _activeLoadedAt = null;
    _historyLoadedAt = null;
    return const CustomerOrdersState();
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  Future<void> ensureActiveLoaded({
    Duration staleAfter = const Duration(seconds: 20),
    String? bearerToken,
  }) async {
    final loadedAt = _activeLoadedAt;
    if (loadedAt != null &&
        state.hasLoadedActive &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadActive(bearerToken: bearerToken);
  }

  Future<void> ensureHistoryLoaded({
    Duration staleAfter = const Duration(seconds: 20),
    String? bearerToken,
  }) async {
    final loadedAt = _historyLoadedAt;
    if (loadedAt != null &&
        state.hasLoadedHistory &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadHistory(bearerToken: bearerToken);
  }

  Future<void> loadActive({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoadingActive: true, errorMessage: null);
    try {
      final res = await _repo.listOrders(bearerToken: token, scope: 'active');
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      _activeLoadedAt = DateTime.now();
      state = state.copyWith(
        activeOrders: res.items,
        isLoadingActive: false,
        hasLoadedActive: true,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingActive: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingActive: false,
        errorMessage: 'Gagal memuat pesanan aktif. Coba lagi.',
      );
    }
  }

  Future<void> loadHistory({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoadingHistory: true, errorMessage: null);
    try {
      final res = await _repo.listOrders(bearerToken: token, scope: 'history');
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      _historyLoadedAt = DateTime.now();
      state = state.copyWith(
        historyOrders: res.items,
        isLoadingHistory: false,
        hasLoadedHistory: true,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingHistory: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingHistory: false,
        errorMessage: 'Gagal memuat riwayat pesanan. Coba lagi.',
      );
    }
  }

  Future<CustomerOrderDetailDto?> cancelOrder(
    String orderId, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.cancellingOrderIds.contains(orderId)) {
      return null;
    }
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;
    final capturedEpoch = epoch.current;
    state = state.copyWith(
      cancellingOrderIds: {...state.cancellingOrderIds, orderId},
      errorMessage: null,
    );
    try {
      final updated = await _repo.cancelOrder(
        bearerToken: token,
        orderId: orderId,
      );
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      await Future.wait([
        loadActive(bearerToken: token),
        loadHistory(bearerToken: token),
      ]);
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      final nextCancelling = {...state.cancellingOrderIds}..remove(orderId);
      state = state.copyWith(cancellingOrderIds: nextCancelling);
      return updated;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      final nextCancelling = {...state.cancellingOrderIds}..remove(orderId);
      state = state.copyWith(
        cancellingOrderIds: nextCancelling,
        errorMessage: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      final nextCancelling = {...state.cancellingOrderIds}..remove(orderId);
      state = state.copyWith(
        cancellingOrderIds: nextCancelling,
        errorMessage: 'Gagal membatalkan pesanan. Coba lagi.',
      );
      return null;
    }
  }
}

final customerOrdersControllerProvider =
    NotifierProvider<CustomerOrdersController, CustomerOrdersState>(
      CustomerOrdersController.new,
    );

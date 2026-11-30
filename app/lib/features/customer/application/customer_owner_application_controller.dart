import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';

class CustomerOwnerApplicationController
    extends Notifier<CustomerOwnerApplicationState> {
  DateTime? _lastLoadedAt;

  @override
  CustomerOwnerApplicationState build() {
    _lastLoadedAt = null;
    return const CustomerOwnerApplicationState();
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 60),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        state.data != null &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadState(bearerToken: bearerToken);
  }

  Future<void> loadState({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final res = await _repo.getOwnerApplicationState(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(data: res, isLoading: false, errorMessage: null);
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat status pengajuan. Coba lagi.',
      );
    }
  }

  Future<bool> submit({
    required String plannedStallName,
    required String plannedLocation,
    required String reason,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty || state.isSubmitting) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      final app = await _repo.submitOwnerApplication(
        bearerToken: token,
        plannedStallName: plannedStallName,
        plannedLocation: plannedLocation,
        reason: reason,
      );
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isSubmitting: false,
        data: app,
        errorMessage: null,
      );
      return true;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Gagal mengirim pengajuan pemilik kantin. Coba lagi.',
      );
      return false;
    }
  }
}

final customerOwnerApplicationControllerProvider =
    NotifierProvider<
      CustomerOwnerApplicationController,
      CustomerOwnerApplicationState
    >(CustomerOwnerApplicationController.new);

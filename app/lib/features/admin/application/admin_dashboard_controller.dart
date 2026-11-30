import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/data/repositories/admin_repository.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';

class AdminDashboardController extends Notifier<AdminDashboardState> {
  DateTime? _lastLoadedAt;

  @override
  AdminDashboardState build() {
    _lastLoadedAt = null;
    return const AdminDashboardState();
  }

  AdminRepository get _repo => ref.read(adminRepositoryProvider);

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 45),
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
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final summary = await _repo.getDashboard(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(dashboard: summary, isLoading: false);
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      // Jangan pernah menimpa dengan angka 0 palsu saat fetch gagal.
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat ringkasan Admin. Coba lagi.',
      );
    }
  }
}

final adminDashboardControllerProvider =
    NotifierProvider<AdminDashboardController, AdminDashboardState>(
      AdminDashboardController.new,
    );

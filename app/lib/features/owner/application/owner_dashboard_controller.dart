import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';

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
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final data = await _repo.getDashboard(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(dashboard: data, isLoading: false);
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
        errorMessage: 'Gagal memuat dashboard kantin. Coba lagi.',
      );
    }
  }

  Future<OwnerStallOverviewDto?> saveStall({
    required String name,
    required String campus,
    required String block,
    String description = '',
    int waitMinutes = 0,
    bool isNew = false,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return null;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;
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
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      _applyOverview(overview);
      return overview;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        errorMessage: 'Gagal menyimpan profil kantin. Coba lagi.',
      );
      return null;
    }
  }

  Future<bool> saveSchedule(
    List<StallScheduleDto> schedules, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final overview = await _repo.setSchedule(
        bearerToken: token,
        schedules: schedules,
      );
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      _applyOverview(overview);
      return true;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: 'Gagal menyimpan jadwal operasional. Coba lagi.',
      );
      return false;
    }
  }

  Future<bool> publishStall({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final overview = await _repo.publishStall(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      _applyOverview(overview);
      return true;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: 'Gagal memublikasikan kantin. Coba lagi.',
      );
      return false;
    }
  }

  Future<bool> setStallOpen(bool isOpen, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final overview = await _repo.setStallOpen(
        bearerToken: token,
        isOpen: isOpen,
      );
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      _applyOverview(overview);
      return true;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isMutating: false,
        errorMessage: 'Gagal memperbarui status kantin. Coba lagi.',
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

final ownerDashboardControllerProvider =
    NotifierProvider<OwnerDashboardController, OwnerDashboardState>(
      OwnerDashboardController.new,
    );

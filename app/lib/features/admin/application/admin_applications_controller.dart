import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/data/repositories/admin_repository.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';

// PENTING (Anti-Regresi Skenario M2 / CircularDependencyError):
// Seluruh controller Admin HANYA membaca `adminRepositoryProvider` (stateless),
// `kcSessionEpochProvider` (independen), dan `authControllerProvider`
// (untuk bearer token bila tidak dipasok eksplisit).
// Controller mutasi TIDAK PERNAH membaca derived provider yang me-watch dirinya
// sendiri ataupun controller Admin lain.
class AdminApplicationsController extends Notifier<AdminApplicationsState> {
  DateTime? _lastLoadedAt;

  @override
  AdminApplicationsState build() {
    _lastLoadedAt = null;
    return const AdminApplicationsState();
  }

  AdminRepository get _repo => ref.read(adminRepositoryProvider);

  void clearMutationError() {
    state = state.copyWith(mutationErrorMessage: null);
  }

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 45),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        state.hasLoaded &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadApplications(bearerToken: bearerToken);
  }

  Future<void> loadApplications({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(
      isLoadingPending: true,
      isLoadingHistory: true,
      errorMessage: null,
    );
    try {
      final results = await Future.wait([
        _repo.listApplications(bearerToken: token, scope: 'pending'),
        _repo.listApplications(bearerToken: token, scope: 'history'),
      ]);
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(
        pendingItems: results[0],
        historyItems: results[1],
        isLoadingPending: false,
        isLoadingHistory: false,
        hasLoaded: true,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingPending: false,
        isLoadingHistory: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingPending: false,
        isLoadingHistory: false,
        errorMessage: 'Gagal memuat pengajuan pemilik kantin. Coba lagi.',
      );
    }
  }

  /// Satu konfirmasi sah -> tepat satu mutasi logis `disetujui` ke repository.
  Future<AdminApplicationDto?> approveApplication(
    String applicationId, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (state.isMutating || epoch.isTerminating) return null;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, mutationErrorMessage: null);
    try {
      final updated = await _repo.reviewApplication(
        bearerToken: token,
        applicationId: applicationId,
        decision: 'disetujui',
      );
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      _applyReviewedApplication(updated);
      return updated;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        mutationErrorMessage: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        mutationErrorMessage: 'Gagal menyetujui pengajuan. Coba lagi.',
      );
      return null;
    }
  }

  /// Satu konfirmasi sah dengan alasan wajib -> tepat satu mutasi `ditolak`.
  Future<AdminApplicationDto?> rejectApplication(
    String applicationId,
    String reason, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (state.isMutating || epoch.isTerminating) return null;
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      state = state.copyWith(
        mutationErrorMessage: 'Alasan penolakan wajib diisi.',
      );
      return null;
    }
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, mutationErrorMessage: null);
    try {
      final updated = await _repo.reviewApplication(
        bearerToken: token,
        applicationId: applicationId,
        decision: 'ditolak',
        rejectionReason: trimmedReason,
      );
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      _applyReviewedApplication(updated);
      return updated;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        mutationErrorMessage: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        mutationErrorMessage: 'Gagal menolak pengajuan. Coba lagi.',
      );
      return null;
    }
  }

  void _applyReviewedApplication(AdminApplicationDto updated) {
    final nextPending = state.pendingItems
        .where((item) => item.id != updated.id)
        .toList();
    final nextHistory = <AdminApplicationDto>[
      updated,
      ...state.historyItems.where((item) => item.id != updated.id),
    ];
    state = state.copyWith(
      pendingItems: nextPending,
      historyItems: nextHistory,
      isMutating: false,
      mutationErrorMessage: null,
    );
  }
}

final adminApplicationsControllerProvider =
    NotifierProvider<AdminApplicationsController, AdminApplicationsState>(
      AdminApplicationsController.new,
    );

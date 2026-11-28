import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/data/repositories/admin_repository.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';

// PENTING (Anti-Regresi Skenario M2 / CircularDependencyError):
// Seluruh controller Admin HANYA membaca `adminRepositoryProvider` (stateless),
// `kcSessionEpochProvider` (independen), dan `authControllerProvider`
// (untuk bearer token bila tidak dipasok eksplisit).
// Controller mutasi TIDAK PERNAH membaca derived provider yang me-watch dirinya
// sendiri ataupun controller Admin lain.
String? _readBearer(Ref ref) =>
    ref.read(authControllerProvider).session?.accessToken;

bool _isEpochActive(Ref ref, int capturedEpoch) =>
    ref.mounted && ref.read(kcSessionEpochProvider).isValid(capturedEpoch);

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
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final summary = await _repo.getDashboard(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(dashboard: summary, isLoading: false);
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      // Jangan pernah menimpa dengan angka 0 palsu saat fetch gagal.
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat ringkasan Admin. Coba lagi.',
      );
    }
  }
}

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
    final token = bearerToken ?? _readBearer(ref);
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
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(
        pendingItems: results[0],
        historyItems: results[1],
        isLoadingPending: false,
        isLoadingHistory: false,
        hasLoaded: true,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingPending: false,
        isLoadingHistory: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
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
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, mutationErrorMessage: null);
    try {
      final updated = await _repo.reviewApplication(
        bearerToken: token,
        applicationId: applicationId,
        decision: 'disetujui',
      );
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      _applyReviewedApplication(updated);
      return updated;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        mutationErrorMessage: error.safeUserMessage,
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
    final token = bearerToken ?? _readBearer(ref);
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
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      _applyReviewedApplication(updated);
      return updated;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        mutationErrorMessage: error.safeUserMessage,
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

class AdminUsersController extends Notifier<AdminUsersState> {
  DateTime? _lastLoadedAt;

  @override
  AdminUsersState build() {
    _lastLoadedAt = null;
    return const AdminUsersState();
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
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadUsers(bearerToken: bearerToken);
  }

  Future<void> loadUsers({
    String? query,
    KcAccountRole? roleFilter,
    bool clearRoleFilter = false,
    bool? statusFilter,
    bool clearStatusFilter = false,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final nextQuery = query ?? state.query;
    final nextRole = clearRoleFilter ? null : (roleFilter ?? state.roleFilter);
    final nextStatus = clearStatusFilter
        ? null
        : (statusFilter ?? state.statusFilter);

    final token = bearerToken ?? _readBearer(ref);
    final capturedEpoch = epoch.current;
    state = state.copyWith(
      query: nextQuery,
      roleFilter: nextRole,
      statusFilter: nextStatus,
      isLoading: token != null && token.isNotEmpty,
      errorMessage: null,
    );
    if (token == null || token.isEmpty) return;

    try {
      final users = await _repo.listUsers(
        bearerToken: token,
        role: nextRole?.name,
        status: nextStatus == null
            ? null
            : (nextStatus ? 'active' : 'inactive'),
        query: nextQuery,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(items: users, isLoading: false);
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  /// Nonaktifkan akun pengguna (alasan wajib). Tepat satu mutasi ke repository;
  /// tidak mengubah state lokal bila backend menolak (self-deactivation,
  /// last-admin protection, atau active orders present).
  Future<AdminUserDto?> deactivateUser(
    String userId,
    String reason, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (state.isMutating || epoch.isTerminating) return null;
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      state = state.copyWith(
        mutationErrorMessage: 'Alasan penonaktifan wajib diisi.',
      );
      return null;
    }
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, mutationErrorMessage: null);
    try {
      final updated = await _repo.setUserActiveStatus(
        bearerToken: token,
        targetUserId: userId,
        isActive: false,
        reason: trimmedReason,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      _applyUpdatedUser(updated);
      return updated;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        mutationErrorMessage: error.safeUserMessage,
      );
      return null;
    }
  }

  /// Aktifkan kembali akun pengguna (`ADMIN-003`). Tepat satu mutasi logis.
  Future<AdminUserDto?> reactivateUser(
    String userId, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (state.isMutating || epoch.isTerminating) return null;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, mutationErrorMessage: null);
    try {
      final updated = await _repo.setUserActiveStatus(
        bearerToken: token,
        targetUserId: userId,
        isActive: true,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      _applyUpdatedUser(updated);
      return updated;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isMutating: false,
        mutationErrorMessage: error.safeUserMessage,
      );
      return null;
    }
  }

  void _applyUpdatedUser(AdminUserDto updated) {
    final exists = state.items.any((u) => u.id == updated.id);
    final nextItems = exists
        ? state.items.map((u) => u.id == updated.id ? updated : u).toList()
        : state.items;
    state = state.copyWith(
      items: nextItems,
      isMutating: false,
      mutationErrorMessage: null,
    );
  }
}

class AdminStallsController extends Notifier<AdminStallsState> {
  DateTime? _lastLoadedAt;

  @override
  AdminStallsState build() {
    _lastLoadedAt = null;
    return const AdminStallsState();
  }

  AdminRepository get _repo => ref.read(adminRepositoryProvider);

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 45),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadStalls(bearerToken: bearerToken);
  }

  /// Read-only monitoring daftar kantin (`ADMIN-004`).
  Future<void> loadStalls({String? query, String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final nextQuery = query ?? state.query;
    final token = bearerToken ?? _readBearer(ref);
    final capturedEpoch = epoch.current;
    state = state.copyWith(
      query: nextQuery,
      isLoading: token != null && token.isNotEmpty,
      errorMessage: null,
    );
    if (token == null || token.isEmpty) return;

    try {
      final stalls = await _repo.listStalls(
        bearerToken: token,
        query: nextQuery,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(items: stalls, isLoading: false);
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }
}

final adminDashboardControllerProvider =
    NotifierProvider<AdminDashboardController, AdminDashboardState>(
      AdminDashboardController.new,
    );

final adminApplicationsControllerProvider =
    NotifierProvider<AdminApplicationsController, AdminApplicationsState>(
      AdminApplicationsController.new,
    );

final adminUsersControllerProvider =
    NotifierProvider<AdminUsersController, AdminUsersState>(
      AdminUsersController.new,
    );

final adminStallsControllerProvider =
    NotifierProvider<AdminStallsController, AdminStallsState>(
      AdminStallsController.new,
    );

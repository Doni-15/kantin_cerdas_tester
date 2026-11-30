import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/admin/application/admin_search_debounce.dart';
import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/data/repositories/admin_repository.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';

class AdminUsersController extends Notifier<AdminUsersState> {
  DateTime? _lastLoadedAt;
  Timer? _searchDebounce;
  int _requestSeq = 0;

  @override
  AdminUsersState build() {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    _lastLoadedAt = null;
    ref.onDispose(() {
      _requestSeq++;
      _searchDebounce?.cancel();
      _searchDebounce = null;
    });
    return const AdminUsersState();
  }

  AdminRepository get _repo => ref.read(adminRepositoryProvider);
  Duration get _debounceDuration => ref.read(adminSearchDebounceProvider);

  void clearMutationError() {
    state = state.copyWith(mutationErrorMessage: null);
  }

  /// Pencarian pengguna dengan debounce (~350ms). Input kosong langsung memuat
  /// ulang tanpa jeda dan membatalkan timer lama.
  void setQueryDebounced(String rawQuery, {String? bearerToken}) {
    final trimmed = rawQuery.trim();
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final capturedEpoch = epoch.current;
    final intent = ++_requestSeq;
    _searchDebounce?.cancel();
    _lastLoadedAt = null;
    if (trimmed.isEmpty) {
      unawaited(loadUsers(query: '', bearerToken: bearerToken));
      return;
    }
    state = state.copyWith(
      query: trimmed,
      items: trimmed == state.query ? state.items : const [],
      isLoading: true,
      errorMessage: null,
    );
    _searchDebounce = Timer(_debounceDuration, () {
      if (intent != _requestSeq || !isAuthEpochActive(ref, capturedEpoch)) {
        return;
      }
      unawaited(loadUsers(query: trimmed, bearerToken: bearerToken));
    });
  }

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 45),
    String? bearerToken,
  }) async {
    if (state.isLoading) return;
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
    _searchDebounce?.cancel();
    _searchDebounce = null;
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final nextQuery = query ?? state.query;
    final nextRole = clearRoleFilter ? null : (roleFilter ?? state.roleFilter);
    final nextStatus = clearStatusFilter
        ? null
        : (statusFilter ?? state.statusFilter);

    final token = bearerToken ?? readAuthBearer(ref);
    final capturedEpoch = epoch.current;
    final seq = ++_requestSeq;
    final criteriaChanged =
        nextQuery != state.query ||
        nextRole != state.roleFilter ||
        nextStatus != state.statusFilter;
    if (criteriaChanged) _lastLoadedAt = null;
    state = state.copyWith(
      query: nextQuery,
      items: criteriaChanged ? const [] : state.items,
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
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _requestSeq) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(items: users, isLoading: false);
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _requestSeq) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _requestSeq) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat daftar pengguna. Coba lagi.',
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
    final token = bearerToken ?? readAuthBearer(ref);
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
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      _applyUpdatedUser(updated);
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
        mutationErrorMessage: 'Gagal menonaktifkan pengguna. Coba lagi.',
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
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, mutationErrorMessage: null);
    try {
      final updated = await _repo.setUserActiveStatus(
        bearerToken: token,
        targetUserId: userId,
        isActive: true,
      );
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      _applyUpdatedUser(updated);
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
        mutationErrorMessage: 'Gagal mengaktifkan pengguna. Coba lagi.',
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

final adminUsersControllerProvider =
    NotifierProvider<AdminUsersController, AdminUsersState>(
      AdminUsersController.new,
    );

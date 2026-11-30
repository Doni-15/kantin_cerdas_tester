import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/admin/application/admin_search_debounce.dart';
import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/data/repositories/admin_repository.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';

class AdminStallsController extends Notifier<AdminStallsState> {
  DateTime? _lastLoadedAt;
  Timer? _searchDebounce;
  int _requestSeq = 0;

  @override
  AdminStallsState build() {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    _lastLoadedAt = null;
    ref.onDispose(() {
      _requestSeq++;
      _searchDebounce?.cancel();
      _searchDebounce = null;
    });
    return const AdminStallsState();
  }

  AdminRepository get _repo => ref.read(adminRepositoryProvider);
  Duration get _debounceDuration => ref.read(adminSearchDebounceProvider);

  void setQueryDebounced(String rawQuery, {String? bearerToken}) {
    final trimmed = rawQuery.trim();
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final capturedEpoch = epoch.current;
    final intent = ++_requestSeq;
    _searchDebounce?.cancel();
    _lastLoadedAt = null;
    if (trimmed.isEmpty) {
      unawaited(loadStalls(query: '', bearerToken: bearerToken));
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
      unawaited(loadStalls(query: trimmed, bearerToken: bearerToken));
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
    await loadStalls(bearerToken: bearerToken);
  }

  /// Read-only monitoring daftar kantin (`ADMIN-004`).
  Future<void> loadStalls({String? query, String? bearerToken}) async {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final nextQuery = query ?? state.query;
    final token = bearerToken ?? readAuthBearer(ref);
    final capturedEpoch = epoch.current;
    final seq = ++_requestSeq;
    final criteriaChanged = nextQuery != state.query;
    if (criteriaChanged) _lastLoadedAt = null;
    state = state.copyWith(
      query: nextQuery,
      items: criteriaChanged ? const [] : state.items,
      isLoading: token != null && token.isNotEmpty,
      errorMessage: null,
    );
    if (token == null || token.isEmpty) return;

    try {
      final stalls = await _repo.listStalls(
        bearerToken: token,
        query: nextQuery,
      );
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _requestSeq) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(items: stalls, isLoading: false);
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
        errorMessage: 'Gagal memuat daftar kantin. Coba lagi.',
      );
    }
  }
}

final adminStallsControllerProvider =
    NotifierProvider<AdminStallsController, AdminStallsState>(
      AdminStallsController.new,
    );

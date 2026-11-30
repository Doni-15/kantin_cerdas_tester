import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';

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
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final items = await _repo.listCategories(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(items: items, isLoading: false);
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
        errorMessage: 'Gagal memuat kategori menu. Coba lagi.',
      );
    }
  }

  Future<bool> createCategory(String name, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.createCategory(bearerToken: token, name: name);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      final items = await _repo.listCategories(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(items: items, isMutating: false);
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
        errorMessage: 'Gagal menambah kategori. Coba lagi.',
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
    if (epoch.isTerminating || state.isMutating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.renameCategory(
        bearerToken: token,
        categoryId: categoryId,
        name: name,
      );
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      final items = await _repo.listCategories(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(items: items, isMutating: false);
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
        errorMessage: 'Gagal mengubah kategori. Coba lagi.',
      );
      return false;
    }
  }

  Future<bool> deleteCategory(String categoryId, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.deleteCategory(bearerToken: token, categoryId: categoryId);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      final items = await _repo.listCategories(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(items: items, isMutating: false);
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
        errorMessage: 'Gagal menghapus kategori. Coba lagi.',
      );
      return false;
    }
  }
}

final ownerCategoriesControllerProvider =
    NotifierProvider<OwnerCategoriesController, OwnerCategoriesState>(
      OwnerCategoriesController.new,
    );

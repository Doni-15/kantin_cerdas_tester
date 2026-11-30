import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';

class OwnerMenusController extends Notifier<OwnerMenusState> {
  DateTime? _lastLoadedAt;
  String? _lastQuery;
  int _loadSeq = 0;

  @override
  OwnerMenusState build() {
    _lastLoadedAt = null;
    _lastQuery = null;
    _loadSeq = 0;
    return const OwnerMenusState();
  }

  OwnerRepository get _repo => ref.read(ownerRepositoryProvider);

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: null);
    }
  }

  Future<void> ensureLoaded({
    String query = '',
    Duration staleAfter = const Duration(seconds: 60),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        _lastQuery == query &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadMenus(query: query, bearerToken: bearerToken);
  }

  Future<void> loadMenus({String query = '', String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    final seq = ++_loadSeq;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final results = await Future.wait([
        _repo.listMenus(bearerToken: token, archived: false, query: query),
        _repo.listMenus(bearerToken: token, archived: true, query: query),
      ]);
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _loadSeq) return;
      _lastLoadedAt = DateTime.now();
      _lastQuery = query;
      state = state.copyWith(
        activeMenus: results[0],
        archivedMenus: results[1],
        isLoading: false,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _loadSeq) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch) || seq != _loadSeq) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat daftar menu. Coba lagi.',
      );
    }
  }

  Future<OwnerMenuDto?> saveMenu({
    String? menuId,
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    String description = '',
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return null;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final menu = menuId == null
          ? await _repo.createMenu(
              bearerToken: token,
              name: name,
              categoryId: categoryId,
              price: price,
              isAvailable: isAvailable,
              description: description,
            )
          : await _repo.updateMenu(
              bearerToken: token,
              menuId: menuId,
              name: name,
              categoryId: categoryId,
              price: price,
              isAvailable: isAvailable,
              description: description,
            );
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      await loadMenus(query: _lastQuery ?? '', bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(isMutating: false);
      return menu;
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
        errorMessage: 'Gagal menyimpan menu. Coba lagi.',
      );
      return null;
    }
  }

  Future<bool> toggleAvailability(
    String menuId,
    bool isAvailable, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.setMenuAvailability(
        bearerToken: token,
        menuId: menuId,
        isAvailable: isAvailable,
      );
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      await loadMenus(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(isMutating: false);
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
        errorMessage: 'Gagal mengubah ketersediaan menu. Coba lagi.',
      );
      return false;
    }
  }

  Future<bool> archiveMenu(String menuId, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.archiveMenu(bearerToken: token, menuId: menuId);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      await loadMenus(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(isMutating: false);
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
        errorMessage: 'Gagal mengarsipkan menu. Coba lagi.',
      );
      return false;
    }
  }

  Future<bool> restoreMenu(String menuId, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || state.isMutating) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      await _repo.restoreMenu(bearerToken: token, menuId: menuId);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      await loadMenus(bearerToken: token);
      if (!isAuthEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(isMutating: false);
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
        errorMessage: 'Gagal memulihkan menu. Coba lagi.',
      );
      return false;
    }
  }
}

final ownerMenusControllerProvider =
    NotifierProvider<OwnerMenusController, OwnerMenusState>(
      OwnerMenusController.new,
    );

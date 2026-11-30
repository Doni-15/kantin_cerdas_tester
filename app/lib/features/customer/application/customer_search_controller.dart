import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';

/// Durasi debounce pencarian katalog global Customer (~350ms).
final customerSearchDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 350),
);

/// Pencarian global lintas Kantin & Menu dengan debounce (~350ms) dan proteksi
/// sequence number agar respons query lama selalu diabaikan saat query berubah.
class CustomerSearchController extends Notifier<CustomerSearchState> {
  int _requestSequence = 0;
  Timer? _debounceTimer;

  @override
  CustomerSearchState build() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    ref.onDispose(() {
      _requestSequence++;
      _debounceTimer?.cancel();
      _debounceTimer = null;
    });
    return const CustomerSearchState();
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);
  Duration get _debounceDuration => ref.read(customerSearchDebounceProvider);

  void clear() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _requestSequence++;
    state = const CustomerSearchState();
  }

  /// Pencarian bertahap dengan debounce (~350ms) untuk input ketikan user.
  void searchDebounced(String rawQuery, {String? bearerToken}) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      clear();
      return;
    }
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final capturedEpoch = epoch.current;
    final intent = ++_requestSequence;
    _debounceTimer?.cancel();
    state = CustomerSearchState(query: trimmed, isLoading: true);
    _debounceTimer = Timer(_debounceDuration, () {
      if (intent != _requestSequence ||
          !isAuthEpochActive(ref, capturedEpoch)) {
        return;
      }
      unawaited(search(trimmed, bearerToken: bearerToken));
    });
  }

  Future<void> search(String rawQuery, {String? bearerToken}) async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      clear();
      return;
    }
    final capturedEpoch = epoch.current;
    final currentSeq = ++_requestSequence;
    final token = bearerToken ?? readAuthBearer(ref);
    final hasToken = token != null && token.isNotEmpty;
    state = CustomerSearchState(query: trimmed, isLoading: hasToken);
    if (!hasToken) return;

    try {
      final results = await Future.wait<Object>([
        _repo.listStalls(bearerToken: token, query: trimmed, limit: 20),
        _repo.listMenus(bearerToken: token, query: trimmed, limit: 20),
      ]);
      if (!isAuthEpochActive(ref, capturedEpoch) ||
          currentSeq != _requestSequence) {
        // Abaikan respons lama yang terlambat tiba atau lintas sesi.
        return;
      }
      final stallsPage = results[0] as CatalogPageDto<CatalogStallDto>;
      final menusPage = results[1] as CatalogPageDto<CatalogMenuItemDto>;
      state = state.copyWith(
        query: trimmed,
        stalls: stallsPage.items,
        menus: menusPage.items,
        isLoading: false,
        hasSearched: true,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(ref, capturedEpoch) ||
          currentSeq != _requestSequence) {
        return;
      }
      state = state.copyWith(
        isLoading: false,
        hasSearched: true,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(ref, capturedEpoch) ||
          currentSeq != _requestSequence) {
        return;
      }
      state = state.copyWith(
        isLoading: false,
        hasSearched: true,
        errorMessage: 'Gagal mencari katalog. Coba lagi.',
      );
    }
  }
}

final customerSearchControllerProvider =
    NotifierProvider<CustomerSearchController, CustomerSearchState>(
      CustomerSearchController.new,
    );

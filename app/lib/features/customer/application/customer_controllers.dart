import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/checkout_attempt_store.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';

String? _readBearer(Ref ref) =>
    ref.read(authControllerProvider).session?.accessToken;

bool _isEpochActive(Ref ref, int capturedEpoch) =>
    ref.mounted && ref.read(kcSessionEpochProvider).isValid(capturedEpoch);

class CustomerHomeController extends Notifier<CustomerHomeState> {
  DateTime? _lastLoadedAt;

  @override
  CustomerHomeState build() {
    _lastLoadedAt = null;
    return const CustomerHomeState();
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  void setFilter(CustomerStallFilter filter) {
    state = state.copyWith(filter: filter);
  }

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 60),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        state.hasLoaded &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadStalls(bearerToken: bearerToken);
  }

  Future<void> loadStalls({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final page = await _repo.listStalls(bearerToken: token, limit: 40);
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(
        stalls: page.items,
        isLoading: false,
        hasLoaded: true,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat daftar kantin. Coba lagi.',
      );
    }
  }
}

class CustomerCartController extends Notifier<CustomerCartState> {
  DateTime? _lastLoadedAt;

  @override
  CustomerCartState build() {
    _lastLoadedAt = null;
    return const CustomerCartState();
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 20),
    String? bearerToken,
  }) async {
    final loadedAt = _lastLoadedAt;
    if (loadedAt != null &&
        state.hasLoaded &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadCart(bearerToken: bearerToken);
  }

  Future<void> loadCart({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final cart = await _repo.getCart(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(
        cart: cart,
        isLoading: false,
        hasLoaded: true,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat keranjang. Coba lagi.',
      );
    }
  }

  Future<CartAddOutcome> addItem({
    required String menuItemId,
    int quantity = 1,
    String? itemNote,
    bool replaceStall = false,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) {
      return const CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: 'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
    }
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) {
      return const CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: 'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
    }
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final updated = await _repo.addCartItem(
        bearerToken: token,
        menuItemId: menuItemId,
        quantity: quantity,
        itemNote: itemNote,
        replaceStall: replaceStall,
      );
      if (!_isEpochActive(ref, capturedEpoch)) {
        return const CartAddOutcome(status: CartAddStatus.failed);
      }
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(
        cart: updated,
        hasLoaded: true,
        isMutating: false,
        errorMessage: null,
      );
      return const CartAddOutcome(status: CartAddStatus.added);
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) {
        return const CartAddOutcome(status: CartAddStatus.failed);
      }
      state = state.copyWith(isMutating: false);
      if (error.code == 'CART_DIFFERENT_STALL') {
        return CartAddOutcome(
          status: CartAddStatus.requiresReplaceConfirmation,
          errorMessage: error.safeUserMessage,
        );
      }
      state = state.copyWith(errorMessage: error.safeUserMessage);
      return CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) {
        return const CartAddOutcome(status: CartAddStatus.failed);
      }
      const msg = 'Gagal menambahkan menu ke keranjang.';
      state = state.copyWith(isMutating: false, errorMessage: msg);
      return const CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: msg,
      );
    }
  }

  Future<void> updateItem({
    required String itemId,
    required int quantity,
    String? itemNote,
    bool includeItemNote = false,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final updated = quantity <= 0
          ? await _repo.deleteCartItem(bearerToken: token, itemId: itemId)
          : await _repo.updateCartItem(
              bearerToken: token,
              itemId: itemId,
              quantity: quantity,
              itemNote: itemNote,
              includeItemNote: includeItemNote,
            );
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        cart: updated,
        isMutating: false,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  Future<void> setGeneralNote(String? note, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final updated = await _repo.setCartNote(
        bearerToken: token,
        generalNote: note,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        cart: updated,
        isMutating: false,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  Future<void> acknowledgePrices({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final updated = await _repo.acknowledgeCartPrices(
        bearerToken: token,
        expectedVersion: state.cart.draftVersion,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        cart: updated,
        isMutating: false,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  void applyCart(CustomerCartDto cart) {
    _lastLoadedAt = DateTime.now();
    state = state.copyWith(cart: cart, hasLoaded: true, errorMessage: null);
  }
}

/// Controller checkout idempotent yang menjaga `attempt_id` stabil per
/// `draft_version` keranjang agar double-tap, timeout, atau retry jaringan
/// tidak pernah membuat pesanan ganda.
class CustomerCheckoutController extends Notifier<CustomerCheckoutState> {
  int? _inFlightEpoch;

  @override
  CustomerCheckoutState build() => const CustomerCheckoutState();

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  void setOffline(bool offline) {
    state = state.copyWith(isOffline: offline);
  }

  Future<void> restorePending() async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (_inFlightEpoch == epoch.current || epoch.isTerminating) return;
    final capturedEpoch = epoch.current;
    _inFlightEpoch = capturedEpoch;
    state = state.copyWith(
      isRecovering: true,
      errorMessage: null,
      requiresPriceConfirmation: false,
    );
    try {
      final saved = await ref.read(checkoutAttemptStoreProvider).read();
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(activeAttempt: saved, isUncertain: saved != null);
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        errorMessage: 'Upaya checkout tersimpan belum dapat dibaca. Coba lagi.',
      );
    } finally {
      if (_inFlightEpoch == capturedEpoch) _inFlightEpoch = null;
      if (_isEpochActive(ref, capturedEpoch)) {
        state = state.copyWith(isRecovering: false);
      }
    }
  }

  Future<CustomerOrderDetailDto?> submitCheckout({
    required CustomerCartDto cart,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (_inFlightEpoch == epoch.current ||
        epoch.isTerminating ||
        state.isUncertain ||
        state.isOffline ||
        !cart.canCheckout ||
        cart.isEmpty) {
      return null;
    }
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    _inFlightEpoch = capturedEpoch;
    state = state.copyWith(
      isSubmitting: true,
      isUncertain: false,
      requiresPriceConfirmation: false,
      errorMessage: null,
    );

    try {
      // Gunakan ulang attemptId stabil jika cartVersion sama (idempotensi lintas retry).
      CheckoutAttemptDto attempt;
      final store = ref.read(checkoutAttemptStoreProvider);
      final existing = await store.read();
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      if (existing != null &&
          (state.activeAttempt?.attemptId != existing.attemptId ||
              existing.cartVersion != cart.draftVersion)) {
        state = state.copyWith(
          isSubmitting: false,
          activeAttempt: existing,
          isUncertain: true,
        );
        return null;
      }
      if (existing != null && existing.cartVersion == cart.draftVersion) {
        attempt = existing;
      } else {
        attempt = await _repo.createCheckoutAttempt(
          bearerToken: token,
          expectedVersion: cart.draftVersion,
        );
        if (!_isEpochActive(ref, capturedEpoch)) return null;
        await store.write(attempt);
        if (!_isEpochActive(ref, capturedEpoch)) return null;
        state = state.copyWith(activeAttempt: attempt);
      }

      final result = await _repo.submitCheckout(
        bearerToken: token,
        attemptId: attempt.attemptId,
        expectedVersion: cart.draftVersion,
      );

      if (!_isEpochActive(ref, capturedEpoch)) return null;
      await store.clear();
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isSubmitting: false,
        isUncertain: false,
        activeAttempt: null,
        completedOrder: result.order,
        errorMessage: null,
      );
      ref
          .read(customerCartControllerProvider.notifier)
          .applyCart(CustomerCartDto.empty());
      return result.order;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      if (error.isNetworkError || error.isTimeout || error.statusCode >= 500) {
        // JANGAN hapus activeAttempt — status belum pasti, harus diperiksa dengan ID sama!
        state = state.copyWith(
          isSubmitting: false,
          isUncertain: state.activeAttempt != null,
          errorMessage:
              'Status pesanan belum dapat dipastikan karena gangguan koneksi. '
              'Periksa hasil upaya checkout sebelum mencoba ulang.',
        );
        return null;
      }
      final isPriceOrVersion =
          error.code == 'PRICE_CHANGED' ||
          error.code == 'CART_VERSION_CONFLICT' ||
          error.code == 'IDEMPOTENCY_CONFLICT';
      if (isPriceOrVersion) {
        await ref.read(checkoutAttemptStoreProvider).clear();
        if (!_isEpochActive(ref, capturedEpoch)) return null;
        await ref
            .read(customerCartControllerProvider.notifier)
            .loadCart(bearerToken: token);
        if (!_isEpochActive(ref, capturedEpoch)) return null;
      }
      state = state.copyWith(
        isSubmitting: false,
        isUncertain: false,
        activeAttempt: isPriceOrVersion ? null : state.activeAttempt,
        requiresPriceConfirmation: isPriceOrVersion,
        errorMessage: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isSubmitting: false,
        isUncertain: state.activeAttempt != null,
        errorMessage:
            'Upaya checkout belum dapat diselesaikan. Periksa hasil upaya checkout terlebih dahulu.',
      );
      return null;
    } finally {
      if (_inFlightEpoch == capturedEpoch) _inFlightEpoch = null;
    }
  }

  /// Memeriksa hasil upaya checkout tidak pasti ke `GET /customer/orders/attempts/<id>`
  /// menggunakan `attempt_id` yang sama.
  Future<CustomerOrderDetailDto?> checkUncertainAttempt({
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    final attempt = state.activeAttempt;
    if (_inFlightEpoch == epoch.current ||
        epoch.isTerminating ||
        state.isOffline ||
        attempt == null) {
      return null;
    }
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    _inFlightEpoch = capturedEpoch;
    state = state.copyWith(isRecovering: true, errorMessage: null);
    try {
      final lookup = await _repo.getOrderByAttempt(
        bearerToken: token,
        attemptId: attempt.attemptId,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      if (lookup.isCommitted && lookup.order != null) {
        await ref.read(checkoutAttemptStoreProvider).clear();
        if (!_isEpochActive(ref, capturedEpoch)) return null;
        state = state.copyWith(
          isRecovering: false,
          isUncertain: false,
          activeAttempt: null,
          completedOrder: lookup.order,
          errorMessage: null,
        );
        await ref
            .read(customerCartControllerProvider.notifier)
            .loadCart(bearerToken: token);
        if (!_isEpochActive(ref, capturedEpoch)) return null;
        return lookup.order;
      }
      if (lookup.status != 'pending') throw KcApiException.invalidResponse();
      await ref
          .read(customerCartControllerProvider.notifier)
          .loadCart(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      final current = ref.read(customerCartControllerProvider);
      if (current.errorMessage == null &&
          current.cart.draftVersion != attempt.cartVersion) {
        await ref.read(checkoutAttemptStoreProvider).clear();
        if (!_isEpochActive(ref, capturedEpoch)) return null;
        state = state.copyWith(activeAttempt: null);
      }
      state = state.copyWith(
        isRecovering: false,
        isUncertain: current.errorMessage != null,
        errorMessage:
            'Pesanan belum tercatat di server. Kamu dapat mencoba kirim ulang dengan ID yang sama secara aman.',
      );
      return null;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isRecovering: false,
        errorMessage: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(
        isRecovering: false,
        errorMessage: 'Belum dapat memeriksa hasil pesanan. Coba lagi.',
      );
      return null;
    } finally {
      if (_inFlightEpoch == capturedEpoch) _inFlightEpoch = null;
    }
  }
}

/// Pencarian global lintas Kantin & Menu dengan proteksi sequence number
/// agar respons query lama selalu diabaikan saat query berubah.
class CustomerSearchController extends Notifier<CustomerSearchState> {
  int _requestSequence = 0;

  @override
  CustomerSearchState build() => const CustomerSearchState();

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  void clear() {
    _requestSequence++;
    state = const CustomerSearchState();
  }

  Future<void> search(String rawQuery, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      clear();
      return;
    }
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;

    final capturedEpoch = epoch.current;
    final currentSeq = ++_requestSequence;
    state = state.copyWith(query: trimmed, isLoading: true, errorMessage: null);

    try {
      final results = await Future.wait<Object>([
        _repo.listStalls(bearerToken: token, query: trimmed, limit: 20),
        _repo.listMenus(bearerToken: token, query: trimmed, limit: 20),
      ]);
      if (!_isEpochActive(ref, capturedEpoch) ||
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
      if (!_isEpochActive(ref, capturedEpoch) ||
          currentSeq != _requestSequence) {
        return;
      }
      state = state.copyWith(
        isLoading: false,
        hasSearched: true,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch) ||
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

class CustomerOrdersController extends Notifier<CustomerOrdersState> {
  DateTime? _activeLoadedAt;
  DateTime? _historyLoadedAt;

  @override
  CustomerOrdersState build() {
    _activeLoadedAt = null;
    _historyLoadedAt = null;
    return const CustomerOrdersState();
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  Future<void> ensureActiveLoaded({
    Duration staleAfter = const Duration(seconds: 20),
    String? bearerToken,
  }) async {
    final loadedAt = _activeLoadedAt;
    if (loadedAt != null &&
        state.hasLoadedActive &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadActive(bearerToken: bearerToken);
  }

  Future<void> ensureHistoryLoaded({
    Duration staleAfter = const Duration(seconds: 20),
    String? bearerToken,
  }) async {
    final loadedAt = _historyLoadedAt;
    if (loadedAt != null &&
        state.hasLoadedHistory &&
        state.errorMessage == null &&
        DateTime.now().difference(loadedAt) < staleAfter) {
      return;
    }
    await loadHistory(bearerToken: bearerToken);
  }

  Future<void> loadActive({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoadingActive: true, errorMessage: null);
    try {
      final res = await _repo.listOrders(bearerToken: token, scope: 'active');
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _activeLoadedAt = DateTime.now();
      state = state.copyWith(
        activeOrders: res.items,
        isLoadingActive: false,
        hasLoadedActive: true,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingActive: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingActive: false,
        errorMessage: 'Gagal memuat pesanan aktif. Coba lagi.',
      );
    }
  }

  Future<void> loadHistory({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoadingHistory: true, errorMessage: null);
    try {
      final res = await _repo.listOrders(bearerToken: token, scope: 'history');
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _historyLoadedAt = DateTime.now();
      state = state.copyWith(
        historyOrders: res.items,
        isLoadingHistory: false,
        hasLoadedHistory: true,
      );
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingHistory: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoadingHistory: false,
        errorMessage: 'Gagal memuat riwayat pesanan. Coba lagi.',
      );
    }
  }

  Future<CustomerOrderDetailDto?> cancelOrder(
    String orderId, {
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) return null;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;
    final capturedEpoch = epoch.current;
    try {
      final updated = await _repo.cancelOrder(
        bearerToken: token,
        orderId: orderId,
      );
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      await Future.wait([
        loadActive(bearerToken: token),
        loadHistory(bearerToken: token),
      ]);
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      return updated;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return null;
      state = state.copyWith(errorMessage: error.safeUserMessage);
      return null;
    }
  }
}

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
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final res = await _repo.getOwnerApplicationState(bearerToken: token);
      if (!_isEpochActive(ref, capturedEpoch)) return;
      _lastLoadedAt = DateTime.now();
      state = state.copyWith(data: res, isLoading: false, errorMessage: null);
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (!_isEpochActive(ref, capturedEpoch)) return;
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
    final token = bearerToken ?? _readBearer(ref);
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
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isSubmitting: false,
        data: app,
        errorMessage: null,
      );
      return true;
    } on KcApiException catch (error) {
      if (!_isEpochActive(ref, capturedEpoch)) return false;
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: error.safeUserMessage,
      );
      return false;
    }
  }
}

final customerHomeControllerProvider =
    NotifierProvider<CustomerHomeController, CustomerHomeState>(
      CustomerHomeController.new,
    );

final customerCartControllerProvider =
    NotifierProvider<CustomerCartController, CustomerCartState>(
      CustomerCartController.new,
    );

final customerCheckoutControllerProvider =
    NotifierProvider<CustomerCheckoutController, CustomerCheckoutState>(
      CustomerCheckoutController.new,
    );

final customerSearchControllerProvider =
    NotifierProvider<CustomerSearchController, CustomerSearchState>(
      CustomerSearchController.new,
    );

final customerOrdersControllerProvider =
    NotifierProvider<CustomerOrdersController, CustomerOrdersState>(
      CustomerOrdersController.new,
    );

final customerOwnerApplicationControllerProvider =
    NotifierProvider<
      CustomerOwnerApplicationController,
      CustomerOwnerApplicationState
    >(CustomerOwnerApplicationController.new);

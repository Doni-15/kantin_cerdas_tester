import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/checkout_attempt_store.dart';

String? _readBearer(Ref ref) =>
    ref.read(authControllerProvider).session?.accessToken;

class CustomerHomeController extends Notifier<CustomerHomeState> {
  @override
  CustomerHomeState build() => const CustomerHomeState();
  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  void setFilter(CustomerStallFilter filter) {
    state = state.copyWith(filter: filter);
  }

  Future<void> loadStalls({String? bearerToken}) async {
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final page = await _repo.listStalls(bearerToken: token, limit: 40);
      state = state.copyWith(
        stalls: page.items,
        isLoading: false,
        hasLoaded: true,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat daftar kantin. Coba lagi.',
      );
    }
  }
}

class CustomerCartController extends Notifier<CustomerCartState> {
  @override
  CustomerCartState build() => const CustomerCartState();

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  Future<void> loadCart({String? bearerToken}) async {
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final cart = await _repo.getCart(bearerToken: token);
      state = state.copyWith(cart: cart, isLoading: false, errorMessage: null);
    } on KcApiException catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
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
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) {
      return const CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: 'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
    }
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final updated = await _repo.addCartItem(
        bearerToken: token,
        menuItemId: menuItemId,
        quantity: quantity,
        itemNote: itemNote,
        replaceStall: replaceStall,
      );
      state = state.copyWith(
        cart: updated,
        isMutating: false,
        errorMessage: null,
      );
      return const CartAddOutcome(status: CartAddStatus.added);
    } on KcApiException catch (error) {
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
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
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
      state = state.copyWith(
        cart: updated,
        isMutating: false,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  Future<void> setGeneralNote(String? note, {String? bearerToken}) async {
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final updated = await _repo.setCartNote(
        bearerToken: token,
        generalNote: note,
      );
      state = state.copyWith(
        cart: updated,
        isMutating: false,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  Future<void> acknowledgePrices({String? bearerToken}) async {
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    state = state.copyWith(isMutating: true, errorMessage: null);
    try {
      final updated = await _repo.acknowledgeCartPrices(
        bearerToken: token,
        expectedVersion: state.cart.draftVersion,
      );
      state = state.copyWith(
        cart: updated,
        isMutating: false,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      state = state.copyWith(
        isMutating: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  void applyCart(CustomerCartDto cart) {
    state = state.copyWith(cart: cart, errorMessage: null);
  }
}

/// Controller checkout idempotent yang menjaga `attempt_id` stabil per
/// `draft_version` keranjang agar double-tap, timeout, atau retry jaringan
/// tidak pernah membuat pesanan ganda.
class CustomerCheckoutController extends Notifier<CustomerCheckoutState> {
  bool _inFlight = false;

  @override
  CustomerCheckoutState build() => const CustomerCheckoutState();

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  void setOffline(bool offline) {
    state = state.copyWith(isOffline: offline);
  }

  Future<void> restorePending() async {
    if (_inFlight) return;
    _inFlight = true;
    state = state.copyWith(isRecovering: true, errorMessage: null, requiresPriceConfirmation: false);
    try {
      final saved = await ref.read(checkoutAttemptStoreProvider).read();
      state = state.copyWith(activeAttempt: saved, isUncertain: saved != null);
    } catch (_) {
      state = state.copyWith(errorMessage: 'Upaya checkout tersimpan belum dapat dibaca. Coba lagi.');
    } finally {
      _inFlight = false;
      state = state.copyWith(isRecovering: false);
    }
  }

  Future<CustomerOrderDetailDto?> submitCheckout({
    required CustomerCartDto cart,
    String? bearerToken,
  }) async {
    if (_inFlight || state.isUncertain || state.isOffline || !cart.canCheckout || cart.isEmpty) {
      return null;
    }
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;

    _inFlight = true;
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
      if (existing != null && (state.activeAttempt?.attemptId != existing.attemptId ||
          existing.cartVersion != cart.draftVersion)) {
        state = state.copyWith(isSubmitting: false, activeAttempt: existing, isUncertain: true);
        return null;
      }
      if (existing != null && existing.cartVersion == cart.draftVersion) {
        attempt = existing;
      } else {
        attempt = await _repo.createCheckoutAttempt(
          bearerToken: token,
          expectedVersion: cart.draftVersion,
        );
        await store.write(attempt);
        state = state.copyWith(activeAttempt: attempt);
      }

      final result = await _repo.submitCheckout(
        bearerToken: token,
        attemptId: attempt.attemptId,
        expectedVersion: cart.draftVersion,
      );

      await store.clear();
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
          error.code == 'CART_VERSION_CONFLICT' || error.code == 'IDEMPOTENCY_CONFLICT';
      if (isPriceOrVersion) {
        await ref.read(checkoutAttemptStoreProvider).clear();
        await ref.read(customerCartControllerProvider.notifier).loadCart(bearerToken: token);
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
      state = state.copyWith(
        isSubmitting: false,
        isUncertain: state.activeAttempt != null,
        errorMessage:
            'Upaya checkout belum dapat diselesaikan. Periksa hasil upaya checkout terlebih dahulu.',
      );
      return null;
    } finally {
      _inFlight = false;
    }
  }

  /// Memeriksa hasil upaya checkout tidak pasti ke `GET /customer/orders/attempts/<id>`
  /// menggunakan `attempt_id` yang sama.
  Future<CustomerOrderDetailDto?> checkUncertainAttempt({
    String? bearerToken,
  }) async {
    final attempt = state.activeAttempt;
    if (_inFlight || state.isOffline || attempt == null) return null;
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;

    _inFlight = true;
    state = state.copyWith(isRecovering: true, errorMessage: null);
    try {
      final lookup = await _repo.getOrderByAttempt(
        bearerToken: token,
        attemptId: attempt.attemptId,
      );
      if (lookup.isCommitted && lookup.order != null) {
        await ref.read(checkoutAttemptStoreProvider).clear();
        state = state.copyWith(
          isRecovering: false,
          isUncertain: false,
          activeAttempt: null,
          completedOrder: lookup.order,
          errorMessage: null,
        );
        await ref.read(customerCartControllerProvider.notifier).loadCart(bearerToken: token);
        return lookup.order;
      }
      if (lookup.status != 'pending') throw KcApiException.invalidResponse();
      await ref.read(customerCartControllerProvider.notifier).loadCart(bearerToken: token);
      final current = ref.read(customerCartControllerProvider);
      if (current.errorMessage == null && current.cart.draftVersion != attempt.cartVersion) {
        await ref.read(checkoutAttemptStoreProvider).clear();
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
      state = state.copyWith(
        isRecovering: false,
        errorMessage: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      state = state.copyWith(isRecovering: false, errorMessage: 'Belum dapat memeriksa hasil pesanan. Coba lagi.');
      return null;
    } finally {
      _inFlight = false;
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
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      clear();
      return;
    }
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;

    final currentSeq = ++_requestSequence;
    state = state.copyWith(query: trimmed, isLoading: true, errorMessage: null);

    try {
      final results = await Future.wait<Object>([
        _repo.listStalls(bearerToken: token, query: trimmed, limit: 20),
        _repo.listMenus(bearerToken: token, query: trimmed, limit: 20),
      ]);
      if (currentSeq != _requestSequence) {
        // Abaikan respons lama yang terlambat tiba.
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
      if (currentSeq != _requestSequence) return;
      state = state.copyWith(
        isLoading: false,
        hasSearched: true,
        errorMessage: error.safeUserMessage,
      );
    } catch (_) {
      if (currentSeq != _requestSequence) return;
      state = state.copyWith(
        isLoading: false,
        hasSearched: true,
        errorMessage: 'Gagal mencari katalog. Coba lagi.',
      );
    }
  }
}

class CustomerOrdersController extends Notifier<CustomerOrdersState> {
  @override
  CustomerOrdersState build() => const CustomerOrdersState();

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  Future<void> loadActive({String? bearerToken}) async {
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    state = state.copyWith(isLoadingActive: true, errorMessage: null);
    try {
      final res = await _repo.listOrders(bearerToken: token, scope: 'active');
      state = state.copyWith(
        activeOrders: res.items,
        isLoadingActive: false,
        hasLoadedActive: true,
      );
    } on KcApiException catch (error) {
      state = state.copyWith(
        isLoadingActive: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  Future<void> loadHistory({String? bearerToken}) async {
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    state = state.copyWith(isLoadingHistory: true, errorMessage: null);
    try {
      final res = await _repo.listOrders(bearerToken: token, scope: 'history');
      state = state.copyWith(
        historyOrders: res.items,
        isLoadingHistory: false,
        hasLoadedHistory: true,
      );
    } on KcApiException catch (error) {
      state = state.copyWith(
        isLoadingHistory: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  Future<CustomerOrderDetailDto?> cancelOrder(
    String orderId, {
    String? bearerToken,
  }) async {
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return null;
    try {
      final updated = await _repo.cancelOrder(
        bearerToken: token,
        orderId: orderId,
      );
      await Future.wait([
        loadActive(bearerToken: token),
        loadHistory(bearerToken: token),
      ]);
      return updated;
    } on KcApiException catch (error) {
      state = state.copyWith(errorMessage: error.safeUserMessage);
      return null;
    }
  }
}

class CustomerOwnerApplicationController
    extends Notifier<CustomerOwnerApplicationState> {
  @override
  CustomerOwnerApplicationState build() =>
      const CustomerOwnerApplicationState();

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  Future<void> loadState({String? bearerToken}) async {
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty) return;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final res = await _repo.getOwnerApplicationState(bearerToken: token);
      state = state.copyWith(data: res, isLoading: false, errorMessage: null);
    } on KcApiException catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.safeUserMessage,
      );
    }
  }

  Future<bool> submit({
    required String plannedStallName,
    required String plannedLocation,
    required String reason,
    String? bearerToken,
  }) async {
    final token = bearerToken ?? _readBearer(ref);
    if (token == null || token.isEmpty || state.isSubmitting) return false;
    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      final app = await _repo.submitOwnerApplication(
        bearerToken: token,
        plannedStallName: plannedStallName,
        plannedLocation: plannedLocation,
        reason: reason,
      );
      state = state.copyWith(
        isSubmitting: false,
        data: app,
        errorMessage: null,
      );
      return true;
    } on KcApiException catch (error) {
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

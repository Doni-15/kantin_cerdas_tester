import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';
import 'package:kantin_cerdas/features/customer/application/checkout_attempt_store_provider.dart';
import 'package:kantin_cerdas/features/customer/application/customer_cart_controller.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/checkout_attempt_store.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';

/// Controller checkout idempotent yang menjaga `attempt_id` stabil per
/// `draft_version` keranjang agar double-tap, timeout, atau retry jaringan
/// tidak pernah membuat pesanan ganda.
class CustomerCheckoutController extends Notifier<CustomerCheckoutState> {
  int? _inFlightEpoch;

  @override
  CustomerCheckoutState build() {
    _inFlightEpoch = null;
    return const CustomerCheckoutState();
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  void setOffline(bool offline) {
    state = state.copyWith(isOffline: offline);
  }

  Future<void> restorePending() async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (_inFlightEpoch == epoch.current || epoch.isTerminating) return;
    final capturedEpoch = epoch.current;
    final operationRef = ref;
    _inFlightEpoch = capturedEpoch;
    state = state.copyWith(
      isRecovering: true,
      errorMessage: null,
      requiresPriceConfirmation: false,
    );
    try {
      final saved = await ref.read(checkoutAttemptStoreProvider).read();
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      state = state.copyWith(activeAttempt: saved, isUncertain: saved != null);
    } catch (_) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      state = state.copyWith(
        errorMessage: 'Upaya checkout tersimpan belum dapat dibaca. Coba lagi.',
      );
    } finally {
      if (isAuthEpochActive(operationRef, capturedEpoch) &&
          _inFlightEpoch == capturedEpoch) {
        _inFlightEpoch = null;
      }
      if (isAuthEpochActive(operationRef, capturedEpoch)) {
        state = state.copyWith(isRecovering: false);
      }
    }
  }

  bool _canSubmitCart(CustomerCartDto candidate) {
    final cart = ref.read(customerCartControllerProvider);
    return ref.read(customerCartControllerProvider.notifier).canCheckout &&
        cart.cart.draftVersion == candidate.draftVersion;
  }

  Future<CustomerOrderDetailDto?> submitCheckout({
    required CustomerCartDto cart,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (_inFlightEpoch == epoch.current ||
        epoch.isTerminating ||
        !_canSubmitCart(cart) ||
        state.isUncertain ||
        state.isOffline ||
        !cart.canCheckout ||
        cart.isEmpty) {
      return null;
    }
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    final operationRef = ref;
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
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      if (!_canSubmitCart(cart) || state.isOffline) {
        state = state.copyWith(isSubmitting: false);
        return null;
      }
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
        if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
        if (attempt.cartVersion != cart.draftVersion) {
          throw KcApiException.invalidResponse();
        }
        await store.write(attempt);
        if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
        state = state.copyWith(activeAttempt: attempt);
      }

      if (!_canSubmitCart(cart) || state.isOffline) {
        state = state.copyWith(
          isSubmitting: false,
          isUncertain: true,
          errorMessage:
              'Keranjang berubah sebelum pesanan dikirim. Periksa upaya tersimpan.',
        );
        return null;
      }
      final result = await _repo.submitCheckout(
        bearerToken: token,
        attemptId: attempt.attemptId,
        expectedVersion: cart.draftVersion,
      );

      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      return await _completeCheckout(
        order: result.order,
        attempt: attempt,
        store: store,
        token: token,
        capturedEpoch: capturedEpoch,
        operationRef: operationRef,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      if (error.isNetworkError ||
          error.isTimeout ||
          error.statusCode == 408 ||
          error.statusCode >= 500) {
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
        try {
          await ref.read(checkoutAttemptStoreProvider).clear();
        } catch (_) {
          if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
          state = state.copyWith(
            isSubmitting: false,
            isUncertain: state.activeAttempt != null,
            errorMessage:
                'Upaya checkout tersimpan belum dapat dibersihkan. Coba lagi.',
          );
          return null;
        }
        if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
        await ref
            .read(customerCartControllerProvider.notifier)
            .loadCart(bearerToken: token);
        if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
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
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      state = state.copyWith(
        isSubmitting: false,
        isUncertain: state.activeAttempt != null,
        errorMessage:
            'Upaya checkout belum dapat diselesaikan. Periksa hasil upaya checkout terlebih dahulu.',
      );
      return null;
    } finally {
      if (isAuthEpochActive(operationRef, capturedEpoch) &&
          _inFlightEpoch == capturedEpoch) {
        _inFlightEpoch = null;
      }
    }
  }

  Future<CustomerOrderDetailDto?> _completeCheckout({
    required CustomerOrderDetailDto order,
    required CheckoutAttemptDto attempt,
    required CheckoutAttemptStore store,
    required String token,
    required int capturedEpoch,
    required Ref operationRef,
  }) async {
    // Confirmed commit advances the server's version even when data was lost
    // before replay. Fence old reads before waiting on storage.
    unawaited(
      ref
          .read(customerCartControllerProvider.notifier)
          .refreshAfterCheckout(
            submittedVersion: attempt.cartVersion,
            bearerToken: token,
          ),
    );
    var removed = false;
    try {
      await store.clear();
      removed = true;
    } catch (_) {
      // The confirmed order can still be retrieved by its ID.
    }
    if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
    state = state.copyWith(
      isSubmitting: false,
      isRecovering: false,
      isUncertain: false,
      activeAttempt: removed ? null : attempt,
      completedOrder: order,
      errorMessage: null,
    );
    return order;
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
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;

    final capturedEpoch = epoch.current;
    final operationRef = ref;
    _inFlightEpoch = capturedEpoch;
    state = state.copyWith(isRecovering: true, errorMessage: null);
    try {
      final store = ref.read(checkoutAttemptStoreProvider);
      Future<CheckoutAttemptLookupDto> lookupAttempt() => _repo
          .getOrderByAttempt(bearerToken: token, attemptId: attempt.attemptId);

      var lookup = await lookupAttempt();
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      bool validPending() =>
          lookup.attemptId == attempt.attemptId && lookup.status == 'pending';

      if (!lookup.isCommitted || lookup.order == null) {
        if (!validPending()) throw KcApiException.invalidResponse();
        final refreshed = await ref
            .read(customerCartControllerProvider.notifier)
            .refreshForAttemptReview(bearerToken: token);
        if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
        final cart = ref.read(customerCartControllerProvider);
        final cartVerified =
            refreshed &&
            cart.hasLoaded &&
            !cart.isLoading &&
            !cart.hasPendingSync &&
            !cart.isMutating &&
            cart.errorMessage == null &&
            cart.syncReviewMessage == null;
        if (!cartVerified) {
          state = state.copyWith(
            isRecovering: false,
            errorMessage: 'Keranjang terbaru belum dapat diperiksa. Coba lagi.',
          );
          return null;
        }

        if (cart.cart.draftVersion > attempt.cartVersion) {
          // Checkout atomically commits the attempt and increments the cart
          // version. Resolve a commit between the first lookup and cart read.
          lookup = await lookupAttempt();
          if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
          if (validPending()) {
            await store.clear();
            if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
            state = state.copyWith(activeAttempt: null);
          }
        }
      }
      if (lookup.attemptId != attempt.attemptId) {
        throw KcApiException.invalidResponse();
      }
      if (lookup.isCommitted && lookup.order != null) {
        return await _completeCheckout(
          order: lookup.order!,
          attempt: attempt,
          store: store,
          token: token,
          capturedEpoch: capturedEpoch,
          operationRef: operationRef,
        );
      }
      if (!validPending()) throw KcApiException.invalidResponse();
      state = state.copyWith(
        isRecovering: false,
        isUncertain: false,
        errorMessage: state.activeAttempt == null
            ? 'Keranjang telah berubah. Tinjau kembali sebelum mengirim pesanan.'
            : 'Pesanan belum tercatat di server. Kamu dapat mencoba kirim ulang dengan ID yang sama secara aman.',
      );
      return null;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      state = state.copyWith(
        isRecovering: false,
        errorMessage: error.safeUserMessage,
      );
      return null;
    } catch (_) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      state = state.copyWith(
        isRecovering: false,
        errorMessage: 'Belum dapat memeriksa hasil pesanan. Coba lagi.',
      );
      return null;
    } finally {
      if (isAuthEpochActive(operationRef, capturedEpoch) &&
          _inFlightEpoch == capturedEpoch) {
        _inFlightEpoch = null;
      }
    }
  }
}

final customerCheckoutControllerProvider =
    NotifierProvider<CustomerCheckoutController, CustomerCheckoutState>(
      CustomerCheckoutController.new,
    );

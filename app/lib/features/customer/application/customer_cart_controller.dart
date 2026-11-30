import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_session_access.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';

/// Durasi debounce sinkronisasi stepper keranjang optimistic (~350ms).
/// Dapat di-override pada pengujian agar deterministik.
final customerCartSyncDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 350),
);

class _PendingMenuSync {
  _PendingMenuSync({
    required this.stall,
    required this.menu,
    required this.desiredQty,
    this.bearerToken,
    this.suspended = false,
  });

  final CatalogStallDto stall;
  final CatalogMenuItemDto menu;
  int desiredQty;
  String? bearerToken;
  Timer? timer;
  bool suspended;
}

class _PendingItemSync {
  _PendingItemSync({
    required this.itemId,
    required this.menuId,
    required this.desiredQty,
    this.bearerToken,
    this.suspended = false,
  });

  final String itemId;
  final String menuId;
  int desiredQty;
  String? bearerToken;
  Timer? timer;
  bool suspended;
}

class CustomerCartController extends Notifier<CustomerCartState> {
  DateTime? _lastLoadedAt;
  CustomerCartDto _serverCart = const CustomerCartDto(draftVersion: 0);
  int _requestSequence = 0;
  int _acceptedRequest = 0;
  int _latestLoadRequest = 0;
  int _minimumServerVersion = 0;
  int _directWrites = 0;
  bool _isReplacingStall = false;
  int _pendingIntentGeneration = 0;
  final Map<String, _PendingMenuSync> _pendingSyncs = {};
  final Map<String, Future<void>> _inFlightSyncs = {};
  final Map<String, _PendingItemSync> _pendingItemSyncs = {};
  final Map<String, Future<void>> _inFlightItemSyncs = {};

  @override
  CustomerCartState build() {
    _cancelAllPendingSyncs();
    _lastLoadedAt = null;
    _serverCart = const CustomerCartDto(draftVersion: 0);
    _requestSequence = 0;
    _acceptedRequest = 0;
    _latestLoadRequest = 0;
    _minimumServerVersion = 0;
    _directWrites = 0;
    _isReplacingStall = false;
    _pendingIntentGeneration = 0;
    ref.onDispose(_cancelAllPendingSyncs);
    return const CustomerCartState();
  }

  CustomerRepository get _repo => ref.read(customerRepositoryProvider);
  Duration get _debounceDuration => ref.read(customerCartSyncDebounceProvider);

  bool get hasPendingSyncs =>
      _pendingSyncs.isNotEmpty ||
      _inFlightSyncs.isNotEmpty ||
      _pendingItemSyncs.isNotEmpty ||
      _inFlightItemSyncs.isNotEmpty;

  bool get _hasSyncsToSend =>
      _inFlightSyncs.isNotEmpty ||
      _inFlightItemSyncs.isNotEmpty ||
      _pendingSyncs.values.any((entry) => !entry.suspended) ||
      _pendingItemSyncs.values.any((entry) => !entry.suspended);

  bool get _hasSuspendedSyncs =>
      _pendingSyncs.values.any((entry) => entry.suspended) ||
      _pendingItemSyncs.values.any((entry) => entry.suspended);

  bool _hasSuspendedSyncForMenu(String menuId) =>
      _pendingSyncs[menuId]?.suspended == true ||
      _pendingItemSyncs.values.any(
        (entry) => entry.menuId == menuId && entry.suspended,
      );

  void _suspendSyncsForMenu(String menuId) {
    final menu = _pendingSyncs[menuId];
    if (menu != null) {
      menu.timer?.cancel();
      menu.timer = null;
      menu.suspended = true;
    }
    for (final item in _pendingItemSyncs.values) {
      if (item.menuId != menuId) continue;
      item.timer?.cancel();
      item.timer = null;
      item.suspended = true;
    }
  }

  bool get canCheckout =>
      state.hasLoaded &&
      !state.isLoading &&
      state.errorMessage == null &&
      state.syncReviewMessage == null &&
      !hasPendingSyncs &&
      _directWrites == 0 &&
      !_isReplacingStall &&
      state.cart.canCheckout &&
      !state.cart.isEmpty;

  bool _acceptServerCart(CustomerCartDto cart, int requestSequence) {
    if (cart.draftVersion < _minimumServerVersion ||
        cart.draftVersion < _serverCart.draftVersion ||
        (cart.draftVersion == _serverCart.draftVersion &&
            requestSequence < _acceptedRequest)) {
      return false;
    }
    _serverCart = cart;
    _acceptedRequest = requestSequence;
    _lastLoadedAt = DateTime.now();
    return true;
  }

  bool _hasUncertainOutcome(Object error) =>
      error is! KcApiException ||
      error.isNetworkError ||
      error.isTimeout ||
      error.statusCode == 408 ||
      error.statusCode >= 500 ||
      error.code == 'INVALID_RESPONSE';

  void _requireSyncReview(String message, {Object? error}) {
    final review = _hasSuspendedSyncs
        ? 'Perubahan jumlah ditahan. Muat ulang keranjang untuk meninjau isi '
              'server, lalu atur kembali jumlah jika perlu.'
        : error != null && _hasUncertainOutcome(error)
        ? 'Hasil perubahan belum pasti. Muat ulang keranjang dan periksa isinya.'
        : message;
    state = state.copyWith(
      syncReviewMessage: review,
      syncErrorId: state.syncErrorId + 1,
      syncErrorMessage: message,
    );
  }

  void _cancelAllPendingSyncs() {
    for (final entry in _pendingSyncs.values) {
      entry.timer?.cancel();
      entry.timer = null;
    }
    _pendingSyncs.clear();
    _inFlightSyncs.clear();
    for (final entry in _pendingItemSyncs.values) {
      entry.timer?.cancel();
      entry.timer = null;
    }
    _pendingItemSyncs.clear();
    _inFlightItemSyncs.clear();
  }

  CustomerCartDto _projectCurrentCart() =>
      _projectCart(_serverCart, _pendingSyncs, _pendingItemSyncs);

  CustomerCartDto _projectCart(
    CustomerCartDto base,
    Map<String, _PendingMenuSync> pending, [
    Map<String, _PendingItemSync> pendingItems = const {},
  ]) {
    if (pending.isEmpty && pendingItems.isEmpty) return base;

    final working = List<CustomerCartItemDto>.from(base.items);
    CatalogStallDto? stall = base.stall;

    // 1. Terapkan perubahan optimistic per-itemId (dari CartPage) secara presisi.
    for (final entry in pendingItems.values) {
      final index = working.indexWhere((item) => item.id == entry.itemId);
      if (index < 0) continue;
      if (entry.desiredQty <= 0) {
        working.removeAt(index);
      } else {
        final existing = working[index];
        working[index] = CustomerCartItemDto(
          id: existing.id,
          menuItemId: existing.menuItemId,
          menuName: existing.menuName,
          categoryName: existing.categoryName,
          quantity: entry.desiredQty,
          seenUnitPrice: existing.seenUnitPrice,
          currentUnitPrice: existing.currentUnitPrice,
          lineTotal: existing.currentUnitPrice * entry.desiredQty,
          itemNote: existing.itemNote,
          isAvailable: existing.isAvailable,
          isArchived: existing.isArchived,
          isListed: existing.isListed,
          priceChanged: existing.priceChanged,
          hasPhoto: existing.hasPhoto,
        );
      }
    }

    // 2. Terapkan perubahan optimistic per-menuId (dari StallDetailPage).
    for (final entry in pending.values) {
      if (stall != null && stall.id != entry.stall.id) {
        continue;
      }
      stall ??= entry.stall;

      var currentForMenu = 0;
      for (final item in working) {
        if (item.menuItemId == entry.menu.id) {
          currentForMenu += item.quantity;
        }
      }

      final diff = entry.desiredQty - currentForMenu;
      if (diff > 0) {
        final plainIndex = working.indexWhere(
          (item) =>
              item.menuItemId == entry.menu.id &&
              (item.itemNote == null || item.itemNote!.trim().isEmpty),
        );
        if (plainIndex >= 0) {
          final existing = working[plainIndex];
          final nextQty = existing.quantity + diff;
          working[plainIndex] = CustomerCartItemDto(
            id: existing.id,
            menuItemId: existing.menuItemId,
            menuName: existing.menuName,
            categoryName: existing.categoryName,
            quantity: nextQty,
            seenUnitPrice: existing.seenUnitPrice,
            currentUnitPrice: existing.currentUnitPrice,
            lineTotal: existing.currentUnitPrice * nextQty,
            itemNote: existing.itemNote,
            isAvailable: existing.isAvailable,
            isArchived: existing.isArchived,
            isListed: existing.isListed,
            priceChanged: existing.priceChanged,
            hasPhoto: existing.hasPhoto,
          );
        } else {
          working.add(
            CustomerCartItemDto(
              id: 'optimistic:${entry.menu.id}',
              menuItemId: entry.menu.id,
              menuName: entry.menu.name,
              categoryName: entry.menu.categoryName,
              quantity: diff,
              seenUnitPrice: entry.menu.price,
              currentUnitPrice: entry.menu.price,
              lineTotal: entry.menu.price * diff,
              isAvailable: entry.menu.isAvailable,
              isArchived: false,
              isListed: entry.menu.isListed,
              priceChanged: false,
              hasPhoto: entry.menu.hasPhoto,
            ),
          );
        }
      } else if (diff < 0) {
        var remaining = -diff;
        // Kurangi baris tanpa catatan terlebih dahulu.
        final plainIndex = working.indexWhere(
          (item) =>
              item.menuItemId == entry.menu.id &&
              (item.itemNote == null || item.itemNote!.trim().isEmpty),
        );
        if (plainIndex >= 0 && remaining > 0) {
          final existing = working[plainIndex];
          if (existing.quantity <= remaining) {
            remaining -= existing.quantity;
            working.removeAt(plainIndex);
          } else {
            final nextQty = existing.quantity - remaining;
            remaining = 0;
            working[plainIndex] = CustomerCartItemDto(
              id: existing.id,
              menuItemId: existing.menuItemId,
              menuName: existing.menuName,
              categoryName: existing.categoryName,
              quantity: nextQty,
              seenUnitPrice: existing.seenUnitPrice,
              currentUnitPrice: existing.currentUnitPrice,
              lineTotal: existing.currentUnitPrice * nextQty,
              itemNote: existing.itemNote,
              isAvailable: existing.isAvailable,
              isArchived: existing.isArchived,
              isListed: existing.isListed,
              priceChanged: existing.priceChanged,
              hasPhoto: existing.hasPhoto,
            );
          }
        }
        // Jika masih ada sisa pengurangan, kurangi dari baris terakhir menu ini.
        for (var i = working.length - 1; i >= 0 && remaining > 0; i--) {
          final existing = working[i];
          if (existing.menuItemId != entry.menu.id) continue;
          if (existing.quantity <= remaining) {
            remaining -= existing.quantity;
            working.removeAt(i);
          } else {
            final nextQty = existing.quantity - remaining;
            remaining = 0;
            working[i] = CustomerCartItemDto(
              id: existing.id,
              menuItemId: existing.menuItemId,
              menuName: existing.menuName,
              categoryName: existing.categoryName,
              quantity: nextQty,
              seenUnitPrice: existing.seenUnitPrice,
              currentUnitPrice: existing.currentUnitPrice,
              lineTotal: existing.currentUnitPrice * nextQty,
              itemNote: existing.itemNote,
              isAvailable: existing.isAvailable,
              isArchived: existing.isArchived,
              isListed: existing.isListed,
              priceChanged: existing.priceChanged,
              hasPhoto: existing.hasPhoto,
            );
          }
        }
      }
    }

    if (working.isEmpty) {
      return CustomerCartDto(draftVersion: base.draftVersion);
    }

    var itemCount = 0;
    var subtotal = 0;
    var seenSubtotal = 0;
    for (final item in working) {
      itemCount += item.quantity;
      subtotal += item.lineTotal;
      seenSubtotal += item.seenUnitPrice * item.quantity;
    }

    return CustomerCartDto(
      stall: stall,
      draftVersion: base.draftVersion,
      generalNote: base.generalNote,
      items: working,
      itemCount: itemCount,
      seenSubtotal: seenSubtotal,
      subtotal: subtotal,
      blockers: base.blockers,
      // Checkout wajib 100% server-authoritative setelah seluruh sync selesai.
      canCheckout: false,
    );
  }

  /// Memperbarui kuantitas menu secara instan (optimistic) pada kantin yang
  /// sama dan menggabungkan ketukan cepat (*debounce* ~350ms) sebelum mengirim
  /// sinkronisasi akhir ke backend.
  ///
  /// Menjaga guard `ORDER-009`: jika keranjang sedang berisi kantin lain,
  /// mengembalikan `CartAddStatus.requiresReplaceConfirmation` TANPA mengubah
  /// state lokal.
  CartAddOutcome adjustMenuQuantityOptimistic({
    required CatalogStallDto stall,
    required CatalogMenuItemDto menu,
    required int delta,
    String? bearerToken,
  }) {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || _isReplacingStall) {
      return const CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: 'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
    }

    // Guard ORDER-009 sebelum mengubah state lokal.
    if (delta > 0 &&
        !state.cart.isEmpty &&
        state.cart.stall != null &&
        state.cart.stall!.id != stall.id) {
      return const CartAddOutcome(
        status: CartAddStatus.requiresReplaceConfirmation,
      );
    }

    final sameStall =
        !state.cart.isEmpty &&
        state.cart.stall != null &&
        state.cart.stall!.id == stall.id;
    final currentQty = sameStall ? state.cart.quantityForMenu(menu.id) : 0;
    final nextQty = (currentQty + delta).clamp(0, 99);
    if (nextQty == currentQty) {
      return const CartAddOutcome(status: CartAddStatus.added);
    }

    final existing = _pendingSyncs[menu.id];
    existing?.timer?.cancel();
    final entry = _PendingMenuSync(
      stall: stall,
      menu: menu,
      desiredQty: nextQty,
      bearerToken: bearerToken ?? existing?.bearerToken,
      suspended: _hasSuspendedSyncForMenu(menu.id),
    );
    _pendingSyncs[menu.id] = entry;
    _pendingIntentGeneration++;

    if (!entry.suspended && !_inFlightSyncs.containsKey(menu.id)) {
      entry.timer = Timer(_debounceDuration, () {
        unawaited(_flushMenu(menu.id));
      });
    }

    state = state.copyWith(
      cart: _projectCurrentCart(),
      hasLoaded: true,
      hasPendingSync: hasPendingSyncs,
      errorMessage: null,
    );
    return const CartAddOutcome(status: CartAddStatus.added);
  }

  /// Memperbarui kuantitas satu baris item keranjang (`item.id`) secara instan
  /// (optimistic) di `CartPage` dan menggabungkan ketukan cepat (~350ms) agar
  /// mendukung multi-baris dengan catatan berbeda secara presisi.
  void adjustCartItemQuantityOptimistic({
    required String itemId,
    required int delta,
    String? bearerToken,
  }) {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || _isReplacingStall) return;
    if (itemId.isEmpty || itemId.startsWith('optimistic:')) return;

    CustomerCartItemDto? currentItem;
    for (final item in state.cart.items) {
      if (item.id == itemId) {
        currentItem = item;
        break;
      }
    }
    if (currentItem == null) return;
    if (delta > 0 && currentItem.isUnavailableOrArchived) return;

    final nextQty = (currentItem.quantity + delta).clamp(0, 99);
    if (nextQty == currentItem.quantity) return;

    final existing = _pendingItemSyncs[itemId];
    existing?.timer?.cancel();
    final menuId = currentItem.menuItemId;
    final entry = _PendingItemSync(
      itemId: itemId,
      menuId: menuId,
      desiredQty: nextQty,
      bearerToken: bearerToken ?? existing?.bearerToken,
      suspended: _hasSuspendedSyncForMenu(menuId),
    );
    final menuIntent = _pendingSyncs[menuId];
    if (entry.suspended && menuIntent?.suspended == true) {
      // Preserve the later per-row edit in the total projected by StallDetail.
      menuIntent!.desiredQty =
          state.cart.quantityForMenu(menuId) + nextQty - currentItem.quantity;
    }
    _pendingItemSyncs[itemId] = entry;
    _pendingIntentGeneration++;

    if (!entry.suspended && !_inFlightItemSyncs.containsKey(itemId)) {
      entry.timer = Timer(_debounceDuration, () {
        unawaited(_flushItem(itemId));
      });
    }

    state = state.copyWith(
      cart: _projectCurrentCart(),
      hasLoaded: true,
      hasPendingSync: hasPendingSyncs,
      errorMessage: null,
    );
  }

  /// Segera menyelesaikan seluruh sinkronisasi optimistic yang tertunda
  /// (misal tepat sebelum membuka halaman Keranjang / Checkout).
  Future<bool> flushPendingSyncs({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    final capturedEpoch = epoch.current;
    final operationRef = ref;
    if (!isAuthEpochActive(operationRef, capturedEpoch)) return false;
    final initialFailure = state.syncErrorId;
    final menuKeys = <String>{..._pendingSyncs.keys, ..._inFlightSyncs.keys};
    for (final menuId in menuKeys) {
      final pending = _pendingSyncs[menuId];
      pending?.timer?.cancel();
      if (bearerToken != null) pending?.bearerToken = bearerToken;
      await _flushMenu(menuId, immediate: true);
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return false;
    }

    final itemKeys = <String>{
      ..._pendingItemSyncs.keys,
      ..._inFlightItemSyncs.keys,
    };
    for (final itemId in itemKeys) {
      final pending = _pendingItemSyncs[itemId];
      pending?.timer?.cancel();
      if (bearerToken != null) pending?.bearerToken = bearerToken;
      await _flushItem(itemId, immediate: true);
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return false;
    }

    return !hasPendingSyncs &&
        state.syncErrorId == initialFailure &&
        state.syncReviewMessage == null;
  }

  Future<void> _flushItem(String itemId, {bool immediate = false}) async {
    final capturedEpoch = ref.read(kcSessionEpochProvider).current;
    final operationRef = ref;
    if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
    final existingInFlight = _inFlightItemSyncs[itemId];
    if (existingInFlight != null) {
      await existingInFlight;
      if (!isAuthEpochActive(operationRef, capturedEpoch) ||
          !immediate ||
          !_pendingItemSyncs.containsKey(itemId)) {
        return;
      }
      // Another flush may already have taken the queued edit.
      if (_inFlightItemSyncs.containsKey(itemId)) return;
    }

    final task = _runItemSync(itemId);
    _inFlightItemSyncs[itemId] = task;
    try {
      await task;
    } finally {
      if (identical(_inFlightItemSyncs[itemId], task)) {
        _inFlightItemSyncs.remove(itemId);
      }
      if (isAuthEpochActive(operationRef, capturedEpoch)) {
        state = state.copyWith(hasPendingSync: hasPendingSyncs);
      }
    }
  }

  Future<void> _runItemSync(String itemId) async {
    if (!ref.mounted) return;
    final entry = _pendingItemSyncs[itemId];
    if (entry == null || entry.suspended) return;
    entry.timer?.cancel();
    entry.timer = null;
    if (_hasSuspendedSyncForMenu(entry.menuId)) {
      entry.suspended = true;
      return;
    }

    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) {
      _pendingItemSyncs.remove(itemId);
      return;
    }
    final token = entry.bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) {
      _rollbackItemSync(
        itemId,
        'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
      return;
    }

    final capturedEpoch = epoch.current;
    final operationRef = ref;
    final targetQty = entry.desiredQty;
    CustomerCartItemDto? serverItem;
    for (final item in _serverCart.items) {
      if (item.id == itemId) {
        serverItem = item;
        break;
      }
    }
    final serverQty = serverItem?.quantity ?? 0;

    if (targetQty == serverQty) {
      if (_pendingItemSyncs[itemId]?.desiredQty == targetQty) {
        _pendingItemSyncs.remove(itemId);
      }
      state = state.copyWith(
        cart: _projectCurrentCart(),
        hasLoaded: true,
        hasPendingSync: hasPendingSyncs,
        errorMessage: null,
      );
      return;
    }

    final requestSequence = ++_requestSequence;
    try {
      final updated = targetQty <= 0
          ? await _repo.deleteCartItem(bearerToken: token, itemId: itemId)
          : await _repo.updateCartItem(
              bearerToken: token,
              itemId: itemId,
              quantity: targetQty,
            );
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;

      _acceptServerCart(updated, requestSequence);

      final latest = _pendingItemSyncs[itemId];
      if (latest?.suspended == true) {
        state = state.copyWith(cart: _projectCurrentCart());
        return;
      }
      var settledQty = 0;
      for (final item in _serverCart.items) {
        if (item.id == itemId) {
          settledQty = item.quantity;
          break;
        }
      }
      if (latest == null ||
          identical(latest, entry) ||
          latest.desiredQty == settledQty) {
        if (identical(latest, entry) && latest!.desiredQty != settledQty) {
          _requireSyncReview(
            'Jumlah item di server berubah. Muat ulang keranjang.',
          );
        }
        _pendingItemSyncs.remove(itemId);
        state = state.copyWith(
          cart: _projectCurrentCart(),
          hasLoaded: true,
          hasPendingSync: hasPendingSyncs,
          errorMessage: null,
        );
        return;
      }

      state = state.copyWith(
        cart: _projectCurrentCart(),
        hasLoaded: true,
        hasPendingSync: true,
        errorMessage: null,
      );
      latest.timer?.cancel();
      latest.timer = Timer(_debounceDuration, () {
        unawaited(_flushItem(itemId));
      });
      return;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _rollbackItemSync(
        itemId,
        error.safeUserMessage,
        error: error,
        failedEntry: entry,
      );
      return;
    } catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _rollbackItemSync(
        itemId,
        'Gagal menyinkronkan keranjang. Perubahan dikembalikan.',
        error: error,
        failedEntry: entry,
      );
      return;
    }
  }

  void _rollbackItemSync(
    String itemId,
    String message, {
    Object? error,
    _PendingItemSync? failedEntry,
  }) {
    final latest = _pendingItemSyncs[itemId];
    final uncertainty = error != null && _hasUncertainOutcome(error);
    if (failedEntry == null || identical(latest, failedEntry)) {
      _pendingItemSyncs.remove(itemId)?.timer?.cancel();
    } else if (latest != null) {
      latest.timer?.cancel();
      latest.timer = null;
      if (uncertainty) {
        latest.suspended = true;
      } else if (!latest.suspended) {
        latest.timer = Timer(
          _debounceDuration,
          () => unawaited(_flushItem(itemId)),
        );
      }
    }
    final affectedMenu = failedEntry?.menuId ?? latest?.menuId;
    if (uncertainty && affectedMenu != null) {
      _suspendSyncsForMenu(affectedMenu);
    }
    _requireSyncReview(message, error: error);
    state = state.copyWith(
      cart: _projectCurrentCart(),
      hasPendingSync: hasPendingSyncs,
      errorMessage: message,
    );
  }

  Future<void> _flushMenu(String menuId, {bool immediate = false}) async {
    final capturedEpoch = ref.read(kcSessionEpochProvider).current;
    final operationRef = ref;
    if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
    final existingInFlight = _inFlightSyncs[menuId];
    if (existingInFlight != null) {
      await existingInFlight;
      if (!isAuthEpochActive(operationRef, capturedEpoch) ||
          !immediate ||
          !_pendingSyncs.containsKey(menuId)) {
        return;
      }
      // Another flush may already have taken the queued edit.
      if (_inFlightSyncs.containsKey(menuId)) return;
    }

    final task = _runMenuSync(menuId);
    _inFlightSyncs[menuId] = task;
    try {
      await task;
    } finally {
      if (identical(_inFlightSyncs[menuId], task)) {
        _inFlightSyncs.remove(menuId);
      }
      if (isAuthEpochActive(operationRef, capturedEpoch)) {
        state = state.copyWith(hasPendingSync: hasPendingSyncs);
      }
    }
  }

  Future<void> _runMenuSync(String menuId) async {
    if (!ref.mounted) return;
    final entry = _pendingSyncs[menuId];
    if (entry == null || entry.suspended) return;
    entry.timer?.cancel();
    entry.timer = null;
    if (_hasSuspendedSyncForMenu(menuId)) {
      entry.suspended = true;
      return;
    }

    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating) {
      _pendingSyncs.remove(menuId);
      return;
    }
    final token = entry.bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) {
      _rollbackMenuSync(
        menuId,
        'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
      return;
    }

    final capturedEpoch = epoch.current;
    final operationRef = ref;
    final targetQty = entry.desiredQty;
    final serverQty =
        (!_serverCart.isEmpty && _serverCart.stall?.id == entry.stall.id)
        ? _serverCart.quantityForMenu(menuId)
        : 0;

    if (targetQty == serverQty) {
      if (_pendingSyncs[menuId]?.desiredQty == targetQty) {
        _pendingSyncs.remove(menuId);
      }
      state = state.copyWith(
        cart: _projectCurrentCart(),
        hasLoaded: true,
        hasPendingSync: hasPendingSyncs,
        errorMessage: null,
      );
      return;
    }

    try {
      CustomerCartDto updated = _serverCart;
      if (targetQty > serverQty) {
        final requestSequence = ++_requestSequence;
        final delta = targetQty - serverQty;
        final plainTarget = _serverCart.plainItemForMenu(menuId);
        updated = plainTarget != null
            ? await _repo.updateCartItem(
                bearerToken: token,
                itemId: plainTarget.id,
                quantity: plainTarget.quantity + delta,
              )
            : await _repo.addCartItem(
                bearerToken: token,
                menuItemId: menuId,
                quantity: delta,
                itemNote: null,
                replaceStall: false,
              );
        if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
        _acceptServerCart(updated, requestSequence);
      } else {
        // Kurangi secara bertahap bila ada multi-baris untuk menuId yang sama.
        var remainingRows = updated.items.length;
        while (updated.quantityForMenu(menuId) > targetQty &&
            remainingRows-- > 0) {
          final target = updated.decrementTargetForMenu(menuId);
          if (target == null) break;
          final toReduce = updated.quantityForMenu(menuId) - targetQty;
          final nextItemQty = target.quantity - toReduce;
          final requestSequence = ++_requestSequence;
          updated = nextItemQty <= 0
              ? await _repo.deleteCartItem(
                  bearerToken: token,
                  itemId: target.id,
                )
              : await _repo.updateCartItem(
                  bearerToken: token,
                  itemId: target.id,
                  quantity: nextItemQty,
                );
          if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
          _acceptServerCart(updated, requestSequence);
          updated = _serverCart;
          if (entry.suspended || !identical(_pendingSyncs[menuId], entry)) {
            break;
          }
        }
      }

      final latest = _pendingSyncs[menuId];
      if (latest?.suspended == true) {
        state = state.copyWith(cart: _projectCurrentCart());
        return;
      }
      final settledQty = _serverCart.quantityForMenu(menuId);
      if (latest == null ||
          identical(latest, entry) ||
          latest.desiredQty == settledQty) {
        if (identical(latest, entry) && latest!.desiredQty != settledQty) {
          _requireSyncReview(
            'Jumlah menu di server berubah. Muat ulang keranjang.',
          );
        }
        _pendingSyncs.remove(menuId);
        state = state.copyWith(
          cart: _projectCurrentCart(),
          hasLoaded: true,
          hasPendingSync: hasPendingSyncs,
          errorMessage: null,
        );
        return;
      }

      // User mengetuk lagi saat request in-flight; jaga proyeksi tetap mulus.
      state = state.copyWith(
        cart: _projectCurrentCart(),
        hasLoaded: true,
        hasPendingSync: true,
        errorMessage: null,
      );
      latest.timer?.cancel();
      latest.timer = Timer(_debounceDuration, () {
        unawaited(_flushMenu(menuId));
      });
      return;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _rollbackMenuSync(
        menuId,
        error.safeUserMessage,
        error: error,
        failedEntry: entry,
      );
      if (error.code == 'CART_DIFFERENT_STALL') {
        unawaited(loadCart(bearerToken: token));
      }
      return;
    } catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _rollbackMenuSync(
        menuId,
        'Gagal menyinkronkan keranjang. Perubahan dikembalikan.',
        error: error,
        failedEntry: entry,
      );
      return;
    }
  }

  void _rollbackMenuSync(
    String menuId,
    String message, {
    Object? error,
    _PendingMenuSync? failedEntry,
  }) {
    final latest = _pendingSyncs[menuId];
    final uncertainty = error != null && _hasUncertainOutcome(error);
    if (failedEntry == null || identical(latest, failedEntry)) {
      _pendingSyncs.remove(menuId)?.timer?.cancel();
    } else if (latest != null) {
      latest.timer?.cancel();
      latest.timer = null;
      if (uncertainty) {
        latest.suspended = true;
      } else if (!latest.suspended) {
        latest.timer = Timer(
          _debounceDuration,
          () => unawaited(_flushMenu(menuId)),
        );
      }
    }
    if (uncertainty) _suspendSyncsForMenu(menuId);
    _requireSyncReview(message, error: error);
    state = state.copyWith(
      cart: _projectCurrentCart(),
      hasPendingSync: hasPendingSyncs,
      errorMessage: message,
    );
  }

  Future<void> ensureLoaded({
    Duration staleAfter = const Duration(seconds: 20),
    String? bearerToken,
  }) async {
    final operationRef = ref;
    final capturedEpoch = operationRef.read(kcSessionEpochProvider).current;
    if (hasPendingSyncs) {
      await flushPendingSyncs(bearerToken: bearerToken);
    }
    if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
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
    await _loadCartSnapshot(bearerToken: bearerToken);
  }

  Future<bool> refreshForAttemptReview({required String bearerToken}) =>
      _loadCartSnapshot(bearerToken: bearerToken, flush: false, fresh: true);

  Future<void> reviewAfterSyncFailure() async {
    await _loadCartSnapshot(acknowledgeSyncFailure: true);
  }

  static const _checkoutRefreshMessage =
      'Pesanan diterima. Muat ulang keranjang untuk melihat isi terbaru.';

  Future<void> refreshAfterCheckout({
    required int submittedVersion,
    required String bearerToken,
  }) async {
    if (submittedVersion >= _minimumServerVersion) {
      _minimumServerVersion = submittedVersion + 1;
    }
    if (_serverCart.draftVersion < _minimumServerVersion &&
        state.syncReviewMessage == null) {
      state = state.copyWith(syncReviewMessage: _checkoutRefreshMessage);
    }
    await _loadCartSnapshot(
      bearerToken: bearerToken,
      acknowledgeSyncFailure: true,
      flush: false,
      acknowledgeOnlyCommittedCheckout: true,
    );
  }

  Future<bool> _loadCartSnapshot({
    String? bearerToken,
    bool acknowledgeSyncFailure = false,
    bool fresh = false,
    bool flush = true,
    bool acknowledgeOnlyCommittedCheckout = false,
  }) async {
    final capturedEpoch = ref.read(kcSessionEpochProvider).current;
    final operationRef = ref;
    if (!isAuthEpochActive(operationRef, capturedEpoch)) return false;
    final priorErrors = state.syncErrorId;
    final priorIntents = _pendingIntentGeneration;
    if (flush && _hasSyncsToSend) {
      await flushPendingSyncs(bearerToken: bearerToken);
    }
    if (!isAuthEpochActive(operationRef, capturedEpoch)) return false;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return false;
    final requestSequence = ++_requestSequence;
    _latestLoadRequest = requestSequence;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final cart = await _repo.getCart(
        bearerToken: token,
        fresh: acknowledgeSyncFailure || fresh,
      );
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return false;
      final accepted = _acceptServerCart(cart, requestSequence);
      final isLatestRead = requestSequence == _latestLoadRequest;
      final canAcknowledge =
          acknowledgeSyncFailure &&
          isLatestRead &&
          accepted &&
          priorErrors == state.syncErrorId &&
          priorIntents == _pendingIntentGeneration &&
          !_hasSyncsToSend &&
          _directWrites == 0 &&
          !_isReplacingStall &&
          (!acknowledgeOnlyCommittedCheckout ||
              (!_hasSuspendedSyncs &&
                  state.syncReviewMessage == _checkoutRefreshMessage));
      if (canAcknowledge) {
        // The user chose to review the fresh server cart. A newer edit during
        // the read leaves the paused quantities visible for another review.
        _pendingSyncs.removeWhere((_, entry) => entry.suspended);
        _pendingItemSyncs.removeWhere((_, entry) => entry.suspended);
      }
      state = state.copyWith(
        cart: _projectCurrentCart(),
        isLoading: isLatestRead ? false : state.isLoading,
        hasLoaded: state.hasLoaded || accepted,
        hasPendingSync: hasPendingSyncs,
        syncReviewMessage: canAcknowledge ? null : state.syncReviewMessage,
        errorMessage: isLatestRead ? null : state.errorMessage,
      );
      return accepted && isLatestRead;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch) ||
          requestSequence != _latestLoadRequest) {
        return false;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: requestSequence < _acceptedRequest
            ? state.errorMessage
            : error.safeUserMessage,
      );
    } catch (_) {
      if (!isAuthEpochActive(operationRef, capturedEpoch) ||
          requestSequence != _latestLoadRequest) {
        return false;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: requestSequence < _acceptedRequest
            ? state.errorMessage
            : 'Gagal memuat keranjang. Coba lagi.',
      );
    }
    return false;
  }

  Set<String> _withMutatingMenu(String? menuItemId) {
    _directWrites++;
    _pendingIntentGeneration++;
    if (menuItemId == null || menuItemId.isEmpty) return state.mutatingMenuIds;
    return {...state.mutatingMenuIds, menuItemId};
  }

  Set<String> _withoutMutatingMenu(String? menuItemId) {
    _directWrites--;
    if (menuItemId == null || menuItemId.isEmpty) return state.mutatingMenuIds;
    return {...state.mutatingMenuIds}..remove(menuItemId);
  }

  Future<CartAddOutcome> addItem({
    required String menuItemId,
    int quantity = 1,
    String? itemNote,
    bool replaceStall = false,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || _isReplacingStall) {
      return const CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: 'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
    }
    if (_hasSuspendedSyncForMenu(menuItemId)) {
      return CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: state.syncReviewMessage,
      );
    }
    if (state.mutatingMenuIds.contains(menuItemId)) {
      return const CartAddOutcome(status: CartAddStatus.failed);
    }
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) {
      return const CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: 'Sesi kamu telah berakhir. Silakan masuk kembali.',
      );
    }
    final capturedEpoch = epoch.current;
    final operationRef = ref;
    if (replaceStall) {
      if (_directWrites > 0) {
        return const CartAddOutcome(status: CartAddStatus.failed);
      }
      _isReplacingStall = true;
    }
    if (hasPendingSyncs) {
      final flushed = await flushPendingSyncs(bearerToken: token);
      if (!isAuthEpochActive(operationRef, capturedEpoch)) {
        return const CartAddOutcome(status: CartAddStatus.failed);
      }
      if (_hasSuspendedSyncForMenu(menuItemId)) {
        if (replaceStall) _isReplacingStall = false;
        return CartAddOutcome(
          status: CartAddStatus.failed,
          errorMessage: state.syncReviewMessage,
        );
      }
      if (!replaceStall &&
          (_isReplacingStall || state.mutatingMenuIds.contains(menuItemId))) {
        return const CartAddOutcome(status: CartAddStatus.failed);
      }
      if (replaceStall && !flushed) {
        _isReplacingStall = false;
        return CartAddOutcome(
          status: CartAddStatus.failed,
          errorMessage: state.syncReviewMessage,
        );
      }
    }
    state = state.copyWith(
      isMutating: true,
      mutatingMenuIds: _withMutatingMenu(menuItemId),
      errorMessage: null,
    );
    final requestSequence = ++_requestSequence;
    try {
      final updated = await _repo.addCartItem(
        bearerToken: token,
        menuItemId: menuItemId,
        quantity: quantity,
        itemNote: itemNote,
        replaceStall: replaceStall,
      );
      if (!isAuthEpochActive(operationRef, capturedEpoch)) {
        return const CartAddOutcome(status: CartAddStatus.failed);
      }
      _acceptServerCart(updated, requestSequence);
      if (replaceStall) _isReplacingStall = false;
      final nextMutating = _withoutMutatingMenu(menuItemId);
      state = state.copyWith(
        cart: _projectCurrentCart(),
        hasLoaded: true,
        isMutating: _directWrites > 0 || _isReplacingStall,
        hasPendingSync: hasPendingSyncs,
        mutatingMenuIds: nextMutating,
        errorMessage: null,
      );
      return const CartAddOutcome(status: CartAddStatus.added);
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) {
        return const CartAddOutcome(status: CartAddStatus.failed);
      }
      if (replaceStall) _isReplacingStall = false;
      final nextMutating = _withoutMutatingMenu(menuItemId);
      if (error.code == 'CART_DIFFERENT_STALL') {
        state = state.copyWith(
          isMutating: _directWrites > 0 || _isReplacingStall,
          mutatingMenuIds: nextMutating,
        );
        return CartAddOutcome(
          status: CartAddStatus.requiresReplaceConfirmation,
          errorMessage: error.safeUserMessage,
        );
      }
      _requireSyncReview(error.safeUserMessage, error: error);
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        mutatingMenuIds: nextMutating,
        errorMessage: error.safeUserMessage,
      );
      return CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: error.safeUserMessage,
      );
    } catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) {
        return const CartAddOutcome(status: CartAddStatus.failed);
      }
      const msg = 'Gagal menambahkan menu ke keranjang.';
      _requireSyncReview(msg, error: error);
      if (replaceStall) _isReplacingStall = false;
      final nextMutating = _withoutMutatingMenu(menuItemId);
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        mutatingMenuIds: nextMutating,
        errorMessage: msg,
      );
      return const CartAddOutcome(
        status: CartAddStatus.failed,
        errorMessage: msg,
      );
    }
  }

  Future<String?> incrementMenuItem({
    required String menuItemId,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || _isReplacingStall) return null;
    if (state.mutatingMenuIds.contains(menuItemId)) return null;
    if (_hasSuspendedSyncForMenu(menuItemId)) return state.syncReviewMessage;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;
    final capturedEpoch = epoch.current;
    final operationRef = ref;
    final plainTarget = state.cart.plainItemForMenu(menuItemId);

    state = state.copyWith(
      isMutating: true,
      mutatingMenuIds: _withMutatingMenu(menuItemId),
      errorMessage: null,
    );
    final requestSequence = ++_requestSequence;
    try {
      final updated = plainTarget != null
          ? await _repo.updateCartItem(
              bearerToken: token,
              itemId: plainTarget.id,
              quantity: plainTarget.quantity + 1,
            )
          : await _repo.addCartItem(
              bearerToken: token,
              menuItemId: menuItemId,
              quantity: 1,
              itemNote: null,
              replaceStall: false,
            );
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      _acceptServerCart(updated, requestSequence);
      final nextMutating = _withoutMutatingMenu(menuItemId);
      state = state.copyWith(
        cart: _projectCurrentCart(),
        hasLoaded: true,
        isMutating: _directWrites > 0 || _isReplacingStall,
        hasPendingSync: hasPendingSyncs,
        mutatingMenuIds: nextMutating,
        errorMessage: null,
      );
      return null;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      final nextMutating = _withoutMutatingMenu(menuItemId);
      _requireSyncReview(error.safeUserMessage, error: error);
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        mutatingMenuIds: nextMutating,
        errorMessage: error.safeUserMessage,
      );
      return error.safeUserMessage;
    } catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      const msg = 'Gagal memperbarui jumlah menu.';
      final nextMutating = _withoutMutatingMenu(menuItemId);
      _requireSyncReview(msg, error: error);
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        mutatingMenuIds: nextMutating,
        errorMessage: msg,
      );
      return msg;
    }
  }

  Future<String?> decrementMenuItem({
    required String menuItemId,
    String? bearerToken,
  }) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || _isReplacingStall) return null;
    if (state.mutatingMenuIds.contains(menuItemId)) return null;
    if (_hasSuspendedSyncForMenu(menuItemId)) return state.syncReviewMessage;
    final target = state.cart.decrementTargetForMenu(menuItemId);
    if (target == null) return null;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return null;
    final capturedEpoch = epoch.current;
    final operationRef = ref;

    state = state.copyWith(
      isMutating: true,
      mutatingMenuIds: _withMutatingMenu(menuItemId),
      errorMessage: null,
    );
    final requestSequence = ++_requestSequence;
    try {
      final updated = target.quantity <= 1
          ? await _repo.deleteCartItem(bearerToken: token, itemId: target.id)
          : await _repo.updateCartItem(
              bearerToken: token,
              itemId: target.id,
              quantity: target.quantity - 1,
            );
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      _acceptServerCart(updated, requestSequence);
      final nextMutating = _withoutMutatingMenu(menuItemId);
      state = state.copyWith(
        cart: _projectCurrentCart(),
        hasLoaded: true,
        isMutating: _directWrites > 0 || _isReplacingStall,
        hasPendingSync: hasPendingSyncs,
        mutatingMenuIds: nextMutating,
        errorMessage: null,
      );
      return null;
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      final nextMutating = _withoutMutatingMenu(menuItemId);
      _requireSyncReview(error.safeUserMessage, error: error);
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        mutatingMenuIds: nextMutating,
        errorMessage: error.safeUserMessage,
      );
      return error.safeUserMessage;
    } catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return null;
      const msg = 'Gagal memperbarui jumlah menu.';
      final nextMutating = _withoutMutatingMenu(menuItemId);
      _requireSyncReview(msg, error: error);
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        mutatingMenuIds: nextMutating,
        errorMessage: msg,
      );
      return msg;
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
    if (epoch.isTerminating || _isReplacingStall) return;
    String? menuItemId = _pendingItemSyncs[itemId]?.menuId;
    for (final item in state.cart.items) {
      if (item.id == itemId) {
        menuItemId = item.menuItemId;
        break;
      }
    }
    if (menuItemId != null &&
        (state.mutatingMenuIds.contains(menuItemId) ||
            _hasSuspendedSyncForMenu(menuItemId))) {
      return;
    }
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    final operationRef = ref;
    if (hasPendingSyncs) {
      await flushPendingSyncs(bearerToken: token);
      if (!isAuthEpochActive(operationRef, capturedEpoch) ||
          _isReplacingStall) {
        return;
      }
    }
    if (menuItemId != null &&
        (state.mutatingMenuIds.contains(menuItemId) ||
            _hasSuspendedSyncForMenu(menuItemId))) {
      return;
    }
    var effectiveQuantity = quantity;
    if (includeItemNote) {
      for (final item in state.cart.items) {
        if (item.id == itemId) {
          effectiveQuantity = item.quantity;
          break;
        }
      }
    }
    state = state.copyWith(
      isMutating: true,
      mutatingMenuIds: _withMutatingMenu(menuItemId),
      errorMessage: null,
    );
    final requestSequence = ++_requestSequence;
    try {
      final updated = effectiveQuantity <= 0
          ? await _repo.deleteCartItem(bearerToken: token, itemId: itemId)
          : await _repo.updateCartItem(
              bearerToken: token,
              itemId: itemId,
              quantity: effectiveQuantity,
              itemNote: itemNote,
              includeItemNote: includeItemNote,
            );
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _acceptServerCart(updated, requestSequence);
      final nextMutating = _withoutMutatingMenu(menuItemId);
      state = state.copyWith(
        cart: _projectCurrentCart(),
        hasLoaded: true,
        isMutating: _directWrites > 0 || _isReplacingStall,
        hasPendingSync: hasPendingSyncs,
        mutatingMenuIds: nextMutating,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      final nextMutating = _withoutMutatingMenu(menuItemId);
      _requireSyncReview(error.safeUserMessage, error: error);
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        mutatingMenuIds: nextMutating,
        errorMessage: error.safeUserMessage,
      );
    } catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      final nextMutating = _withoutMutatingMenu(menuItemId);
      _requireSyncReview(
        'Gagal memperbarui keranjang. Coba lagi.',
        error: error,
      );
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        mutatingMenuIds: nextMutating,
        errorMessage: 'Gagal memperbarui keranjang. Coba lagi.',
      );
    }
  }

  Future<void> setGeneralNote(String? note, {String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || _isReplacingStall || state.isMutating) return;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    final operationRef = ref;
    _withMutatingMenu(null);
    state = state.copyWith(isMutating: true, errorMessage: null);
    final requestSequence = ++_requestSequence;
    try {
      final updated = await _repo.setCartNote(
        bearerToken: token,
        generalNote: note,
      );
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _acceptServerCart(updated, requestSequence);
      _withoutMutatingMenu(null);
      state = state.copyWith(
        cart: _projectCurrentCart(),
        isMutating: _directWrites > 0 || _isReplacingStall,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _withoutMutatingMenu(null);
      _requireSyncReview(error.safeUserMessage, error: error);
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        errorMessage: error.safeUserMessage,
      );
    } catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _withoutMutatingMenu(null);
      _requireSyncReview(
        'Gagal menyimpan catatan pesanan. Coba lagi.',
        error: error,
      );
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        errorMessage: 'Gagal menyimpan catatan pesanan. Coba lagi.',
      );
    }
  }

  Future<void> acknowledgePrices({String? bearerToken}) async {
    final epoch = ref.read(kcSessionEpochProvider);
    if (epoch.isTerminating || _isReplacingStall || state.isMutating) return;
    final token = bearerToken ?? readAuthBearer(ref);
    if (token == null || token.isEmpty) return;
    final capturedEpoch = epoch.current;
    final operationRef = ref;
    if (hasPendingSyncs) {
      final flushed = await flushPendingSyncs(bearerToken: token);
      if (!isAuthEpochActive(operationRef, capturedEpoch) ||
          !flushed ||
          _isReplacingStall ||
          state.isMutating) {
        return;
      }
    }
    _withMutatingMenu(null);
    state = state.copyWith(isMutating: true, errorMessage: null);
    final requestSequence = ++_requestSequence;
    try {
      final updated = await _repo.acknowledgeCartPrices(
        bearerToken: token,
        expectedVersion: state.cart.draftVersion,
      );
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _acceptServerCart(updated, requestSequence);
      _withoutMutatingMenu(null);
      state = state.copyWith(
        cart: _projectCurrentCart(),
        isMutating: _directWrites > 0 || _isReplacingStall,
        errorMessage: null,
      );
    } on KcApiException catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _withoutMutatingMenu(null);
      _requireSyncReview(error.safeUserMessage, error: error);
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        errorMessage: error.safeUserMessage,
      );
    } catch (error) {
      if (!isAuthEpochActive(operationRef, capturedEpoch)) return;
      _withoutMutatingMenu(null);
      _requireSyncReview(
        'Gagal menyetujui harga terbaru. Coba lagi.',
        error: error,
      );
      state = state.copyWith(
        isMutating: _directWrites > 0 || _isReplacingStall,
        errorMessage: 'Gagal menyetujui harga terbaru. Coba lagi.',
      );
    }
  }
}

final customerCartControllerProvider =
    NotifierProvider<CustomerCartController, CustomerCartState>(
      CustomerCartController.new,
    );

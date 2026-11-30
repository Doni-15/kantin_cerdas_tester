import 'package:kantin_cerdas/features/customer/data/models/customer_models.dart';

export 'package:kantin_cerdas/core/router/kc_theme_controller.dart';
export 'package:kantin_cerdas/features/customer/data/models/customer_models.dart';

const Object _sentinel = Object();

enum CustomerStallFilter {
  all('Semua'),
  open('Buka'),
  closed('Tutup');

  const CustomerStallFilter(this.label);
  final String label;
}

class CustomerHomeState {
  const CustomerHomeState({
    this.stalls = const [],
    this.filter = CustomerStallFilter.all,
    this.isLoading = false,
    this.hasLoaded = false,
    this.errorMessage,
  });

  final List<CatalogStallDto> stalls;
  final CustomerStallFilter filter;
  final bool isLoading;
  final bool hasLoaded;
  final String? errorMessage;

  List<CatalogStallDto> get filteredStalls => switch (filter) {
    CustomerStallFilter.all => stalls,
    CustomerStallFilter.open => stalls.where((s) => s.isOpen).toList(),
    CustomerStallFilter.closed => stalls.where((s) => !s.isOpen).toList(),
  };

  CustomerHomeState copyWith({
    List<CatalogStallDto>? stalls,
    CustomerStallFilter? filter,
    bool? isLoading,
    bool? hasLoaded,
    Object? errorMessage = _sentinel,
  }) {
    return CustomerHomeState(
      stalls: stalls ?? this.stalls,
      filter: filter ?? this.filter,
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

enum CartAddStatus { added, requiresReplaceConfirmation, failed }

class CartAddOutcome {
  const CartAddOutcome({required this.status, this.errorMessage});

  final CartAddStatus status;
  final String? errorMessage;
}

class CustomerCartState {
  const CustomerCartState({
    this.cart = const CustomerCartDto(),
    this.isLoading = false,
    this.hasLoaded = false,
    this.isMutating = false,
    this.hasPendingSync = false,
    this.mutatingMenuIds = const <String>{},
    this.errorMessage,
    this.syncErrorId = 0,
    this.syncErrorMessage,
    this.syncReviewMessage,
  });

  final CustomerCartDto cart;
  final bool isLoading;
  final bool hasLoaded;
  final bool isMutating;
  final bool hasPendingSync;
  final Set<String> mutatingMenuIds;
  final String? errorMessage;
  final int syncErrorId;
  final String? syncErrorMessage;
  final String? syncReviewMessage;

  CustomerCartState copyWith({
    CustomerCartDto? cart,
    bool? isLoading,
    bool? hasLoaded,
    bool? isMutating,
    bool? hasPendingSync,
    Set<String>? mutatingMenuIds,
    Object? errorMessage = _sentinel,
    int? syncErrorId,
    Object? syncErrorMessage = _sentinel,
    Object? syncReviewMessage = _sentinel,
  }) {
    return CustomerCartState(
      cart: cart ?? this.cart,
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      isMutating: isMutating ?? this.isMutating,
      hasPendingSync: hasPendingSync ?? this.hasPendingSync,
      mutatingMenuIds: mutatingMenuIds ?? this.mutatingMenuIds,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      syncErrorId: syncErrorId ?? this.syncErrorId,
      syncErrorMessage: identical(syncErrorMessage, _sentinel)
          ? this.syncErrorMessage
          : syncErrorMessage as String?,
      syncReviewMessage: identical(syncReviewMessage, _sentinel)
          ? this.syncReviewMessage
          : syncReviewMessage as String?,
    );
  }
}

class CustomerCheckoutState {
  const CustomerCheckoutState({
    this.activeAttempt,
    this.isSubmitting = false,
    this.isRecovering = false,
    this.isUncertain = false,
    this.isOffline = false,
    this.requiresPriceConfirmation = false,
    this.completedOrder,
    this.errorMessage,
  });

  final CheckoutAttemptDto? activeAttempt;
  final bool isSubmitting;
  final bool isRecovering;
  final bool isUncertain;
  final bool isOffline;
  final bool requiresPriceConfirmation;
  final CustomerOrderDetailDto? completedOrder;
  final String? errorMessage;

  CustomerCheckoutState copyWith({
    Object? activeAttempt = _sentinel,
    bool? isSubmitting,
    bool? isRecovering,
    bool? isUncertain,
    bool? isOffline,
    bool? requiresPriceConfirmation,
    Object? completedOrder = _sentinel,
    Object? errorMessage = _sentinel,
  }) {
    return CustomerCheckoutState(
      activeAttempt: identical(activeAttempt, _sentinel)
          ? this.activeAttempt
          : activeAttempt as CheckoutAttemptDto?,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isRecovering: isRecovering ?? this.isRecovering,
      isUncertain: isUncertain ?? this.isUncertain,
      isOffline: isOffline ?? this.isOffline,
      requiresPriceConfirmation:
          requiresPriceConfirmation ?? this.requiresPriceConfirmation,
      completedOrder: identical(completedOrder, _sentinel)
          ? this.completedOrder
          : completedOrder as CustomerOrderDetailDto?,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class CustomerSearchState {
  const CustomerSearchState({
    this.query = '',
    this.stalls = const [],
    this.menus = const [],
    this.isLoading = false,
    this.hasSearched = false,
    this.errorMessage,
  });

  final String query;
  final List<CatalogStallDto> stalls;
  final List<CatalogMenuItemDto> menus;
  final bool isLoading;
  final bool hasSearched;
  final String? errorMessage;

  bool get isEmptyResults =>
      hasSearched && !isLoading && stalls.isEmpty && menus.isEmpty;

  CustomerSearchState copyWith({
    String? query,
    List<CatalogStallDto>? stalls,
    List<CatalogMenuItemDto>? menus,
    bool? isLoading,
    bool? hasSearched,
    Object? errorMessage = _sentinel,
  }) {
    return CustomerSearchState(
      query: query ?? this.query,
      stalls: stalls ?? this.stalls,
      menus: menus ?? this.menus,
      isLoading: isLoading ?? this.isLoading,
      hasSearched: hasSearched ?? this.hasSearched,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class CustomerOrdersState {
  const CustomerOrdersState({
    this.activeOrders = const [],
    this.historyOrders = const [],
    this.isLoadingActive = false,
    this.isLoadingHistory = false,
    this.hasLoadedActive = false,
    this.hasLoadedHistory = false,
    this.cancellingOrderIds = const <String>{},
    this.errorMessage,
  });

  final List<CustomerOrderSummaryDto> activeOrders;
  final List<CustomerOrderSummaryDto> historyOrders;
  final bool isLoadingActive;
  final bool isLoadingHistory;
  final bool hasLoadedActive;
  final bool hasLoadedHistory;
  final Set<String> cancellingOrderIds;
  final String? errorMessage;

  CustomerOrdersState copyWith({
    List<CustomerOrderSummaryDto>? activeOrders,
    List<CustomerOrderSummaryDto>? historyOrders,
    bool? isLoadingActive,
    bool? isLoadingHistory,
    bool? hasLoadedActive,
    bool? hasLoadedHistory,
    Set<String>? cancellingOrderIds,
    Object? errorMessage = _sentinel,
  }) {
    return CustomerOrdersState(
      activeOrders: activeOrders ?? this.activeOrders,
      historyOrders: historyOrders ?? this.historyOrders,
      isLoadingActive: isLoadingActive ?? this.isLoadingActive,
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      hasLoadedActive: hasLoadedActive ?? this.hasLoadedActive,
      hasLoadedHistory: hasLoadedHistory ?? this.hasLoadedHistory,
      cancellingOrderIds: cancellingOrderIds ?? this.cancellingOrderIds,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class CustomerOwnerApplicationState {
  const CustomerOwnerApplicationState({
    this.data,
    this.isLoading = false,
    this.isSubmitting = false,
    this.errorMessage,
  });

  final OwnerApplicationStateDto? data;
  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;

  CustomerOwnerApplicationState copyWith({
    Object? data = _sentinel,
    bool? isLoading,
    bool? isSubmitting,
    Object? errorMessage = _sentinel,
  }) {
    return CustomerOwnerApplicationState(
      data: identical(data, _sentinel)
          ? this.data
          : data as OwnerApplicationStateDto?,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

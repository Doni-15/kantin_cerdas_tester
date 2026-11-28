import 'package:kantin_cerdas/features/owner/data/models/owner_models.dart';

export 'package:kantin_cerdas/features/owner/data/models/owner_models.dart';

const Object _sentinel = Object();

class OwnerDashboardState {
  const OwnerDashboardState({
    this.dashboard,
    this.isLoading = false,
    this.isMutating = false,
    this.errorMessage,
  });

  final OwnerDashboardDto? dashboard;
  final bool isLoading;
  final bool isMutating;
  final String? errorMessage;

  OwnerDashboardState copyWith({
    Object? dashboard = _sentinel,
    bool? isLoading,
    bool? isMutating,
    Object? errorMessage = _sentinel,
  }) {
    return OwnerDashboardState(
      dashboard: identical(dashboard, _sentinel)
          ? this.dashboard
          : dashboard as OwnerDashboardDto?,
      isLoading: isLoading ?? this.isLoading,
      isMutating: isMutating ?? this.isMutating,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class OwnerCategoriesState {
  const OwnerCategoriesState({
    this.items = const [],
    this.isLoading = false,
    this.isMutating = false,
    this.errorMessage,
  });

  final List<OwnerCategoryDto> items;
  final bool isLoading;
  final bool isMutating;
  final String? errorMessage;

  OwnerCategoriesState copyWith({
    List<OwnerCategoryDto>? items,
    bool? isLoading,
    bool? isMutating,
    Object? errorMessage = _sentinel,
  }) {
    return OwnerCategoriesState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isMutating: isMutating ?? this.isMutating,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class OwnerMenusState {
  const OwnerMenusState({
    this.activeMenus = const [],
    this.archivedMenus = const [],
    this.isLoading = false,
    this.isMutating = false,
    this.errorMessage,
  });

  final List<OwnerMenuDto> activeMenus;
  final List<OwnerMenuDto> archivedMenus;
  final bool isLoading;
  final bool isMutating;
  final String? errorMessage;

  OwnerMenusState copyWith({
    List<OwnerMenuDto>? activeMenus,
    List<OwnerMenuDto>? archivedMenus,
    bool? isLoading,
    bool? isMutating,
    Object? errorMessage = _sentinel,
  }) {
    return OwnerMenusState(
      activeMenus: activeMenus ?? this.activeMenus,
      archivedMenus: archivedMenus ?? this.archivedMenus,
      isLoading: isLoading ?? this.isLoading,
      isMutating: isMutating ?? this.isMutating,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class OwnerOrdersState {
  const OwnerOrdersState({
    this.activeOrders = const [],
    this.historyOrders = const [],
    this.statusFilter,
    this.isLoadingActive = false,
    this.isLoadingHistory = false,
    this.hasLoaded = false,
    this.isTransitioning = false,
    this.lookupResult,
    this.isLookingUp = false,
    this.lookupError,
    this.errorMessage,
  });

  final List<OwnerOrderSummaryDto> activeOrders;
  final List<OwnerOrderSummaryDto> historyOrders;
  final KcOrderStatus? statusFilter;
  final bool isLoadingActive;
  final bool isLoadingHistory;
  final bool hasLoaded;
  final bool isTransitioning;
  final OwnerOrderDetailDto? lookupResult;
  final bool isLookingUp;
  final String? lookupError;
  final String? errorMessage;

  List<OwnerOrderSummaryDto> get filteredActiveOrders {
    final list = statusFilter == null
        ? List<OwnerOrderSummaryDto>.of(activeOrders)
        : activeOrders.where((o) => o.status == statusFilter).toList();
    // Prioritaskan Menunggu Konfirmasi terlebih dahulu.
    list.sort((a, b) {
      final aPri = a.status == KcOrderStatus.menungguKonfirmasi ? 0 : 1;
      final bPri = b.status == KcOrderStatus.menungguKonfirmasi ? 0 : 1;
      if (aPri != bPri) return aPri.compareTo(bPri);
      return a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }

  OwnerOrdersState copyWith({
    List<OwnerOrderSummaryDto>? activeOrders,
    List<OwnerOrderSummaryDto>? historyOrders,
    Object? statusFilter = _sentinel,
    bool? isLoadingActive,
    bool? isLoadingHistory,
    bool? hasLoaded,
    bool? isTransitioning,
    Object? lookupResult = _sentinel,
    bool? isLookingUp,
    Object? lookupError = _sentinel,
    Object? errorMessage = _sentinel,
  }) {
    return OwnerOrdersState(
      activeOrders: activeOrders ?? this.activeOrders,
      historyOrders: historyOrders ?? this.historyOrders,
      statusFilter: identical(statusFilter, _sentinel)
          ? this.statusFilter
          : statusFilter as KcOrderStatus?,
      isLoadingActive: isLoadingActive ?? this.isLoadingActive,
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      isTransitioning: isTransitioning ?? this.isTransitioning,
      lookupResult: identical(lookupResult, _sentinel)
          ? this.lookupResult
          : lookupResult as OwnerOrderDetailDto?,
      isLookingUp: isLookingUp ?? this.isLookingUp,
      lookupError: identical(lookupError, _sentinel)
          ? this.lookupError
          : lookupError as String?,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

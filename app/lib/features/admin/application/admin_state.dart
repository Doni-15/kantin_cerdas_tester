import 'package:kantin_cerdas/features/admin/data/models/admin_models.dart';

export 'package:kantin_cerdas/features/admin/data/models/admin_models.dart';

const Object _sentinel = Object();

class AdminDashboardState {
  const AdminDashboardState({
    this.dashboard,
    this.isLoading = false,
    this.errorMessage,
  });

  final AdminDashboardSummaryDto? dashboard;
  final bool isLoading;
  final String? errorMessage;

  AdminDashboardState copyWith({
    Object? dashboard = _sentinel,
    bool? isLoading,
    Object? errorMessage = _sentinel,
  }) {
    return AdminDashboardState(
      dashboard: identical(dashboard, _sentinel)
          ? this.dashboard
          : dashboard as AdminDashboardSummaryDto?,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class AdminApplicationsState {
  const AdminApplicationsState({
    this.pendingItems = const [],
    this.historyItems = const [],
    this.isLoadingPending = false,
    this.isLoadingHistory = false,
    this.hasLoaded = false,
    this.isMutating = false,
    this.errorMessage,
    this.mutationErrorMessage,
  });

  final List<AdminApplicationDto> pendingItems;
  final List<AdminApplicationDto> historyItems;
  final bool isLoadingPending;
  final bool isLoadingHistory;
  final bool hasLoaded;
  final bool isMutating;
  final String? errorMessage;
  final String? mutationErrorMessage;

  AdminApplicationsState copyWith({
    List<AdminApplicationDto>? pendingItems,
    List<AdminApplicationDto>? historyItems,
    bool? isLoadingPending,
    bool? isLoadingHistory,
    bool? hasLoaded,
    bool? isMutating,
    Object? errorMessage = _sentinel,
    Object? mutationErrorMessage = _sentinel,
  }) {
    return AdminApplicationsState(
      pendingItems: pendingItems ?? this.pendingItems,
      historyItems: historyItems ?? this.historyItems,
      isLoadingPending: isLoadingPending ?? this.isLoadingPending,
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      isMutating: isMutating ?? this.isMutating,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      mutationErrorMessage: identical(mutationErrorMessage, _sentinel)
          ? this.mutationErrorMessage
          : mutationErrorMessage as String?,
    );
  }
}

class AdminUsersState {
  const AdminUsersState({
    this.items = const [],
    this.query = '',
    this.roleFilter,
    this.statusFilter,
    this.isLoading = false,
    this.isMutating = false,
    this.errorMessage,
    this.mutationErrorMessage,
  });

  final List<AdminUserDto> items;
  final String query;
  final KcAccountRole? roleFilter;
  final bool? statusFilter;
  final bool isLoading;
  final bool isMutating;
  final String? errorMessage;
  final String? mutationErrorMessage;

  AdminUsersState copyWith({
    List<AdminUserDto>? items,
    String? query,
    Object? roleFilter = _sentinel,
    Object? statusFilter = _sentinel,
    bool? isLoading,
    bool? isMutating,
    Object? errorMessage = _sentinel,
    Object? mutationErrorMessage = _sentinel,
  }) {
    return AdminUsersState(
      items: items ?? this.items,
      query: query ?? this.query,
      roleFilter: identical(roleFilter, _sentinel)
          ? this.roleFilter
          : roleFilter as KcAccountRole?,
      statusFilter: identical(statusFilter, _sentinel)
          ? this.statusFilter
          : statusFilter as bool?,
      isLoading: isLoading ?? this.isLoading,
      isMutating: isMutating ?? this.isMutating,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      mutationErrorMessage: identical(mutationErrorMessage, _sentinel)
          ? this.mutationErrorMessage
          : mutationErrorMessage as String?,
    );
  }
}

class AdminStallsState {
  const AdminStallsState({
    this.items = const [],
    this.query = '',
    this.isLoading = false,
    this.errorMessage,
  });

  final List<AdminStallDto> items;
  final String query;
  final bool isLoading;
  final String? errorMessage;

  AdminStallsState copyWith({
    List<AdminStallDto>? items,
    String? query,
    bool? isLoading,
    Object? errorMessage = _sentinel,
  }) {
    return AdminStallsState(
      items: items ?? this.items,
      query: query ?? this.query,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

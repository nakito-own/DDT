part of 'analytics_bloc.dart';

final class AnalyticsState extends Equatable {
  const AnalyticsState({
    this.dashboard,
    this.krrDashboard,
    this.dashboardKind = AnalyticsDashboardKind.stp,
    this.spaceId,
    this.ownerId,
    this.filters = const AnalyticsFilters(),
    this.tableLimit = AnalyticsBloc.tablePageSize,
    this.isLoading = false,
    this.isRefreshing = false,
    this.errorMessage,
  });

  final AnalyticsDashboard? dashboard;
  final KrrDashboard? krrDashboard;
  final AnalyticsDashboardKind dashboardKind;
  final int? spaceId;

  /// Владелец чужой личной очереди. Пусто — свои задачи.
  final int? ownerId;
  final AnalyticsFilters filters;
  final int tableLimit;
  final bool isLoading;
  final bool isRefreshing;
  final String? errorMessage;

  AnalyticsState copyWith({
    AnalyticsDashboard? dashboard,
    bool clearDashboard = false,
    KrrDashboard? krrDashboard,
    bool clearKrr = false,
    AnalyticsDashboardKind? dashboardKind,
    int? Function()? spaceId,
    int? Function()? ownerId,
    AnalyticsFilters? filters,
    int? tableLimit,
    bool? isLoading,
    bool? isRefreshing,
    String? Function()? errorMessage,
  }) {
    return AnalyticsState(
      dashboard: clearDashboard ? null : dashboard ?? this.dashboard,
      krrDashboard: clearKrr ? null : krrDashboard ?? this.krrDashboard,
      dashboardKind: dashboardKind ?? this.dashboardKind,
      spaceId: spaceId != null ? spaceId() : this.spaceId,
      ownerId: ownerId != null ? ownerId() : this.ownerId,
      filters: filters ?? this.filters,
      tableLimit: tableLimit ?? this.tableLimit,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }

  @override
  List<Object?> get props => [
    dashboard,
    krrDashboard,
    dashboardKind,
    spaceId,
    ownerId,
    filters,
    tableLimit,
    isLoading,
    isRefreshing,
    errorMessage,
  ];
}

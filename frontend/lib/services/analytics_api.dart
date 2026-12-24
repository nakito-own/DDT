import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../models/analytics_dashboard.dart';
import '../models/analytics_filters.dart';
import 'api_client.dart';

class AnalyticsApi {
  AnalyticsApi({ApiClient? client}) : _client = client ?? apiClient;

  final ApiClient _client;

  Future<AnalyticsDashboard> query({
    required AnalyticsFilters filters,
    required int tableLimit,
    String source = 'stp_itsm',
    bool refresh = false,
    bool allowStale = false,
  }) async {
    final response = await _client.post(
      '/api/analytics/query',
      body: {
        ...filters.toQueryJson(),
        'source': source,
        'table_limit': tableLimit,
        'table_offset': 0,
        'refresh': refresh,
        'allow_stale': allowStale,
      },
    );
    _ensureSuccess(response);
    return AnalyticsDashboard.fromJson(ApiClient.decodeMap(response));
  }

  Future<Uint8List> downloadPresentation({
    required AnalyticsDashboard dashboard,
    required AnalyticsDashboardKind kind,
    required AnalyticsFilters filters,
  }) async {
    final response = await _client.post(
      '/api/analytics/presentation',
      body: _presentationBody(dashboard, kind, filters),
    );
    _ensureSuccess(response);
    return response.bodyBytes;
  }

  Map<String, dynamic> _presentationBody(
    AnalyticsDashboard dashboard,
    AnalyticsDashboardKind kind,
    AnalyticsFilters filters,
  ) {
    final charts = dashboard.charts;
    final trend = charts.trendFor(AnalyticsTrendGroupBy.day);
    final organizations = charts.organization.isNotEmpty
        ? charts.organization
        : charts.oiv;
    final points = <String, List<AnalyticsCountPoint>>{
      'type': charts.type,
      'block': charts.block,
      'oiv': charts.oiv,
      'organization': organizations,
      'module': charts.module,
      'problem_category': charts.problemCategory,
      'status_group': charts.statusGroup,
      'error_side': charts.errorSide,
      'source': charts.source,
      'impact': charts.impact,
      'completion_reason': charts.completionReason,
      'itsm_category': charts.itsmCategory,
      'executor': charts.executor,
    };
    final kpi = dashboard.kpi;
    return {
      'title': kind.title,
      'source': kind.analyticsSource,
      'spreadsheet_id': dashboard.spreadsheetId,
      'sheet_name': dashboard.sheetName,
      'fetched_at': dashboard.fetchedAt.toUtc().toIso8601String(),
      'total_count': dashboard.totalCount,
      'filtered_count': dashboard.filteredCount,
      'period_label': _periodLabel(filters),
      'kpi': {
        'total': kpi.total,
        'open': kpi.open,
        'closed': kpi.closed,
        'sla_ok': kpi.slaOk,
        'sla_known': kpi.slaKnown,
        'confirmed': kpi.confirmed,
        'overdue_open': kpi.overdueOpen,
        'median_resolution_hours': kpi.medianResolutionHours,
        'median_reaction_hours': kpi.medianReactionHours,
        'reaction_count': kpi.reactionCount,
        'errors': kpi.errors,
        'waiting_open': kpi.waitingOpen,
        'reopened': kpi.reopened,
        'satisfaction_known': kpi.satisfactionKnown,
        'top_waiting_oiv': kpi.topWaitingOiv,
        'top_waiting_oiv_hours': kpi.topWaitingOivHours,
        'top_waiting_oiv_open': kpi.topWaitingOivOpen,
      },
      'charts': {
        for (final entry in points.entries)
          entry.key: [
            for (final point in entry.value)
              {'label': point.label, 'value': point.value},
          ],
      },
      'trend': {
        'labels': trend.labels,
        'created': trend.created,
        'closed': trend.closed,
      },
    };
  }

  String _periodLabel(AnalyticsFilters filters) {
    if (!filters.hasPeriod) return 'Весь период';
    final format = DateFormat('dd.MM.yyyy');
    final start = filters.periodStart == null
        ? '…'
        : format.format(filters.periodStart!);
    final end = filters.periodEnd == null
        ? '…'
        : format.format(filters.periodEnd!);
    return '$start — $end';
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    throw Exception(_messageFor(response));
  }

  String _messageFor(http.Response response) {
    try {
      final body = ApiClient.decodeMap(response);
      final detail = body['detail'];
      if (detail is String && detail.isNotEmpty) return detail;
    } catch (_) {
      // Fall through to the generic error.
    }
    return 'Не удалось загрузить данные аналитики';
  }
}

final analyticsApi = AnalyticsApi();

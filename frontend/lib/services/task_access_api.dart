import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/task_access.dart';
import 'api_client.dart';

/// Bumped when grants change so task and analytics menus reload.
final taskAccessRevision = ValueNotifier<int>(0);

void notifyTaskAccessChanged() {
  taskAccessRevision.value++;
}

class TaskAccessApi {
  TaskAccessApi({ApiClient? client}) : _client = client ?? apiClient;

  final ApiClient _client;

  Future<TaskAccessSettings> fetchSettings() async {
    final response = await _client.get('/api/tasks/access');
    _ensureSuccess(response);
    return TaskAccessSettings.fromJson(ApiClient.decodeMap(response));
  }

  Future<TaskAccessGrant> grant(int userId) async {
    final response = await _client.post(
      '/api/tasks/access',
      body: {'user_id': userId},
    );
    _ensureSuccess(response);
    return TaskAccessGrant.fromJson(ApiClient.decodeMap(response));
  }

  Future<void> revoke(int userId) async {
    final response = await _client.delete('/api/tasks/access/$userId');
    _ensureSuccess(response, expectedStatus: 204);
  }

  Future<SharedTaskQueue> acceptInvite(String token) async {
    final response = await _client.post(
      '/api/tasks/access/invite/accept',
      body: {'token': token},
    );
    _ensureSuccess(response);
    return SharedTaskQueue.fromJson(ApiClient.decodeMap(response));
  }

  Future<List<SharedTaskQueue>> fetchSharedQueues() async {
    final response = await _client.get('/api/tasks/shared');
    _ensureSuccess(response);
    return [
      for (final item in ApiClient.decodeList(response))
        SharedTaskQueue.fromJson(item),
    ];
  }

  void _ensureSuccess(http.Response response, {int expectedStatus = 200}) {
    if (response.statusCode == expectedStatus ||
        (expectedStatus == 200 &&
            response.statusCode >= 200 &&
            response.statusCode < 300)) {
      return;
    }
    throw Exception(_readError(response) ?? 'Не удалось обновить доступ к задачам');
  }

  String? _readError(http.Response response) {
    try {
      final data = ApiClient.decodeMap(response);
      final detail = data['detail'];
      if (detail is String && detail.isNotEmpty) return detail;
    } catch (_) {}
    return null;
  }
}

final taskAccessApi = TaskAccessApi();

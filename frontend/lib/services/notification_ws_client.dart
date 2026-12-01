import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_client.dart';

typedef NotificationMessageHandler =
    void Function(Map<String, dynamic> message);
typedef NotificationDisconnectHandler = void Function();

/// WebSocket URL for the notification stream.
///
/// Production builds leave [apiUrl] empty so HTTP calls stay relative to the
/// page. [WebSocketChannel] needs an absolute `ws`/`wss` URI, so an empty
/// API address falls back to [pageUri] (the browser location on web).
Uri notificationWebSocketUri({
  required String apiUrl,
  required Uri pageUri,
  required String token,
}) {
  final configured = Uri.tryParse(apiUrl.trim());
  final origin = configured != null && configured.hasAuthority
      ? configured
      : pageUri;
  final secure = origin.scheme == 'https' || origin.scheme == 'wss';
  return Uri(
    scheme: secure ? 'wss' : 'ws',
    userInfo: origin.userInfo.isEmpty ? null : origin.userInfo,
    host: origin.host,
    port: origin.hasPort ? origin.port : null,
    path: '/api/ews/notifications/ws',
    queryParameters: {'token': token},
  );
}

class NotificationWsClient {
  NotificationWsClient({ApiClient? client}) : _client = client ?? apiClient;

  final ApiClient _client;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  NotificationMessageHandler? onMessage;
  NotificationDisconnectHandler? onDisconnected;

  bool get isConnected => _channel != null;

  Future<void> connect() async {
    await disconnect();

    final token = await _client.getSessionToken();
    if (token == null || token.isEmpty) {
      return;
    }

    final uri = notificationWebSocketUri(
      apiUrl: apiUrl,
      pageUri: Uri.base,
      token: token,
    );
    _channel = WebSocketChannel.connect(uri);
    _subscription = _channel!.stream.listen(
      _handleRawMessage,
      onError: (_) => _handleDisconnect(),
      onDone: _handleDisconnect,
      cancelOnError: true,
    );

    _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      _channel?.sink.add('ping');
    });
  }

  Future<void> disconnect() async {
    _pingTimer?.cancel();
    _pingTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    await _channel?.sink.close();
    _channel = null;
  }

  void _handleRawMessage(dynamic raw) {
    if (raw is! String) {
      return;
    }

    try {
      final message = jsonDecode(raw) as Map<String, dynamic>;
      onMessage?.call(message);
    } catch (_) {
      // Ignore malformed payloads.
    }
  }

  void _handleDisconnect() {
    if (_channel == null) {
      return;
    }
    unawaited(disconnect());
    onDisconnected?.call();
  }
}

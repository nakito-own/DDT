import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

@JS('__ddtOwaExt')
external _DdtOwaExtJs? get _ddtOwaExt;

extension type _DdtOwaExtJs._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> send(JSAny message);
}

/// Talks to the Ctatyc OWA Chrome extension.
///
/// Prefers `chrome.runtime.sendMessage` (externally_connectable) so a fresh
/// install is visible without reloading the tab. Falls back to content-script
/// `postMessage` when the page helper is missing.
class OwaExtensionBridge {
  OwaExtensionBridge._() {
    web.window.addEventListener('message', _onMessage.toJS);
    scheduleMicrotask(() {
      unawaited(isAvailable(force: true));
    });
  }

  static const _channel = 'ddt-owa-ext';
  static const _pingTimeout = Duration(milliseconds: 800);
  static const _forcePingTimeout = Duration(seconds: 2);
  static const _callTimeout = Duration(minutes: 2);

  final Map<String, Completer<Map<String, dynamic>>> _pending = {};
  int _nextId = 0;
  bool? _cachedAvailable;
  DateTime? _cachedAt;

  /// `null` while unknown, then `true`/`false` after probe or ready event.
  final ValueNotifier<bool?> availability = ValueNotifier<bool?>(null);

  bool get isSupported => true;

  Future<bool> isAvailable({bool force = false}) async {
    final cached = _cachedAvailable;
    final cachedAt = _cachedAt;
    if (!force &&
        cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < const Duration(seconds: 15)) {
      return cached;
    }
    try {
      final payload = await _request(
        'ping',
        const {},
        timeout: force ? _forcePingTimeout : _pingTimeout,
      );
      final available = payload['available'] == true;
      _setAvailability(available);
      return available;
    } catch (_) {
      if (_cachedAvailable == true) return true;
      _setAvailability(false);
      return false;
    }
  }

  Future<void> login({
    required String username,
    required String password,
    required String email,
  }) async {
    await _request('login', {
      'username': username,
      'password': password,
      'email': email,
    }, timeout: _callTimeout);
    _setAvailability(true);
  }

  Future<Map<String, dynamic>> callService({
    required String action,
    required Map<String, dynamic> body,
  }) async {
    final decoded = await callServiceJson(action: action, body: body);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) {
      return decoded.map((key, value) => MapEntry('$key', value));
    }
    throw Exception('OWA extension вернул не JSON');
  }

  Future<dynamic> callServiceJson({
    required String action,
    required Map<String, dynamic> body,
  }) async {
    final payload = await _request('service', {
      'action': action,
      'body': body,
    }, timeout: _callTimeout);
    return _decodeServiceBody(payload['body']);
  }

  Future<Uint8List?> fetchPersonaPhoto({
    required String email,
    required String personId,
    String? adObjectId,
    String size = 'HR96x96',
  }) async {
    final params = <String, String>{
      'UA': '0',
      'size': size,
      if (email.isNotEmpty) 'email': email,
      if (personId.isNotEmpty) 'personId': personId,
      if ((adObjectId ?? '').isNotEmpty) 'adObjectId': adObjectId!,
    };
    final path =
        '/owa/service.svc/s/GetPersonaPhoto?${Uri(queryParameters: params).query}';
    try {
      final payload = await owaHttp(
        method: 'GET',
        path: path,
        responseType: 'base64',
      );
      final status = (payload['status'] as num?)?.toInt() ?? 0;
      if (status < 200 || status >= 300) {
        throw Exception('OWA вернул HTTP $status');
      }
      return _photoBytes(payload);
    } catch (_) {
      final payload = await _request('photo', {
        'email': email,
        'personId': personId,
        'adObjectId': adObjectId ?? '',
        'size': size,
      }, timeout: _callTimeout);
      return _photoBytes(payload);
    }
  }

  Future<Map<String, dynamic>> owaHttp({
    required String method,
    required String path,
    Object? body,
    String? action,
    String responseType = 'text',
  }) {
    return _request('http', {
      'method': method,
      'path': path,
      'body': ?body,
      'action': ?action,
      'responseType': responseType,
    }, timeout: _callTimeout);
  }

  Uint8List? _photoBytes(Map<String, dynamic> payload) {
    if (payload['empty'] == true) return null;
    final raw = payload['base64']?.toString() ?? '';
    if (raw.isEmpty) return null;
    final bytes = Uint8List.fromList(base64Decode(raw));
    if (bytes.length <= 64) return null;
    return bytes;
  }

  dynamic _decodeServiceBody(dynamic raw) {
    if (raw is Map<String, dynamic> || raw is List) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry('$key', value));
    }
    if (raw is String) {
      if (raw.trim().isEmpty) return <String, dynamic>{};
      return jsonDecode(raw);
    }
    throw Exception('OWA extension вернул не JSON');
  }

  Future<void> logout() async {
    try {
      await _request('logout', const {}, timeout: _pingTimeout);
    } catch (_) {
      // Ignore: page may unload without the extension.
    }
  }

  void _setAvailability(bool value) {
    _cachedAvailable = value;
    _cachedAt = DateTime.now();
    if (availability.value != value) {
      availability.value = value;
    }
  }

  Future<Map<String, dynamic>> _request(
    String type,
    Map<String, dynamic> payload, {
    required Duration timeout,
  }) async {
    final message = <String, dynamic>{
      'channel': _channel,
      'type': type,
      'payload': payload,
    };

    final direct = await _requestViaChromeRuntime(message);
    if (direct != null) {
      return direct;
    }

    return _requestViaContentScript(message, timeout: timeout);
  }

  Future<Map<String, dynamic>?> _requestViaChromeRuntime(
    Map<String, dynamic> message,
  ) async {
    final api = _ddtOwaExt;
    if (api == null) return null;
    try {
      final raw = await api.send(message.jsify()!).toDart;
      final decoded = raw.dartify();
      if (decoded is! Map) {
        throw Exception('OWA Bridge вернул пустой ответ');
      }
      final map = decoded.map((key, value) => MapEntry('$key', value));
      if (map['ok'] == true) {
        final payload = map['payload'];
        if (payload is Map<String, dynamic>) return payload;
        if (payload is Map) {
          return payload.map((key, value) => MapEntry('$key', value));
        }
        return <String, dynamic>{};
      }
      final error = map['error']?.toString().trim();
      throw Exception(
        (error == null || error.isEmpty)
            ? 'Ошибка расширения OWA Bridge'
            : error,
      );
    } catch (error) {
      final text = error.toString();
      // Extension missing / wrong ID — try content-script fallback.
      if (text.contains('Receiving end does not exist') ||
          text.contains('Could not establish connection') ||
          text.contains('chrome.runtime unavailable') ||
          text.contains('OWA Bridge недоступен')) {
        return null;
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _requestViaContentScript(
    Map<String, dynamic> message, {
    required Duration timeout,
  }) {
    final id = 'ddt-${++_nextId}-${DateTime.now().microsecondsSinceEpoch}';
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;

    web.window.postMessage(
      <String, dynamic>{...message, 'direction': 'request', 'id': id}.jsify(),
      '*'.toJS,
    );

    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(id);
        throw TimeoutException('Нет ответа от расширения Ctatyc OWA Bridge');
      },
    );
  }

  void _onMessage(web.Event event) {
    final message = event as web.MessageEvent;
    final data = message.data.dartify();
    if (data is! Map) return;
    final map = data.map((key, value) => MapEntry('$key', value));
    if (map['channel'] != _channel) return;

    if (map['direction'] == 'event' && map['type'] == 'ready') {
      _setAvailability(true);
      return;
    }

    if (map['direction'] != 'response') return;
    final id = map['id']?.toString();
    if (id == null) return;
    final completer = _pending.remove(id);
    if (completer == null || completer.isCompleted) return;

    if (map['ok'] == true) {
      final payload = map['payload'];
      if (payload is Map<String, dynamic>) {
        completer.complete(payload);
      } else if (payload is Map) {
        completer.complete(
          payload.map((key, value) => MapEntry('$key', value)),
        );
      } else {
        completer.complete(<String, dynamic>{});
      }
      return;
    }

    final error = map['error']?.toString().trim();
    completer.completeError(
      Exception(
        (error == null || error.isEmpty)
            ? 'Ошибка расширения OWA Bridge'
            : error,
      ),
    );
  }
}

final owaExtensionBridge = OwaExtensionBridge._();

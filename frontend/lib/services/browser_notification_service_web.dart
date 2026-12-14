import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import '../models/app_notification.dart';
import '../utils/notification_launch.dart';

class BrowserNotificationService {
  BrowserNotificationService() {
    if (!isSupported) return;
    _registration = _register();
    _listenForLaunches();
  }

  /// iOS Safari only exposes `Notification` in a Home Screen web app.
  /// A normal tab has no such global, and reading `.permission` throws.
  static const unsupportedPermission = 'unsupported';

  static const _launchStorageKey = 'ddt_notification_launch';
  static const _workerVersion = '2';

  Future<web.ServiceWorkerRegistration?>? _registration;

  bool get isSupported {
    if (!globalContext.has('Notification')) return false;
    return globalContext['Notification'] != null;
  }

  String get permission {
    if (!isSupported) return unsupportedPermission;
    return web.Notification.permission;
  }

  Future<String> requestPermission() async {
    if (!isSupported) return unsupportedPermission;
    final result = await web.Notification.requestPermission().toDart;
    unawaited(_readyRegistration());
    return result.toDart;
  }

  void show({
    required String title,
    required String body,
    String? tag,
    DateTime? timestamp,
    Map<String, dynamic>? data,
    bool opensObject = false,
  }) {
    unawaited(
      _show(
        title: title,
        body: body,
        tag: tag,
        timestamp: timestamp,
        data: data,
        opensObject: opensObject,
      ),
    );
  }

  Future<void> _show({
    required String title,
    required String body,
    String? tag,
    DateTime? timestamp,
    Map<String, dynamic>? data,
    bool opensObject = false,
  }) async {
    if (!isSupported || web.Notification.permission != 'granted') return;

    final when = timestamp ?? DateTime.now().toUtc();
    final payload = <String, dynamic>{...?data, 'launchUrl': _launchUrl(data)};
    final options = web.NotificationOptions(
      body: body,
      lang: 'ru',
      dir: 'auto',
      icon: _assetUrl('icons/Icon-192.png'),
      badge: _assetUrl('icons/Icon-192.png'),
      tag: (tag == null || tag.isEmpty)
          ? 'ddt-${when.millisecondsSinceEpoch}'
          : tag,
      renotify: true,
      timestamp: when.millisecondsSinceEpoch,
      silent: false,
      // A hidden or unfocused document still receives the websocket message.
      // requireInteraction keeps the alert up until the user sees it; the
      // service worker notification itself stays in the notification center.
      requireInteraction: _appInactive,
      data: payload.jsify(),
      actions: _actions(opensObject),
      vibrate: <JSNumber>[80.toJS, 40.toJS, 80.toJS].toJS,
    );

    final registration = await _readyRegistration();
    if (registration != null) {
      try {
        await registration.showNotification(title, options).toDart;
        return;
      } catch (error, stack) {
        debugPrint(
          'Persistent notification failed, using page fallback: $error\n$stack',
        );
      }
    }

    _showWithPageConstructor(title, options, payload);
  }

  void _showWithPageConstructor(
    String title,
    web.NotificationOptions options,
    Map<String, dynamic> payload,
  ) {
    final notification = web.Notification(title, options);
    notification.onclick = ((web.Event _) {
      notification.close();
      _openPayload(payload);
    }).toJS;
  }

  JSArray<web.NotificationAction> _actions(bool opensObject) {
    final actions = <web.NotificationAction>[
      if (opensObject)
        web.NotificationAction(
          action: 'open',
          title: 'Открыть',
          icon: _assetUrl('icons/Icon-192.png'),
        ),
    ];
    return actions.toJS;
  }

  bool get _appInactive {
    if (web.document.visibilityState != 'visible') return true;
    return !web.document.hasFocus();
  }

  String _assetUrl(String relativePath) {
    return Uri.parse(web.document.baseURI).resolve(relativePath).toString();
  }

  String? _launchUrl(Map<String, dynamic>? data) {
    if (data == null || data.isEmpty) return _appUrl();
    final encoded = encodeNotificationLaunch(data);
    return _appUrl(query: {notificationLaunchQueryKey: encoded});
  }

  String _appUrl({Map<String, String>? query}) {
    final base = Uri.parse(web.document.baseURI);
    return base.replace(queryParameters: query).removeFragment().toString();
  }

  Future<web.ServiceWorkerRegistration?> _readyRegistration() async {
    final pending = _registration;
    if (pending != null) {
      final registration = await pending;
      if (registration != null) return registration;
    }
    final next = _register();
    _registration = next;
    return next;
  }

  Future<web.ServiceWorkerRegistration?> _register() async {
    if (!isSupported) return null;
    if (!web.window.navigator.has('serviceWorker')) return null;
    try {
      final script = _assetUrl('ddt-notifications/sw.js?v=$_workerVersion');
      final scope = _assetUrl('ddt-notifications/');
      final registration = await web.window.navigator.serviceWorker
          .register(
            script.toJS,
            web.RegistrationOptions(scope: scope, updateViaCache: 'none'),
          )
          .toDart;
      await _waitUntilActive(registration);
      return registration;
    } catch (error, stack) {
      debugPrint(
        'Notification service worker registration failed: $error\n$stack',
      );
      return null;
    }
  }

  Future<void> _waitUntilActive(
    web.ServiceWorkerRegistration registration,
  ) async {
    if (registration.active != null) return;
    final worker = registration.installing ?? registration.waiting;
    if (worker == null || worker.state == 'activated') return;
    final ready = Completer<void>();
    worker.onstatechange = ((web.Event _) {
      if (worker.state == 'activated' || worker.state == 'redundant') {
        if (!ready.isCompleted) ready.complete();
      }
    }).toJS;
    await ready.future.timeout(const Duration(seconds: 8), onTimeout: () {});
  }

  void _listenForLaunches() {
    web.window.addEventListener(
      'ddt-notification-launch',
      ((web.Event _) => _drainPendingLaunch()).toJS,
    );
    scheduleMicrotask(_drainPendingLaunch);
  }

  void _drainPendingLaunch() {
    final stored = _takeSessionPayload();
    final fromUrl = _takeUrlPayload();
    final payload = stored ?? fromUrl;
    if (payload == null) return;
    _openPayload(payload);
  }

  Map<String, dynamic>? _takeSessionPayload() {
    final raw = web.window.sessionStorage.getItem(_launchStorageKey);
    if (raw == null || raw.isEmpty) return null;
    web.window.sessionStorage.removeItem(_launchStorageKey);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return Map<String, dynamic>.from(decoded);
    } on FormatException {
      return null;
    }
  }

  Map<String, dynamic>? _takeUrlPayload() {
    final current = Uri.parse(web.window.location.href);
    final encoded = current.queryParameters[notificationLaunchQueryKey];
    if (encoded == null || encoded.isEmpty) return null;
    final nextQuery = Map<String, String>.from(current.queryParameters)
      ..remove(notificationLaunchQueryKey);
    final cleaned = current.replace(queryParameters: nextQuery);
    web.window.history.replaceState(null, '', cleaned.toString());
    return decodeNotificationLaunch(encoded);
  }

  void _openPayload(Map<String, dynamic> payload) {
    try {
      requestNotificationLaunch(AppNotification.fromJson(payload));
    } catch (error) {
      debugPrint('Notification click payload is invalid: $error');
    }
  }
}

final browserNotificationService = BrowserNotificationService();

import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../models/app_notification.dart';
import '../../services/browser_notification_service.dart';
import '../../services/notification_sound_binding.dart';
import '../../services/notification_ws_client.dart';
import '../../services/owa_notification_service.dart';

part 'notifications_event.dart';
part 'notifications_state.dart';

class NotificationsBloc extends Bloc<NotificationsEvent, NotificationsState> {
  NotificationsBloc({
    NotificationWsClient? client,
    BrowserNotificationService? browserNotifications,
    NotificationSound? sound,
    OwaNotificationService? owaNotifications,
  }) : _client = client ?? NotificationWsClient(),
       _browserNotifications =
           browserNotifications ?? browserNotificationService,
       _sound = sound ?? notificationSound,
       _owa = owaNotifications ?? OwaNotificationService(),
       super(
         NotificationsState(
           browserPermission:
               (browserNotifications ?? browserNotificationService).permission,
         ),
       ) {
    on<NotificationsConnectRequested>(_onConnectRequested);
    on<NotificationsDisconnectRequested>(_onDisconnectRequested);
    on<NotificationsMessageReceived>(_onMessageReceived);
    on<NotificationsReconnectScheduled>(_onReconnectScheduled);
    on<NotificationsMarkReadRequested>(_onMarkReadRequested);
    on<NotificationsMarkAllReadRequested>(_onMarkAllReadRequested);
    on<NotificationsClearAllRequested>(_onClearAllRequested);
    on<NotificationsBrowserPermissionRequested>(_onBrowserPermissionRequested);

    _client.onMessage = (msg) => add(NotificationsMessageReceived(msg));
    _client.onDisconnected = () => add(const NotificationsReconnectScheduled());
  }

  final NotificationWsClient _client;
  final BrowserNotificationService _browserNotifications;
  final NotificationSound _sound;
  final OwaNotificationService _owa;

  /// `null` until the websocket says whether Exchange is polled on the server.
  String? _ewsMode;
  String _ownerEmail = '';
  Timer? _owaFallback;
  bool _listening = false;

  // Callback для внешних Bloc-ов, которые хотят реагировать на уведомления.
  // Убирается на Этапе 6 после миграции MailBloc и CalendarBloc.
  void Function(AppNotification)? onNotificationReceived;

  @override
  Future<void> close() {
    _listening = false;
    _owaFallback?.cancel();
    _client.onMessage = null;
    _client.onDisconnected = null;
    _client.disconnect();
    unawaited(_owa.stop());
    return super.close();
  }

  Future<void> _onConnectRequested(
    NotificationsConnectRequested event,
    Emitter<NotificationsState> emit,
  ) async {
    emit(state.copyWith(reconnecting: false));
    _ownerEmail = event.ownerEmail;
    _ewsMode = null;
    _listening = true;
    _scheduleOwaFallback();
    await _client.connect();
    emit(state.copyWith(connected: _client.isConnected || _owa.isRunning));
  }

  void _scheduleOwaFallback() {
    _owaFallback?.cancel();
    if (!_listening || !_owa.bridgeSupported) return;
    // If the socket never opens, a client_owa session still needs mail and
    // calendar notices. A server-polled session stops this in `connected`.
    _owaFallback = Timer(const Duration(seconds: 4), () {
      if (_ewsMode != null && _ewsMode != 'client_owa') return;
      unawaited(_startOwa());
    });
  }

  Future<void> _startOwa() async {
    if (!_listening) return;
    await _owa.ensureStarted(
      ownerEmail: _ownerEmail,
      onMessage: (message) => add(NotificationsMessageReceived(message)),
    );
    if (_owa.isRunning) return;
    if (_ewsMode != null && _ewsMode != 'client_owa') return;
    _scheduleOwaFallback();
  }

  Future<void> _onDisconnectRequested(
    NotificationsDisconnectRequested event,
    Emitter<NotificationsState> emit,
  ) async {
    _listening = false;
    _owaFallback?.cancel();
    _ewsMode = null;
    emit(state.copyWith(reconnecting: false));
    await _owa.stop();
    await _client.disconnect();
    emit(state.copyWith(connected: false));
  }

  Future<void> _onMessageReceived(
    NotificationsMessageReceived event,
    Emitter<NotificationsState> emit,
  ) async {
    final message = event.message;
    final msgEvent = message['event'] as String? ?? '';

    if (msgEvent == 'connected') {
      final data = message['data'];
      final mode = data is Map ? data['mode']?.toString() : null;
      _ewsMode = mode;
      _owaFallback?.cancel();
      if (mode == 'client_owa') {
        unawaited(_startOwa());
      } else if (mode != null) {
        unawaited(_owa.stop());
      }
      emit(state.copyWith(connected: true, reconnecting: false));
      return;
    }

    if (msgEvent == 'ping') return;
    if (msgEvent != 'notification') return;

    final data = message['data'];
    if (data is! Map<String, dynamic>) return;

    final notification = AppNotification.fromJson(data);
    final keepInInbox =
        !notification.silent &&
        notification.category != AppNotificationCategory.mailUpdated;
    final updated = keepInInbox ? [notification, ...state.items] : state.items;
    final trimmed = updated.length > 50 ? updated.sublist(0, 50) : updated;

    emit(state.copyWith(items: trimmed, lastIncoming: () => notification));

    final audible =
        !notification.silent &&
        notification.category != AppNotificationCategory.mailUpdated;
    if (audible) {
      _sound.play();
    }

    if (keepInInbox) {
      _browserNotifications.show(
        title: notification.title,
        body: notification.body,
        tag: notification.id,
        timestamp: notification.timestamp,
        data: notification.toLaunchJson(),
        opensObject: notification.opensObject,
      );
    }

    onNotificationReceived?.call(notification);
  }

  Future<void> _onReconnectScheduled(
    NotificationsReconnectScheduled event,
    Emitter<NotificationsState> emit,
  ) async {
    if (state.reconnecting) return;

    emit(state.copyWith(connected: _owa.isRunning, reconnecting: true));
    await Future<void>.delayed(const Duration(seconds: 5));

    if (!state.reconnecting) return;

    await _client.connect();
    if (_client.isConnected) {
      emit(state.copyWith(connected: true, reconnecting: false));
    } else {
      emit(state.copyWith(connected: _owa.isRunning, reconnecting: false));
      add(const NotificationsReconnectScheduled());
    }
  }

  void _onMarkReadRequested(
    NotificationsMarkReadRequested event,
    Emitter<NotificationsState> emit,
  ) {
    final index = state.items.indexWhere((item) => item.id == event.id);
    if (index == -1) return;

    final updated = List<AppNotification>.of(state.items);
    updated[index] = updated[index].markRead();
    emit(state.copyWith(items: updated));
  }

  void _onMarkAllReadRequested(
    NotificationsMarkAllReadRequested event,
    Emitter<NotificationsState> emit,
  ) {
    final updated = state.items.map((item) => item.markRead()).toList();
    emit(state.copyWith(items: updated));
  }

  void _onClearAllRequested(
    NotificationsClearAllRequested event,
    Emitter<NotificationsState> emit,
  ) {
    emit(state.copyWith(items: [], lastIncoming: () => null));
  }

  Future<void> _onBrowserPermissionRequested(
    NotificationsBrowserPermissionRequested event,
    Emitter<NotificationsState> emit,
  ) async {
    final permission = await _browserNotifications.requestPermission();
    emit(state.copyWith(browserPermission: () => permission));
  }
}

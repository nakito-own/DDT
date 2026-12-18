import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/calendar_event.dart';
import '../models/mail_message.dart';
import 'api_client.dart';
import 'owa_client.dart';
import 'owa_extension_bridge.dart';
import 'owa_notification_engine.dart';

typedef OwaInboxFetch =
    Future<List<MailMessage>> Function({required int limit});
typedef OwaCalendarFetch =
    Future<List<CalendarEvent>> Function({
      required DateTime start,
      required DateTime end,
    });

/// Polls Outlook through the browser extension and emits the same notification
/// messages the server EWS worker used to publish.
///
/// Runs only for `client_owa` sessions: the VPS does not open Exchange, so
/// mail and calendar notices have to be read from `owa.mos.ru` in the browser.
class OwaNotificationService {
  OwaNotificationService({
    OwaInboxFetch? fetchInbox,
    OwaCalendarFetch? fetchCalendar,
    Future<bool> Function()? bridgeReady,
    OwaNotificationEngine? engine,
    DateTime Function()? clock,
    bool? bridgeSupported,
    this.pollInterval = const Duration(seconds: 15),
    Duration calendarInterval = const Duration(seconds: 60),
  }) : bridgeSupported = bridgeSupported ?? owaExtensionBridge.isSupported,
       _engine =
           engine ?? OwaNotificationEngine(calendarInterval: calendarInterval),
       _clock = clock ?? DateTime.now {
    final client = OwaClient(apiClient);
    _fetchInbox =
        fetchInbox ??
        ({required int limit}) => client.fetchRecentInboxItems(limit: limit);
    _fetchCalendar =
        fetchCalendar ??
        ({required DateTime start, required DateTime end}) =>
            client.fetchCalendarEvents(start: start, end: end);
    _bridgeReady =
        bridgeReady ??
        () async {
          if (!owaExtensionBridge.isSupported) return false;
          return owaExtensionBridge.isAvailable();
        };
  }

  final bool bridgeSupported;
  final OwaNotificationEngine _engine;
  final DateTime Function() _clock;
  final Duration pollInterval;

  late final OwaInboxFetch _fetchInbox;
  late final OwaCalendarFetch _fetchCalendar;
  late final Future<bool> Function() _bridgeReady;

  Timer? _timer;
  int _epoch = 0;
  bool _running = false;
  bool _busy = false;
  bool _pendingTick = false;
  Future<void>? _starting;
  void Function(Map<String, dynamic> message)? _onMessage;
  String _ownerEmail = '';

  bool get isRunning => _running;

  /// Starts polling when the OWA extension is installed. Repeated calls keep
  /// the current baseline so a websocket reconnect does not replay old mail.
  Future<void> ensureStarted({
    required String ownerEmail,
    required void Function(Map<String, dynamic> message) onMessage,
  }) async {
    _ownerEmail = ownerEmail.trim();
    _engine.ownerEmail = _ownerEmail;
    _onMessage = onMessage;
    if (_running) return;

    final pending = _starting;
    if (pending != null) {
      await pending;
      if (_running) {
        _engine.ownerEmail = _ownerEmail;
        return;
      }
    }

    final run = _start();
    _starting = run;
    try {
      await run;
    } finally {
      if (identical(_starting, run)) _starting = null;
    }
  }

  Future<void> stop() async {
    _epoch += 1;
    _running = false;
    _timer?.cancel();
    _timer = null;
    _onMessage = null;
    _engine.reset();
  }

  Future<void> _start() async {
    final epoch = _epoch;
    if (!await _bridgeReady()) return;
    if (epoch != _epoch || _running) return;
    _engine.reset();
    _engine.ownerEmail = _ownerEmail;
    _running = true;
    await _tick(epoch);
    if (epoch != _epoch || !_running) return;
    _timer = Timer.periodic(pollInterval, (_) {
      unawaited(_tick(epoch));
    });
  }

  Future<void> _tick(int epoch) async {
    if (!_running || epoch != _epoch) return;
    if (_busy) {
      _pendingTick = true;
      return;
    }
    _busy = true;
    try {
      final now = _clock();
      if (epoch != _epoch || !_running) return;
      try {
        final messages = await _fetchInbox(limit: _inboxWindow);
        if (epoch != _epoch || !_running) return;
        _emit(
          _engine.consumeInbox([
            for (final message in messages) inboxNoticeFromMessage(message),
          ], now),
        );
      } catch (error, stack) {
        debugPrint('OWA inbox notifications failed: $error\n$stack');
      }

      if (epoch != _epoch || !_running) return;
      try {
        final reconcile = _engine.shouldReconcileCalendar(now);
        final start = reconcile
            ? now.subtract(const Duration(days: 1))
            : now.subtract(const Duration(minutes: 1));
        final end = reconcile
            ? now.add(const Duration(days: 21))
            : now.add(const Duration(minutes: 10));
        final events = await _fetchCalendar(start: start, end: end);
        if (epoch != _epoch || !_running) return;
        _emit(
          _engine.consumeCalendar(
            [for (final event in events) calendarNoticeFromEvent(event)],
            now,
            reconcile: reconcile,
          ),
        );
      } catch (error, stack) {
        debugPrint('OWA calendar notifications failed: $error\n$stack');
      }
    } finally {
      _busy = false;
      if (_pendingTick && _running && epoch == _epoch) {
        _pendingTick = false;
        unawaited(_tick(epoch));
      } else {
        _pendingTick = false;
      }
    }
  }

  void _emit(List<Map<String, dynamic>> notices) {
    final handler = _onMessage;
    if (handler == null) return;
    for (final notice in notices) {
      handler({'event': 'notification', 'data': notice});
    }
  }
}

const _inboxWindow = 15;

OwaInboxNotice inboxNoticeFromMessage(MailMessage message) {
  final meeting = message.meeting;
  final subject = message.subject == '(без темы)' ? '' : message.subject;
  return OwaInboxNotice(
    id: message.id,
    subject: meeting == null ? subject : _blankSubject(meeting.subject),
    sender: message.sender ?? '',
    isRead: message.isRead,
    meetingKind: switch (meeting?.kind) {
      MailMeetingKind.request => 'request',
      MailMeetingKind.canceled => 'canceled',
      null => null,
    },
    start: meeting?.start,
    end: meeting?.end,
    location: meeting?.location ?? '',
    organizer: meeting?.organizer ?? '',
    organizerEmail: meeting?.organizerEmail ?? '',
    body: '',
    bodyType: 'text',
  );
}

OwaCalendarNotice calendarNoticeFromEvent(CalendarEvent event) {
  final attendees = [
    for (final person in event.attendees)
      if ((person.email ?? person.name).trim().isNotEmpty)
        (person.email ?? person.name).trim().toLowerCase(),
  ]..sort();
  return OwaCalendarNotice(
    id: event.id,
    subject: _blankSubject(event.subject),
    start: event.start,
    end: event.end,
    location: event.location ?? '',
    organizerEmail: event.organizerEmail ?? '',
    attendees: attendees,
    body: event.body ?? '',
    bodyKnown: event.body != null,
    bodyType: event.bodyType,
  );
}

String _blankSubject(String subject) {
  final trimmed = subject.trim();
  if (trimmed.isEmpty || trimmed == '(без темы)') return '';
  return trimmed;
}

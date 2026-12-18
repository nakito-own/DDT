import 'owa_notification_text.dart';

/// Письмо из верхней части входящих, достаточное для текста уведомления.
class OwaInboxNotice {
  const OwaInboxNotice({
    required this.id,
    required this.subject,
    required this.sender,
    required this.isRead,
    this.meetingKind,
    this.start,
    this.end,
    this.location = '',
    this.organizer = '',
    this.organizerEmail = '',
    this.body = '',
    this.bodyType = 'text',
  });

  final String id;
  final String subject;
  final String sender;
  final bool isRead;

  /// `request`, `canceled` или null для обычного письма.
  final String? meetingKind;
  final DateTime? start;
  final DateTime? end;
  final String location;
  final String organizer;
  final String organizerEmail;
  final String body;
  final String bodyType;
}

/// Снимок события календаря для сравнения между опросами.
class OwaCalendarNotice {
  const OwaCalendarNotice({
    required this.id,
    required this.subject,
    this.start,
    this.end,
    this.location = '',
    this.organizerEmail = '',
    this.attendees = const [],
    this.body = '',
    this.bodyKnown = false,
    this.bodyType = 'text',
    this.invited = false,
  });

  final String id;
  final String subject;
  final DateTime? start;
  final DateTime? end;
  final String location;
  final String organizerEmail;
  final List<String> attendees;
  final String body;
  final bool bodyKnown;
  final String bodyType;
  final bool invited;

  OwaCalendarNotice copyWith({bool? invited}) {
    return OwaCalendarNotice(
      id: id,
      subject: subject,
      start: start,
      end: end,
      location: location,
      organizerEmail: organizerEmail,
      attendees: attendees,
      body: body,
      bodyKnown: bodyKnown,
      bodyType: bodyType,
      invited: invited ?? this.invited,
    );
  }

  Map<String, Object?> toSnapshot() {
    return {
      'subject': subject,
      'start': start,
      'end': end,
      'location': location,
      'organizer': organizerEmail,
      'attendees': attendees,
      'body': body,
      'body_known': bodyKnown,
      'invited': invited,
    };
  }
}

/// Повторяет серверный reconcile почты и календаря, но по снимкам OWA.
class OwaNotificationEngine {
  OwaNotificationEngine({
    this.calendarInterval = const Duration(seconds: 60),
    this.noticeTtl = const Duration(seconds: 180),
  });

  final Duration calendarInterval;
  final Duration noticeTtl;

  String ownerEmail = '';

  bool mailSeeded = false;
  bool calendarSeeded = false;

  final Set<String> _seenMail = {};
  Set<String> _lastInboxIds = {};
  final Map<String, bool> _readState = {};
  final Map<String, OwaCalendarNotice> _calendar = {};
  DateTime? _lastCalendarSync;
  final Map<String, DateTime> _reminded = {};
  final Map<String, DateTime> _recentNotice = {};
  int _sequence = 0;

  bool shouldReconcileCalendar(DateTime now) {
    final last = _lastCalendarSync;
    if (last == null || !calendarSeeded) return true;
    return now.difference(last) >= calendarInterval;
  }

  void reset() {
    ownerEmail = '';
    mailSeeded = false;
    calendarSeeded = false;
    _seenMail.clear();
    _lastInboxIds = {};
    _readState.clear();
    _calendar.clear();
    _lastCalendarSync = null;
    _reminded.clear();
    _recentNotice.clear();
  }

  List<Map<String, dynamic>> consumeInbox(
    List<OwaInboxNotice> items,
    DateTime now,
  ) {
    final visible = [
      for (final item in items)
        if (item.id.isNotEmpty) item,
    ];
    final currentIds = {for (final item in visible) item.id};
    if (!mailSeeded) {
      _seenMail.addAll(currentIds);
      _lastInboxIds = currentIds;
      for (final item in visible) {
        _readState[item.id] = item.isRead;
      }
      mailSeeded = true;
      return const [];
    }

    final notices = <Map<String, dynamic>>[];
    var announcedMail = false;
    var sawNewItem = false;
    for (final item in visible) {
      if (_seenMail.contains(item.id)) continue;
      sawNewItem = true;
      final payload = _mailPayload(item, now);
      if (payload != null && _claim(payload, now)) {
        notices.add(payload);
        if (payload['category'] == 'new_mail') announcedMail = true;
      }
      _seenMail.add(item.id);
    }

    final removed = _lastInboxIds.difference(currentIds);
    var readChanged = false;
    for (final item in visible) {
      final previous = _readState[item.id];
      if (previous != null && previous != item.isRead) readChanged = true;
      _readState[item.id] = item.isRead;
    }
    if (!announcedMail && (sawNewItem || removed.isNotEmpty || readChanged)) {
      final payload = _payload(
        category: 'mail_updated',
        title: 'Почта',
        body: 'Почтовый ящик обновлён',
        timestamp: now,
        source: 'owa_inbox',
        silent: true,
      );
      notices.add(payload);
    }

    _lastInboxIds = currentIds;
    return notices;
  }

  List<Map<String, dynamic>> consumeCalendar(
    List<OwaCalendarNotice> items,
    DateTime now, {
    required bool reconcile,
  }) {
    final notices = <Map<String, dynamic>>[];
    final visible = [
      for (final item in items)
        if (item.id.isNotEmpty) item,
    ];

    if (reconcile) {
      if (!calendarSeeded) {
        _calendar
          ..clear()
          ..addAll({for (final item in visible) item.id: item});
        calendarSeeded = true;
      } else {
        final found = <String, OwaCalendarNotice>{};
        for (final item in visible) {
          found[item.id] = item;
          final previous = _calendar[item.id];
          if (previous == null) {
            _publish(notices, _createdPayload(item, now), now);
          } else if (!_sameCalendar(previous, item)) {
            _publish(notices, _modifiedPayload(previous, item, now), now);
          }
          _calendar[item.id] = item;
        }
        for (final id in _calendar.keys.toList()) {
          if (found.containsKey(id)) continue;
          final previous = _calendar.remove(id);
          if (previous != null) {
            _publish(notices, _deletedPayload(previous, now), now);
          }
        }
      }
      _lastCalendarSync = now;
    }

    _remind(visible, notices, now);
    return notices;
  }

  Map<String, dynamic>? _mailPayload(OwaInboxNotice item, DateTime now) {
    final kind = item.meetingKind;
    if (kind == 'request' || kind == 'canceled') {
      final snapshot = OwaCalendarNotice(
        id: item.id,
        subject: item.subject,
        start: item.start,
        end: item.end,
        location: item.location,
        organizerEmail: item.organizerEmail,
        body: item.body,
        bodyKnown: item.body.isNotEmpty,
        bodyType: item.bodyType,
        invited: kind == 'request',
      );
      final described = describeCalendarChange(
        eventName: kind == 'canceled' ? 'DeletedEvent' : 'CreatedEvent',
        current: kind == 'canceled' ? null : snapshot.toSnapshot(),
        previous: kind == 'canceled' ? snapshot.toSnapshot() : null,
        now: now,
      );
      if (described == null) return null;
      return _calendarPayload(
        described,
        now,
        itemId: null,
        openItem: kind != 'canceled',
        notice: snapshot,
      );
    }

    final described = describeNewMail(item.subject, item.sender);
    return _payload(
      category: 'new_mail',
      title: described.$1,
      body: described.$2,
      timestamp: now,
      itemId: item.id,
      source: 'owa_inbox',
      targetKind: 'mail',
      matchSubject: item.subject,
    );
  }

  Map<String, dynamic>? _createdPayload(OwaCalendarNotice item, DateTime now) {
    final invited = _markInvited(item);
    final described = describeCalendarChange(
      eventName: 'CreatedEvent',
      current: invited.toSnapshot(),
      previous: null,
      now: now,
    );
    if (described == null) return null;
    return _calendarPayload(
      described,
      now,
      itemId: item.id,
      openItem: true,
      notice: invited,
    );
  }

  Map<String, dynamic>? _modifiedPayload(
    OwaCalendarNotice previous,
    OwaCalendarNotice item,
    DateTime now,
  ) {
    final described = describeCalendarChange(
      eventName: 'ModifiedEvent',
      current: item.toSnapshot(),
      previous: previous.toSnapshot(),
      now: now,
    );
    if (described == null) return null;
    return _calendarPayload(
      described,
      now,
      itemId: item.id,
      openItem: true,
      notice: item,
    );
  }

  Map<String, dynamic>? _deletedPayload(
    OwaCalendarNotice previous,
    DateTime now,
  ) {
    final described = describeCalendarChange(
      eventName: 'DeletedEvent',
      current: null,
      previous: previous.toSnapshot(),
      now: now,
    );
    if (described == null) return null;
    return _calendarPayload(
      described,
      now,
      itemId: null,
      openItem: false,
      notice: previous,
    );
  }

  Map<String, dynamic> _calendarPayload(
    CalendarChangeText described,
    DateTime now, {
    required String? itemId,
    required bool openItem,
    required OwaCalendarNotice notice,
  }) {
    final focus = described.focusAt;
    return _payload(
      category: 'calendar_updated',
      title: described.title,
      body: described.body,
      timestamp: now,
      itemId: openItem ? itemId : null,
      source: 'owa_calendar',
      targetKind: 'calendar',
      focusAt: focus?.toIso8601String(),
      matchSubject: openItem ? described.subject : null,
      silent: described.silent,
      calendarEvent: _calendarEvent(notice),
    );
  }

  void _remind(
    List<OwaCalendarNotice> items,
    List<Map<String, dynamic>> notices,
    DateTime now,
  ) {
    if (!calendarSeeded) return;
    final cutoff = now.subtract(const Duration(days: 1));
    _reminded.removeWhere((_, start) => start.isBefore(cutoff));
    for (final item in items) {
      if (!reminderIsDue(item.start, now)) continue;
      final focus = item.start?.toIso8601String() ?? '';
      final key = '${item.id}|$focus';
      if (_reminded.containsKey(key)) continue;
      final described = describeCalendarReminder(
        item.subject,
        item.start,
        now: now,
      );
      final payload = _payload(
        category: 'calendar_reminder',
        title: described.$1,
        body: described.$2,
        timestamp: now,
        itemId: item.id,
        source: 'owa_calendar',
        targetKind: 'calendar',
        focusAt: focus.isEmpty ? null : focus,
        matchSubject: item.subject.isEmpty ? null : item.subject,
        calendarEvent: _calendarEvent(item),
      );
      if (!_claim(payload, now)) continue;
      notices.add(payload);
      if (item.start != null) _reminded[key] = item.start!;
    }
  }

  OwaCalendarNotice _markInvited(OwaCalendarNotice item) {
    final owner = ownerEmail.trim().toLowerCase();
    final organizer = item.organizerEmail.trim().toLowerCase();
    if (owner.isEmpty || organizer.isEmpty || organizer == owner) return item;
    return item.copyWith(invited: true);
  }

  bool _sameCalendar(OwaCalendarNotice previous, OwaCalendarNotice current) {
    if (_collapse(previous.subject) != _collapse(current.subject)) return false;
    if (!_sameMinute(previous.start, current.start)) return false;
    if (!_sameMinute(previous.end, current.end)) return false;
    if (_collapse(previous.location) != _collapse(current.location)) {
      return false;
    }
    if (!_sameList(previous.attendees, current.attendees)) return false;
    if (previous.bodyKnown && current.bodyKnown) {
      if (plainText(previous.body) != plainText(current.body)) return false;
    }
    return true;
  }

  bool _claim(Map<String, dynamic> payload, DateTime now) {
    if (payload['silent'] == true) return true;
    final keys = _noticeKeys(payload);
    if (keys.isEmpty) return true;
    _recentNotice.removeWhere((_, stamp) => now.difference(stamp) > noticeTtl);
    if (keys.any(_recentNotice.containsKey)) return false;
    for (final key in keys) {
      _recentNotice[key] = now;
    }
    return true;
  }

  void _publish(
    List<Map<String, dynamic>> notices,
    Map<String, dynamic>? payload,
    DateTime now,
  ) {
    if (payload == null || !_claim(payload, now)) return;
    notices.add(payload);
  }

  List<String> _noticeKeys(Map<String, dynamic> payload) {
    final category = payload['category'];
    final itemId = payload['item_id'] ?? '';
    final title = '${payload['title'] ?? ''}';
    if (category == 'new_mail') return ['mail|$itemId'];
    if (category == 'calendar_reminder') {
      return ['reminder|$itemId|${payload['focus_at'] ?? ''}'];
    }
    if (category != 'calendar_updated') return const [];
    final keys = <String>['calendar|$itemId|$title|${payload['body'] ?? ''}'];
    if (title.startsWith('Вас пригласили')) {
      final subject = '${payload['match_subject'] ?? ''}'.trim().toLowerCase();
      final focus = '${payload['focus_at'] ?? ''}';
      final short = focus.length >= 16 ? focus.substring(0, 16) : focus;
      keys.add('invite|$subject|$short');
    }
    return keys;
  }

  Map<String, dynamic>? _calendarEvent(OwaCalendarNotice notice) {
    final subject = _collapse(notice.subject);
    final location = _collapse(notice.location);
    final agenda = notice.bodyType == 'html'
        ? _clip(notice.body, 12000)
        : _clip(plainText(notice.body), 4000);
    if (subject.isEmpty &&
        agenda.isEmpty &&
        location.isEmpty &&
        notice.start == null &&
        notice.end == null) {
      return null;
    }
    return {
      'subject': subject,
      'agenda': agenda,
      'agenda_type': notice.bodyType == 'html' ? 'html' : 'text',
      'location': location,
      'start': notice.start?.toIso8601String(),
      'end': notice.end?.toIso8601String(),
    };
  }

  Map<String, dynamic> _payload({
    required String category,
    required String title,
    required String body,
    required DateTime timestamp,
    String? itemId,
    required String source,
    String? targetKind,
    String? focusAt,
    String? matchSubject,
    bool silent = false,
    Map<String, dynamic>? calendarEvent,
  }) {
    _sequence += 1;
    return {
      'id': 'owa-${timestamp.microsecondsSinceEpoch}-$_sequence',
      'category': category,
      'title': title,
      'body': body,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'item_id': itemId,
      'source': source,
      'target_kind': targetKind,
      'focus_at': focusAt,
      'match_subject': matchSubject,
      'silent': silent,
      'calendar_event': ?calendarEvent,
    };
  }
}

String _collapse(String? value) {
  return (value ?? '')
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .join(' ');
}

String _clip(String value, int limit) {
  if (value.length <= limit) return value;
  return value.substring(0, limit);
}

bool _sameMinute(DateTime? left, DateTime? right) {
  if (left == null && right == null) return true;
  if (left == null || right == null) return false;
  final leftUtc = left.toUtc();
  final rightUtc = right.toUtc();
  return leftUtc.year == rightUtc.year &&
      leftUtc.month == rightUtc.month &&
      leftUtc.day == rightUtc.day &&
      leftUtc.hour == rightUtc.hour &&
      leftUtc.minute == rightUtc.minute;
}

bool _sameList(List<String> left, List<String> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

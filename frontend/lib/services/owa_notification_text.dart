// Тексты уведомлений OWA. Совпадают с backend notification_text.py.

const calendarReminderLead = Duration(minutes: 10);
const calendarReminderGrace = Duration(minutes: 1);

String quoteName(String? value, {String fallback = 'без названия'}) {
  var text = _collapse(value);
  if (text.isEmpty) text = fallback;
  if (text.length > 140) {
    text = '${text.substring(0, 137).trimRight()}…';
  }
  return '«$text»';
}

String plainText(String? value) {
  var text = _unescape(value ?? '');
  text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  text = text.replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n');
  text = text.replaceAll(RegExp(r'<[^>]+>'), '');
  return _collapse(text);
}

String formatWhen(DateTime? value, {DateTime? now}) {
  if (value == null) return '';
  final local = value.toLocal();
  final current = (now ?? DateTime.now()).toLocal();
  final clock = _clock(local);
  if (_sameDay(local, current)) return clock;
  return '${_two(local.day)}.${_two(local.month)}.${local.year} $clock';
}

bool reminderIsDue(
  DateTime? start,
  DateTime now, {
  Duration lead = calendarReminderLead,
  Duration grace = calendarReminderGrace,
}) {
  if (start == null) return false;
  final remaining = start.difference(now);
  return remaining >= -grace && remaining <= lead;
}

(String, String) describeCalendarReminder(
  String? subject,
  DateTime? start, {
  DateTime? now,
}) {
  final named = quoteName(subject, fallback: 'без названия');
  final when = formatWhen(start, now: now);
  final title = 'Скоро начнётся $named';
  final body = when.isEmpty ? 'До начала не больше 10 минут' : 'Начало в $when';
  return (title, body);
}

(String, String) describeNewMail(String? subject, String? sender) {
  final title = 'Новое письмо ${quoteName(subject, fallback: 'без темы')}';
  final senderName = _collapse(sender);
  final body = senderName.isEmpty ? '' : 'От $senderName';
  return (title, body);
}

class CalendarChangeText {
  const CalendarChangeText({
    required this.title,
    required this.body,
    required this.silent,
    required this.focusAt,
    required this.subject,
  });

  final String title;
  final String body;
  final bool silent;
  final DateTime? focusAt;
  final String subject;
}

CalendarChangeText? describeCalendarChange({
  required String eventName,
  required Map<String, Object?>? current,
  required Map<String, Object?>? previous,
  DateTime? now,
}) {
  final subject = _calendarSubject(current) ?? _calendarSubject(previous) ?? '';
  final focus = _calendarStart(current) ?? _calendarStart(previous);
  final named = quoteName(subject, fallback: 'без названия');

  if (eventName == 'DeletedEvent') {
    return CalendarChangeText(
      title: 'Удалено событие $named',
      body: '',
      silent: false,
      focusAt: focus,
      subject: subject,
    );
  }

  if (eventName == 'CreatedEvent') {
    final when = formatWhen(focus, now: now);
    final invited = current?['invited'] == true;
    final title = invited
        ? 'Вас пригласили на событие $named'
        : (when.isEmpty
              ? 'Создано событие $named'
              : 'Событие $named назначено на $when');
    final location = _collapse(current?['location']?.toString());
    final String body;
    if (invited && when.isNotEmpty) {
      body = location.isEmpty ? when : '$when. $location'.trim();
    } else {
      body = location;
    }
    return CalendarChangeText(
      title: title,
      body: body,
      silent: false,
      focusAt: focus,
      subject: subject,
    );
  }

  if (eventName != 'ModifiedEvent') return null;

  if (previous == null || current == null) {
    return CalendarChangeText(
      title: 'Обновлено событие $named',
      body: '',
      silent: false,
      focusAt: focus,
      subject: subject,
    );
  }

  final messages = <String>[];
  final oldSubject = _calendarSubject(previous) ?? '';
  final newSubject = _calendarSubject(current) ?? '';
  if (oldSubject != newSubject) {
    messages.add(
      'Событие ${quoteName(oldSubject)} переименовано в ${quoteName(newSubject)}',
    );
  }

  if (previous['body_known'] == true && current['body_known'] == true) {
    if (plainText(previous['body']?.toString()) !=
        plainText(current['body']?.toString())) {
      messages.add('Изменено описание события $named');
    }
  }

  final oldStart = _calendarStart(previous);
  final newStart = _calendarStart(current);
  if (!_sameMoment(oldStart, newStart)) {
    final when = formatWhen(newStart, now: now);
    messages.add(
      when.isEmpty
          ? 'Снято время события $named'
          : 'Событие $named назначено на $when',
    );
  }

  if (_sameMoment(oldStart, newStart) &&
      !_sameMoment(_asDate(previous['end']), _asDate(current['end']))) {
    final when = formatWhen(_asDate(current['end']), now: now);
    messages.add(
      when.isEmpty
          ? 'Снято время окончания события $named'
          : 'Изменено время окончания события $named: $when',
    );
  }

  final oldLocation = _collapse(previous['location']?.toString());
  final newLocation = _collapse(current['location']?.toString());
  if (oldLocation != newLocation) {
    messages.add(
      newLocation.isEmpty
          ? 'Удалено место события $named'
          : 'Изменено место события $named: $newLocation',
    );
  }

  final oldPeople = _people(previous['attendees']);
  final newPeople = _people(current['attendees']);
  if (!_samePeople(oldPeople, newPeople)) {
    messages.add('Изменён список участников события $named');
  }

  if (messages.isEmpty) {
    final bodyWasUnknown = previous['body_known'] != true;
    return CalendarChangeText(
      title: 'Обновлено событие $named',
      body: '',
      silent: !bodyWasUnknown,
      focusAt: focus,
      subject: subject,
    );
  }

  final packed = _pack(messages);
  return CalendarChangeText(
    title: packed.$1,
    body: packed.$2,
    silent: false,
    focusAt: newStart ?? focus,
    subject: newSubject.isEmpty ? subject : newSubject,
  );
}

String? _calendarSubject(Map<String, Object?>? snapshot) {
  if (snapshot == null) return null;
  return _collapse(snapshot['subject']?.toString());
}

DateTime? _calendarStart(Map<String, Object?>? snapshot) {
  if (snapshot == null) return null;
  return _asDate(snapshot['start']);
}

DateTime? _asDate(Object? value) => value is DateTime ? value : null;

List<String> _people(Object? value) {
  if (value is! List) return const [];
  return [
    for (final entry in value)
      if ('$entry'.trim().isNotEmpty) '$entry'.trim().toLowerCase(),
  ];
}

bool _samePeople(List<String> left, List<String> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}

(String, String) _pack(List<String> messages) {
  final cleaned = [
    for (final message in messages)
      if (message.trim().isNotEmpty) message.trim(),
  ];
  if (cleaned.isEmpty) return ('', '');
  if (cleaned.length == 1) return (cleaned.first, '');
  return (cleaned.first, cleaned.skip(1).join('. '));
}

bool _sameMoment(DateTime? left, DateTime? right) {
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

String _collapse(String? value) {
  return (value ?? '')
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .join(' ');
}

String _unescape(String value) {
  return value
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');
}

bool _sameDay(DateTime left, DateTime right) {
  return left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

String _clock(DateTime value) => '${_two(value.hour)}:${_two(value.minute)}';

String _two(int number) => number.toString().padLeft(2, '0');

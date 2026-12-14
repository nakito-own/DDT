import '../models/calendar_event.dart';

/// Событие календаря, на которое указывает уведомление.
///
/// Сначала совпадение по идентификатору Exchange. Если у вхождения
/// серии другой id, остаётся тема и время начала.
CalendarEvent? findCalendarEventForOpen(
  Iterable<CalendarEvent> events, {
  String? eventId,
  String? subject,
  DateTime? start,
}) {
  final id = eventId?.trim();
  if (id != null && id.isNotEmpty) {
    for (final event in events) {
      if (event.id == id) return event;
    }
  }

  final needle = subject?.trim().toLowerCase();
  if (needle == null || needle.isEmpty) return null;

  CalendarEvent? sameDay;
  for (final event in events) {
    if (event.subject.trim().toLowerCase() != needle) continue;
    final eventStart = event.start;
    if (start != null && eventStart != null) {
      final delta = eventStart
          .toUtc()
          .difference(start.toUtc())
          .inMinutes
          .abs();
      if (delta <= 1) return event;
      if (sameDay == null && _sameLocalDay(eventStart, start)) {
        sameDay = event;
      }
      continue;
    }
    return event;
  }
  return sameDay;
}

CalendarEvent calendarEventStub({
  required String id,
  String? subject,
  DateTime? start,
}) {
  final title = subject?.trim();
  return CalendarEvent(
    id: id,
    subject: (title == null || title.isEmpty) ? '(без темы)' : title,
    start: start,
    end: start?.add(const Duration(hours: 1)),
    location: null,
    organizer: null,
  );
}

bool _sameLocalDay(DateTime a, DateTime b) {
  final left = a.toLocal();
  final right = b.toLocal();
  return left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

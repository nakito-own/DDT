import 'package:ddt_frontend/models/calendar_event.dart';
import 'package:ddt_frontend/utils/calendar_open.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CalendarEvent event({
    required String id,
    required String subject,
    required DateTime start,
  }) {
    return CalendarEvent(
      id: id,
      subject: subject,
      start: start,
      end: start.add(const Duration(hours: 1)),
      location: null,
      organizer: null,
    );
  }

  test('notification target matches the exchange id first', () {
    final start = DateTime.utc(2026, 12, 15, 12);
    final events = [
      event(id: 'other', subject: 'Планёрка', start: start),
      event(id: 'target', subject: 'Другое', start: start),
    ];

    final match = findCalendarEventForOpen(
      events,
      eventId: 'target',
      subject: 'Планёрка',
      start: start,
    );

    expect(match?.id, 'target');
  });

  test('recurring occurrence falls back to subject and start', () {
    final start = DateTime.utc(2026, 12, 15, 12);
    final events = [event(id: 'occurrence', subject: 'Планёрка', start: start)];

    final match = findCalendarEventForOpen(
      events,
      eventId: 'series-master',
      subject: 'Планёрка',
      start: start.add(const Duration(seconds: 20)),
    );

    expect(match?.id, 'occurrence');
  });

  test('missing event becomes a stub that can load its detail', () {
    final start = DateTime.utc(2026, 12, 15, 12);
    final stub = calendarEventStub(
      id: 'missing',
      subject: '  Планёрка  ',
      start: start,
    );

    expect(stub.id, 'missing');
    expect(stub.subject, 'Планёрка');
    expect(stub.start, start);
    expect(stub.detailLoaded, isFalse);
  });
}

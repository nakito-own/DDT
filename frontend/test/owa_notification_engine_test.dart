import 'package:ddt_frontend/models/calendar_event.dart';
import 'package:ddt_frontend/models/mail_message.dart';
import 'package:ddt_frontend/services/owa_notification_engine.dart';
import 'package:ddt_frontend/services/owa_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 18, 9);

  OwaInboxNotice mail(String id, {bool isRead = false, String? meetingKind}) {
    return OwaInboxNotice(
      id: id,
      subject: 'Отчёт',
      sender: 'Анна',
      isRead: isRead,
      meetingKind: meetingKind,
      start: meetingKind == null ? null : now.add(const Duration(hours: 2)),
      organizerEmail: 'anna@mos.ru',
    );
  }

  OwaCalendarNotice event(
    String id, {
    String subject = 'Планёрка',
    DateTime? start,
    String location = 'Комната',
    String organizerEmail = 'me@mos.ru',
  }) {
    return OwaCalendarNotice(
      id: id,
      subject: subject,
      start: start ?? now.add(const Duration(days: 1)),
      end: (start ?? now.add(const Duration(days: 1))).add(
        const Duration(hours: 1),
      ),
      location: location,
      organizerEmail: organizerEmail,
    );
  }

  test('seeds the inbox and then reports only new mail', () {
    final engine = OwaNotificationEngine();
    expect(engine.consumeInbox([mail('a')], now), isEmpty);

    final created = engine.consumeInbox([mail('b'), mail('a')], now);
    expect(created, hasLength(1));
    expect(created.single['category'], 'new_mail');
    expect(created.single['title'], 'Новое письмо «Отчёт»');
    expect(created.single['body'], 'От Анна');
    expect(created.single['item_id'], 'b');

    expect(engine.consumeInbox([mail('b'), mail('a')], now), isEmpty);
  });

  test('a read change refreshes the mailbox quietly', () {
    final engine = OwaNotificationEngine();
    engine.consumeInbox([mail('a')], now);

    final notices = engine.consumeInbox([mail('a', isRead: true)], now);
    expect(notices, hasLength(1));
    expect(notices.single['category'], 'mail_updated');
    expect(notices.single['silent'], isTrue);
  });

  test('a meeting request becomes an invitation, not a new letter', () {
    final engine = OwaNotificationEngine()..ownerEmail = 'me@mos.ru';
    engine.consumeInbox([mail('old')], now);

    final notices = engine.consumeInbox([
      mail('meet', meetingKind: 'request'),
      mail('old'),
    ], now);

    expect(notices.map((notice) => notice['category']), [
      'calendar_updated',
      'mail_updated',
    ]);
    expect(notices.first['title'], contains('Вас пригласили'));
    expect(notices.first['target_kind'], 'calendar');
  });

  test('calendar baseline is quiet, then create, move and delete speak', () {
    final engine = OwaNotificationEngine()..ownerEmail = 'me@mos.ru';
    final original = event('1');
    expect(engine.consumeCalendar([original], now, reconcile: true), isEmpty);

    final created = engine.consumeCalendar(
      [original, event('2', organizerEmail: 'boss@mos.ru')],
      now,
      reconcile: true,
    );
    expect(created, hasLength(1));
    expect(created.single['title'], contains('Вас пригласили'));
    expect(created.single['title'], contains('«Планёрка»'));

    final moved = engine.consumeCalendar(
      [original, event('2', organizerEmail: 'boss@mos.ru', location: 'Атриум')],
      now.add(const Duration(minutes: 1)),
      reconcile: true,
    );
    expect(moved.single['title'], 'Изменено место события «Планёрка»: Атриум');

    final removed = engine.consumeCalendar(
      [original],
      now.add(const Duration(minutes: 2)),
      reconcile: true,
    );
    expect(removed.single['title'], 'Удалено событие «Планёрка»');
    expect(removed.single['item_id'], isNull);
  });

  test('reminds once inside the ten minute window', () {
    final engine = OwaNotificationEngine();
    final soon = event('1', start: now.add(const Duration(minutes: 5)));
    final first = engine.consumeCalendar([soon], now, reconcile: true);
    expect(first, hasLength(1));
    expect(first.single['category'], 'calendar_reminder');
    expect(first.single['title'], 'Скоро начнётся «Планёрка»');

    final again = engine.consumeCalendar(
      [soon],
      now.add(const Duration(seconds: 20)),
      reconcile: false,
    );
    expect(again, isEmpty);
  });

  test('maps OWA mail and calendar objects into notices', () {
    final message = MailMessage(
      id: 'm1',
      folderId: 'inbox',
      subject: '(без темы)',
      sender: 'Борис',
      datetimeReceived: now,
      isRead: false,
      preview: '',
      hasAttachments: false,
    );
    final notice = inboxNoticeFromMessage(message);
    expect(notice.subject, isEmpty);
    expect(notice.sender, 'Борис');

    final calendar = calendarNoticeFromEvent(
      CalendarEvent(
        id: 'c1',
        subject: 'Созвон',
        start: now,
        end: now.add(const Duration(hours: 1)),
        location: 'Онлайн',
        organizer: 'Я',
        organizerEmail: 'me@mos.ru',
      ),
    );
    expect(calendar.subject, 'Созвон');
    expect(calendar.organizerEmail, 'me@mos.ru');
  });

  test('does not poll when the extension bridge is absent', () async {
    var fetched = false;
    final service = OwaNotificationService(
      bridgeReady: () async => false,
      fetchInbox: ({required int limit}) async {
        fetched = true;
        return const [];
      },
      fetchCalendar: ({required DateTime start, required DateTime end}) async {
        return const [];
      },
    );

    await service.ensureStarted(ownerEmail: 'me@mos.ru', onMessage: (_) {});

    expect(service.isRunning, isFalse);
    expect(fetched, isFalse);
    await service.stop();
  });
}
